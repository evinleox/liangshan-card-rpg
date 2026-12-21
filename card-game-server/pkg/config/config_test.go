package config

import (
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
)

const sample = "../../configs"

func TestSample(t *testing.T) {
	c, err := Load(sample)
	if err != nil {
		t.Fatal(err)
	}
	rarities, targets, buffs := map[string]bool{}, map[string]bool{}, map[string]bool{}
	for _, h := range c.heroes {
		rarities[h.Rarity] = true
		if h.NeedFragments != 30 {
			t.Fatal(h)
		}
		for _, id := range append(slices.Clone(h.NormalSkillIDs), h.UltimateSkillID) {
			s, _ := c.Skill(id)
			targets[s.Target] = true
			if s.Buff != nil {
				buffs[s.Buff.Type] = true
			}
		}
	}
	if len(c.skills) != 40 || len(c.Modules()) != 11 || len(c.heroes) != 10 || !slices.Equal(c.Starters(), []int32{1002}) || len(rarities) != 1 || !rarities["R"] || len(targets) != 4 || len(buffs) != 3 {
		t.Fatal("incomplete hero or skill coverage")
	}
	p, ok := c.Pool(1)
	if !ok || p.Pity != 50 || p.SingleCost != 300 || p.TenCost != 2700 {
		t.Fatal(p)
	}
	for _, want := range []Rarity{{1, 10000, 0, 0, "R"}, {2, 12500, 60, 10000, "SR"}, {3, 16000, 120, 30000, "SSR"}} {
		if got, ok := c.Rarity(want.Name); !ok || got != want {
			t.Fatal(got)
		}
	}
	var total int64
	for _, d := range p.Drops {
		total += int64(d.Weight)
		if d.PityTarget != (d.Count == 30) || (!d.PityTarget && d.Count != 5 && d.Count != 10) {
			t.Fatal(d)
		}
	}
	if total != 10000 {
		t.Fatal(total)
	}
	for i, n := range []int{1, 2, 3, 5, 9} {
		s, ok := c.Stage(int32(i + 1))
		if !ok || len(s.Enemies) != n {
			t.Fatal(i, n)
		}
	}
}

func TestReadOnly(t *testing.T) {
	c, err := Load(sample)
	if err != nil {
		t.Fatal(err)
	}
	s, _ := c.Stage(1)
	s.Enemies[0].Pos = 0
	s.FirstRewards[0].Count = 0
	s.NormalRewards[0].Count = 0
	p, _ := c.Pool(1)
	p.Drops[0].Weight = 0
	k, _ := c.Skill(10024)
	k.Buff.Prob = 0
	c.Starters()[0] = 0
	s, _ = c.Stage(1)
	p, _ = c.Pool(1)
	k, _ = c.Skill(10024)
	if s.Enemies[0].Pos == 0 || s.FirstRewards[0].Count == 0 || s.NormalRewards[0].Count == 0 || p.Drops[0].Weight == 0 || k.Buff.Prob == 0 || c.Starters()[0] == 0 {
		t.Fatal("snapshot mutated")
	}
}

