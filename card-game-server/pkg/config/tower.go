package config

import (
	"fmt"
	"math"
	"path/filepath"
	"slices"
	"strings"
)

const MaxEquipLevel = 15

type Bond struct {
	ID        int32
	Name      string
	HeroIDs   []int32 `json:"hero_ids"`
	Pct       Attr
	StartRage int32 `json:"start_rage"`
}
type TowerFloor struct {
	Floor          int32
	Name           string
	IsBoss         bool  `json:"is_boss"`
	BossHeroID     int32 `json:"boss_hero_id"`
	RecommendPower int64 `json:"recommend_power"`
	Enemies        []Enemy
	FirstRewards   []Reward `json:"first_rewards"`
	SweepRewards   []Reward `json:"sweep_rewards"`
}

func (c *Config) Bonds() []Bond {
	out := make([]Bond, len(c.bonds))
	for id, b := range c.bonds {
		b.HeroIDs = slices.Clone(b.HeroIDs)
		out[id-1] = b
	}
	return out
}
func (c *Config) TowerFloors() int32 { return int32(len(c.tower)) }
func (c *Config) TowerFloor(id int32) (TowerFloor, bool) {
	f, ok := c.tower[id]
	f.Enemies = slices.Clone(f.Enemies)
	f.FirstRewards = slices.Clone(f.FirstRewards)
	f.SweepRewards = slices.Clone(f.SweepRewards)
	return f, ok
}

func (c *Config) loadTower(dir string) error {
	if err := readTable(filepath.Join(dir, "bonds.json"), &c.bonds, func(b Bond) int32 { return b.ID }); err != nil {
		return err
	}
	if len(c.bonds) != 6 {
		return fmt.Errorf("bonds.json: expected six bonds")
	}
	groups := map[string]bool{}
	for id, b := range c.bonds {
		p := b.Pct
		if id < 1 || id > 6 || strings.TrimSpace(b.Name) == "" || len(b.HeroIDs) < 2 || len(b.HeroIDs) > 5 || !p.nonnegative() || max(p.HP, p.ATK, p.DEF, p.SPD) > 10000 || b.StartRage < 0 || b.StartRage > 100 || p == (Attr{}) && b.StartRage == 0 {
			return fmt.Errorf("bonds.json: invalid bond %d", id)
		}
		ids := slices.Clone(b.HeroIDs)
		slices.Sort(ids)
		for i, h := range ids {
			if c.heroes[h].ID == 0 || i > 0 && ids[i-1] == h {
				return fmt.Errorf("bonds.json: invalid hero %d in bond %d", h, id)
			}
		}
		key := fmt.Sprint(ids)
		if groups[key] {
			return fmt.Errorf("bonds.json: duplicate team %s", key)
		}
		groups[key] = true
	}
	if err := readTable(filepath.Join(dir, "tower.json"), &c.tower, func(f TowerFloor) int32 { return f.Floor }); err != nil {
		return err
	}
	if len(c.tower) != 30 {
		return fmt.Errorf("tower.json: expected 30 floors")
	}
	totals := map[Reward]int64{}
	var power, scale int64
	for i := int32(1); i <= c.TowerFloors(); i++ {
		f := c.tower[i]
		if strings.TrimSpace(f.Name) == "" || f.RecommendPower <= power || f.IsBoss != (i%5 == 0) || f.IsBoss != (f.BossHeroID != 0) || len(f.Enemies) == 0 || len(f.Enemies) > 5 || len(f.SweepRewards) == 0 {
			return fmt.Errorf("tower.json: invalid floor %d", i)
		}
		pos := map[int32]bool{}
		var strength int64
		boss := false
		for _, e := range f.Enemies {
			if e.Pos < 1 || e.Pos > 5 || pos[e.Pos] || c.heroes[e.HeroID].ID == 0 || e.Scale < 100 || e.Scale > 100000 {
				return fmt.Errorf("tower.json: invalid enemy on %d", i)
			}
			pos[e.Pos] = true
			strength += int64(e.Scale)
			boss = boss || e.HeroID == f.BossHeroID
		}
		if boss != f.IsBoss || strength <= scale {
			return fmt.Errorf("tower.json: missing boss or non-increasing difficulty on %d", i)
		}
		power, scale = f.RecommendPower, strength
		first := map[string]bool{}
		for _, r := range f.FirstRewards {
			if !c.validReward(r) || (r.Kind != "fragment" && r.Kind != "gold" && r.Kind != "diamond") {
				return fmt.Errorf("tower.json: invalid first reward on %d", i)
			}
			first[r.Kind] = true
		}
		if len(first) != 3 {
			return fmt.Errorf("tower.json: incomplete first rewards on %d", i)
		}
		for _, r := range f.SweepRewards {
			key := Reward{Kind: r.Kind, ID: r.ID}
			totals[key] += int64(r.Count)
			if !c.validReward(r) || (r.Kind != "gold" && r.Kind != "diamond" && r.Kind != "fragment") || totals[key] > math.MaxInt32 {
				return fmt.Errorf("tower.json: invalid sweep reward on %d", i)
			}
		}
	}
	return nil
}
