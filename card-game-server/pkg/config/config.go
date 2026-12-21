// Package config loads a validated, immutable snapshot of the game tables.
package config

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"slices"
)

type Attr struct{ HP, ATK, DEF, SPD int32 }
type Hero struct {
	GuidePos      int32 `json:"guide_pos"`
	ID            int32
	Title, Role   string
	Name, Rarity  string
	Starter       bool
	FragmentID    int32 `json:"fragment_id"`
	NeedFragments int32 `json:"need_fragments"`
	Base          Attr
	// Deprecated: use NormalSkillIDs. The legacy field mirrors the first skill.
	NormalSkillID   int32   `json:"-"`
	NormalSkillIDs  []int32 `json:"normal_skill_ids"`
	UltimateSkillID int32   `json:"ultimate_skill_id"`
}
type Skill struct {
	ID                  int32
	Name, Target, Style string
	Ratio               int32
	Buff                *Buff
	Effects             []Effect
}
type Effect struct {
	Kind, Target                 string
	Ratio, Value, Prob, Duration int32
	Buff                         *Buff
}
type Buff struct {
	Type                  string
	Prob, Duration, Value int32
}
type Affix struct{ Flat, Pct Attr }
type Equip struct {
	SetID           int32 `json:"set_id"`
	ExclusiveHeroID int32 `json:"exclusive_hero_id"`
	FragmentID      int32 `json:"fragment_id"`
	NeedFragments   int32 `json:"need_fragments"`
	Affixes         []Affix
	ID              int32
	Name            string
	Slot            int32
	Flat, Pct       Attr
}

// UnmarshalJSON distinguishes an explicit slot zero from a missing or null slot.
func (e *Equip) UnmarshalJSON(data []byte) error {
	type fields Equip
	var row struct {
		fields
		Slot *int32 `json:"slot"`
	}
	d := json.NewDecoder(bytes.NewReader(data))
	d.DisallowUnknownFields()
	if err := d.Decode(&row); err != nil {
		return err
	}
	if row.Slot == nil {
		return fmt.Errorf("equip %d: missing slot", row.ID)
	}
	*e = Equip(row.fields)
	e.Slot = *row.Slot
	return nil
}

type Pool struct {
	Kind           string
	ID             int32
	Name, Currency string
	SingleCost     int32 `json:"single_cost"`
	TenCost        int32 `json:"ten_cost"`
	Pity           int32
	Drops          []Drop
}
type Drop struct {
	PityTarget    bool  `json:"pity_target"`
	FragmentID    int32 `json:"fragment_id"`
	Count, Weight int32
}
type Stage struct {
	ID            int32
	Name          string
	Enemies       []Enemy
	FirstRewards  []Reward `json:"first_rewards"`
	NormalRewards []Reward `json:"normal_rewards"`
}
type Enemy struct {
	Pos    int32
	HeroID int32 `json:"hero_id"`
	Scale  int32 // Basis points applied to the template's base attributes.
}
type Reward struct {
	Kind      string
	ID, Count int32
}

// Rarity stores the cost to enter a tier and its base stat scale.
type Rarity struct {
	ID, Scale, Fragments, Gold int32
	Name                       string
}

func (c *Config) Rarity(name string) (Rarity, bool) {
	for _, r := range c.rarities {
		if r.Name == name {
			return r, true
		}
	}
	return Rarity{}, false
}

type Config struct {
	boss  CrossBoss
	daily Daily
	bonds map[int32]Bond
	tower map[int32]TowerFloor
	gameplay
	sets            map[int32]Set
	weapons         map[int32]int32
	weaponFragments map[int32]int32
	modules         map[string]bool
	growth          Growth
	rarities        map[int32]Rarity
	heroes          map[int32]Hero
	skills          map[int32]Skill
	equips          map[int32]Equip
	pools           map[int32]Pool
	stages          map[int32]Stage
	fragments       map[int32]Hero
	starters        []int32
}