func TestInvalidTables(t *testing.T) {
	for _, tc := range []struct{ file, from, to string }{
		{"shop", `"price": 500`, `"price": 0`},
		{"arena", `"opponents": 4`, `"opponents": 2`},
		{"arena", `"kind": "arena_coin"`, `"kind": "boss_coin"`},
		{"tower", `"boss_hero_id": 1008`, `"boss_hero_id": 0`},
		{"tower", `"scale": 2350`, `"scale": 0`},
		{"bonds", `"start_rage": 15`, `"start_rage": -1`},
		{"growth", `"enhance_step": 500`, `"enhance_step": 0`},
		{"cross_boss", `"min_damage": 15000`, `"min_damage": 5000`},
		{"cross_boss", `"kind": "boss_coin"`, `"kind": "diamond"`},
		{"cross_boss", `"bonus": 80`, `"bonus": 2147483647`},
		{"cross_boss", `"daily_limit": 3`, `"daily_limit": 0`},
		{"cross_boss", `"title_days": 7`, `"title_days": 8`},
		{"cross_boss", `"from": 2`, `"from": 1`},
		{"cross_boss", `"title_id": 2`, `"title_id": 1`},
		{"cross_boss", "301002", "201002"},
		{"cross_boss", "10000000", "0"},
		{"cross_boss", "10104", "99999"},
		{"cross_boss", `"to": 50`, `"to": 49`},
		{"monthlycard", `"days": 30`, `"days": 0`},
		{"battlepass", `"exp_per_level": 100`, `"exp_per_level": 0`},
		{"sets", `"pieces": 6`, `"pieces": 5`},
		{"heroes", "10011", "999"},
		{"heroes", "10011,", ""},
		{"heroes", "10012", "10011"},
		{"heroes", "10014", "10024"},
		{"modules", `"gacha": true`, `"gacha": null`},
		{"growth", `"star_bonus": 800`, `"star_bonus": -1`},
		{"heroes", `"id": 1002`, `"id": 1001`},
		{"heroes", "201002", "201001"},
		{"skills", "4500", "10001"},
		{"skills", `"kind": "HEAL"`, `"kind": "UNKNOWN"`},
		{"skills", `"kind": "HEAL"`, `"kind": "DAMAGE"`},
		{"skills", `"kind": "SHIELD"`, `"kind": "LIFESTEAL"`},
		{"skills", `"ratio": 6000`, `"ratio": -1`},
		{"skills", `"ratio": 8000, "duration": 2`, `"ratio": 8000, "duration": -1`},
		{"skills", `"kind": "BUFF"`, `"kind": "CLEANSE"`},
		{"skills", "STUN", "UNKNOWN"},
		{"skills", "TARGET_LOWEST_HP", "BAD"},
		{"equips", `"slot": 0`, `"slot": 8`},
		{"equips", `"slot": 0,`, ""},
		{"equips", `"slot": 0`, `"slot": null`},
		{"gacha", `"pity_target": true`, `"pity_target": false`},
		{"heroes", `"rarity": "R"`, `"rarity": "SR"`},
		{"rarities", "12500", "9000"},
		{"equips", `"slot": 7`, `"slot": -1`},
		{"gacha", "201001", "299999"},
		{"gacha", `"weight": 700`, `"weight": 0`},
		{"gacha", `"pity": 50`, `"pity": 0`},
		{"gacha", `"pity": 50`, `"typo": 50`},
		{"stages", `"pos": 2`, `"pos": 1`},
		{"stages", `"hero_id": 1001`, `"hero_id": 0`},
		{"stages", "4001", "9999"},
		{"stages", "201002", "299999"},
	} {
		t.Run(tc.file+"_"+tc.from, func(t *testing.T) {
			dir := t.TempDir()
			for _, name := range []string{"heroes", "skills", "equips", "gacha", "stages", "rarities", "modules", "growth", "sets", "arena", "shop", "monthlycard", "battlepass", "cross_boss", "quests", "tower", "bonds"} {
				data, err := os.ReadFile(filepath.Join(sample, name+".json"))
				if err != nil {
					t.Fatal(err)
				}
				if name == tc.file {
					if !strings.Contains(string(data), tc.from) {
						t.Fatal("fixture changed")
					}
					data = []byte(strings.Replace(string(data), tc.from, tc.to, 1))
					if strings.Contains(tc.from, "pity_target") {
						data = []byte(strings.NewReplacer(tc.from, tc.to, `"count": 30`, `"count": 10`).Replace(string(data)))
					}
				}
				if err := os.WriteFile(filepath.Join(dir, name+".json"), data, 0600); err != nil {
					t.Fatal(err)
				}
			}
			if c, err := Load(dir); c != nil || err == nil || !strings.Contains(err.Error(), tc.file+".json") {
				t.Fatalf("expected table error, got %v", err)
			}
		})
	}
}
func TestBossConfigIsolation(t *testing.T) {
	c, err := Load(sample)
	if err != nil {
		t.Fatal(err)
	}
	v := c.CrossBoss()
	v.Participation[0].Count = 0
	v.NormalSkillIDs[0] = 0
	v.Weekly[0].Rewards[0].Count = 0
	v.Weekly[0].Title = ""
	b := c.CrossBoss()
	if b.Participation[0].Count <= 0 || b.NormalSkillIDs[0] == 0 || b.Weekly[0].Rewards[0].Count != 2000 || b.Weekly[0].Title == "" {
		t.Fatal("configuration aliased")
	}
}
