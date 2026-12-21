package config

import (
	"fmt"
	"slices"
)

const SlotCount = 10

type Set struct {
	ID          int32
	Name, Group string
	Bonuses     []Bonus
}
type Bonus struct {
	Pieces    int
	Flat, Pct Attr
	Skill     string
	Rage      int32
	Buff      Buff
}

func (c *Config) Set(id int32) (Set, bool) {
	v, ok := c.sets[id]
	v.Bonuses = slices.Clone(v.Bonuses)
	return v, ok
}
func (c *Config) Weapon(heroID int32) (Equip, bool) { return c.Equip(c.weapons[heroID]) }
func (c *Config) validReward(r Reward) bool {
	if r.Count <= 0 {
		return false
	}
	switch r.Kind {
	case "gold", "diamond", "arena_coin", "boss_coin":
		return r.ID == 0
	case "fragment":
		return c.fragments[r.ID].ID != 0 || c.weaponFragments[r.ID] != 0
	case "item":
		return r.ID > 0
	case "hero":
		return c.heroes[r.ID].ID != 0 && r.Count == 1
	case "equip":
		return c.equips[r.ID].ID != 0
	}
	return false
}

func (c *Config) validateEquipment() error {
	c.weapons = map[int32]int32{}
	c.weaponFragments = map[int32]int32{}
	covered := map[int32]map[int32]bool{}
	for id, set := range c.sets {
		n := 1
		if set.Group == "armor" {
			n = 2
		} else if set.Group != "accessory" {
			return fmt.Errorf("sets.json %d: invalid group", id)
		}
		if set.Name == "" || len(set.Bonuses) != n {
			return fmt.Errorf("sets.json %d: incomplete tiers", id)
		}
		for i, b := range set.Bonuses {
			if (b.Flat == (Attr{}) && b.Pct == (Attr{}) && b.Rage == 0 && b.Buff == (Buff{})) ||
				(b.Skill != "") != (b.Rage != 0 || b.Buff != (Buff{})) ||
				b.Pieces != 3*(i+1) || !b.Flat.nonnegative() || !b.Pct.nonnegative() || b.Rage < 0 || b.Rage > 100 ||
				(b.Buff != (Buff{}) && (b.Buff.Type != "ATK_UP" || b.Buff.Value <= 0 || b.Buff.Duration <= 0 || b.Buff.Prob != 10000)) {
				return fmt.Errorf("sets.json %d: invalid tier %d", id, i)
			}
		}
		covered[id] = map[int32]bool{}
	}
	for id, e := range c.equips {
		if e.Name == "" || e.Slot < 0 || e.Slot >= SlotCount || !e.Flat.nonnegative() || !e.Pct.nonnegative() || (e.Flat == Attr{} && e.Pct == Attr{}) {
			return fmt.Errorf("equips.json %d: invalid slot or stats", id)
		}
		if e.Slot == 0 {
			h := e.ExclusiveHeroID
			if c.heroes[h].ID == 0 || c.weapons[h] != 0 || e.SetID != 0 || e.FragmentID != 300000+h || e.NeedFragments <= 0 || len(e.Affixes) != 0 {
				return fmt.Errorf("equips.json %d: invalid exclusive weapon", id)
			}
			c.weapons[h] = id
			c.weaponFragments[e.FragmentID] = id
			continue
		}
		set, ok := c.sets[e.SetID]
		if !ok || (set.Group == "armor") != (e.Slot <= 6) || e.ExclusiveHeroID != 0 || e.FragmentID != 0 || e.NeedFragments != 0 || len(e.Affixes) == 0 {
			return fmt.Errorf("equips.json %d: wrong group or missing affixes", id)
		}
		for _, a := range e.Affixes {
			if !a.Flat.nonnegative() || !a.Pct.nonnegative() || a == (Affix{}) {
				return fmt.Errorf("equips.json %d: invalid affix", id)
			}
		}
		if len(c.AffixPool(id)) < 2 {
			return fmt.Errorf("equips.json %d: insufficient reforge choices", id)
		}
		covered[e.SetID][e.Slot] = true
	}
	if len(c.weapons) != len(c.heroes) {
		return fmt.Errorf("equips.json: missing weapon")
	}
	for id, slots := range covered {
		if len(slots) != 3*len(c.sets[id].Bonuses) {
			return fmt.Errorf("equips.json: incomplete set %d", id)
		}
	}
	return nil
}

// AffixPool draws from all distinct configured rolls in the same gear family.
func (c *Config) AffixPool(id int32) []Affix {
	group := c.sets[c.equips[id].SetID].Group
	var out []Affix
	for _, e := range c.equips {
		if group == "" || c.sets[e.SetID].Group != group {
			continue
		}
		for _, a := range e.Affixes {
			if !slices.Contains(out, a) {
				out = append(out, a)
			}
		}
	}
	return out
}