func (c *Config) Hero(id int32) (Hero, bool) {
	v, ok := c.heroes[id]
	v.NormalSkillIDs = slices.Clone(v.NormalSkillIDs)
	return v, ok
}
func (c *Config) HeroByFragment(id int32) (Hero, bool) {
	v, ok := c.fragments[id]
	v.NormalSkillIDs = slices.Clone(v.NormalSkillIDs)
	return v, ok
}
func (c *Config) Starters() []int32 { return slices.Clone(c.starters) }
func (c *Config) Equip(id int32) (Equip, bool) {
	v, ok := c.equips[id]
	v.Affixes = slices.Clone(v.Affixes)
	return v, ok
}
func (c *Config) Skill(id int32) (Skill, bool) {
	v, ok := c.skills[id]
	v.Effects = slices.Clone(v.Effects)
	for i := range v.Effects {
		e := &v.Effects[i]
		if e.Buff != nil {
			b := *e.Buff
			e.Buff = &b
		}
		// Legacy consumers see the primary target, first hit and first status.
		if i == 0 && v.Target == "" {
			v.Target = e.Target
		}
		if e.Kind == "DAMAGE" && v.Ratio == 0 {
			v.Ratio = e.Ratio
		}
		if e.Kind == "BUFF" && v.Buff == nil {
			v.Buff = e.Buff
		}
	}
	if v.Buff != nil {
		b := *v.Buff
		v.Buff = &b
	}
	return v, ok
}
func (c *Config) Pool(id int32) (Pool, bool) {
	v, ok := c.pools[id]
	v.Drops = slices.Clone(v.Drops)
	return v, ok
}
func (c *Config) Stage(id int32) (Stage, bool) {
	v, ok := c.stages[id]
	v.Enemies = slices.Clone(v.Enemies)
	v.FirstRewards = slices.Clone(v.FirstRewards)
	v.NormalRewards = slices.Clone(v.NormalRewards)
	return v, ok
}

func readTable[T any](path string, dst *map[int32]T, key func(T) int32) error {
	f, err := os.Open(path)
	if err != nil {
		return err
	}
	defer f.Close()
	d := json.NewDecoder(f)
	d.DisallowUnknownFields()
	var rows []T
	if err := d.Decode(&rows); err != nil {
		return fmt.Errorf("%s: %w", path, err)
	}
	if d.Decode(new(any)) != io.EOF || len(rows) == 0 {
		return fmt.Errorf("%s: empty table or trailing data", path)
	}
	m := make(map[int32]T, len(rows))
	for i, v := range rows {
		id := key(v)
		if _, ok := m[id]; ok || id <= 0 {
			return fmt.Errorf("%s row %d: invalid or duplicate id %d", path, i+1, id)
		}
		m[id] = v
	}
	*dst = m
	return nil
}

func Load(dir string) (*Config, error) {
	c := &Config{fragments: make(map[int32]Hero)}
	if err := readTable(filepath.Join(dir, "skills.json"), &c.skills, func(s Skill) int32 { return s.ID }); err != nil {
		return nil, err
	}
	if err := readTable(filepath.Join(dir, "heroes.json"), &c.heroes, func(h Hero) int32 { return h.ID }); err != nil {
		return nil, err
	}
	if err := readTable(filepath.Join(dir, "equips.json"), &c.equips, func(e Equip) int32 { return e.ID }); err != nil {
		return nil, err
	}
	if err := readTable(filepath.Join(dir, "gacha.json"), &c.pools, func(p Pool) int32 { return p.ID }); err != nil {
		return nil, err
	}
	if err := readTable(filepath.Join(dir, "stages.json"), &c.stages, func(s Stage) int32 { return s.ID }); err != nil {
		return nil, err
	}
	if err := readTable(filepath.Join(dir, "rarities.json"), &c.rarities, func(r Rarity) int32 { return r.ID }); err != nil {
		return nil, err
	}
	if err := c.loadSettings(dir); err != nil {
		return nil, err
	}
	if err := readTable(filepath.Join(dir, "sets.json"), &c.sets, func(v Set) int32 { return v.ID }); err != nil {
		return nil, err
	}
	if err := c.validate(); err != nil {
		return nil, err
	}
	if err := c.loadGameplay(dir); err != nil {
		return nil, err
	}
	if err := c.loadTower(dir); err != nil {
		return nil, err
	}
	if err := c.loadDaily(filepath.Join(dir, "quests.json")); err != nil {
		return nil, err
	}
	if err := c.loadBoss(filepath.Join(dir, "cross_boss.json")); err != nil {
		return nil, err
	}
	return c, nil
}
