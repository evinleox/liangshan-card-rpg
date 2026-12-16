package config

import (
	"fmt"
	"slices"
)

func (a Attr) nonnegative() bool { return a.HP >= 0 && a.ATK >= 0 && a.DEF >= 0 && a.SPD >= 0 }

func (s Skill) valid() bool {
	if s.Name == "" {
		return false
	}
	if len(s.Effects) > 0 {
		if s.Ratio != 0 || s.Buff != nil {
			return false
		}
		if s.Target != "" && !enemyTarget(s.Target) && !friendlyTarget(s.Target) {
			return false
		}
		hit := false
		for _, e := range s.Effects {
			if e.Target == "" && e.Kind != "LIFESTEAL" {
				e.Target = s.Target
			}
			if !e.valid() || e.Kind == "LIFESTEAL" && !hit {
				return false
			}
			hit = hit || e.Kind == "DAMAGE"
		}
		return true
	}
	b := s.Buff
	if b != nil && (b.Prob <= 0 || b.Prob > 10000 || b.Duration <= 0) {
		return false
	}
	switch s.Target {
	case "TARGET_ALLY_ALL":
		return s.Ratio == 0 && b != nil && b.Type == "ATK_UP" && b.Value > 0
	case "TARGET_FRONT_SINGLE", "TARGET_LOWEST_HP", "TARGET_ENEMY_ALL":
		return s.Ratio > 0 && (b == nil || b.Type == "STUN" && b.Value == 0 || b.Type == "POISON" && b.Value > 0)
	}
	return false
}

func (c *Config) validate() error {
	if len(c.rarities) != 3 {
		return fmt.Errorf("rarities.json: expected R, SR, SSR")
	}
	for i, name := range []string{"R", "SR", "SSR"} {
		id := int32(i + 1)
		r := c.rarities[id]
		if r.Name != name || r.Scale <= c.rarities[id-1].Scale ||
			(i == 0 && (r.Scale != 10000 || r.Fragments != 0 || r.Gold != 0)) ||
			(i > 0 && (r.Fragments <= 0 || r.Gold <= 0)) {
			return fmt.Errorf("rarities.json: invalid tier %s", name)
		}
	}
	for id, s := range c.skills {
		if !s.valid() {
			return fmt.Errorf("skills.json id %d: invalid name, target, ratio, buff or effects", id)
		}
	}
	for id, h := range c.heroes {
		if h.Name == "" || h.Rarity != "R" || !h.Base.nonnegative() || h.Base.HP == 0 || h.Base.ATK == 0 || h.Base.SPD == 0 {
			return fmt.Errorf("heroes.json id %d: invalid name, rarity or base stats", id)
		}
		if len(h.NormalSkillIDs) != 3 || h.UltimateSkillID != id*10+4 || c.skills[h.UltimateSkillID].ID == 0 {
			return fmt.Errorf("heroes.json id %d: invalid skill set", id)
		}
		for i, skill := range h.NormalSkillIDs {
			if skill != id*10+int32(i)+1 || c.skills[skill].ID == 0 {
				return fmt.Errorf("heroes.json id %d: invalid normal skill %d", id, skill)
			}
		}
		if int64(h.FragmentID) != 200000+int64(id) || h.NeedFragments <= 0 || c.fragments[h.FragmentID].ID != 0 {
			return fmt.Errorf("heroes.json id %d: invalid or shared fragment %d", id, h.FragmentID)
		}
		h.NormalSkillID = h.NormalSkillIDs[0]
		c.heroes[id] = h
		c.fragments[h.FragmentID] = h
		if h.Starter {
			c.starters = append(c.starters, id)
		}
	}
	slices.Sort(c.starters)
	if len(c.starters) < 1 || len(c.starters) > 5 {
		return fmt.Errorf("heroes.json: expected one to five starters")
	}
	if err := c.validateEquipment(); err != nil {
		return err
	}
	for id, p := range c.pools {
		if p.Name == "" || (p.Currency != "diamond" && p.Currency != "gold") || p.SingleCost <= 0 || p.TenCost <= 0 || p.Pity <= 0 {
			return fmt.Errorf("gacha.json id %d: invalid name, currency, cost or pity", id)
		}
		hasTarget := false
		for i, d := range p.Drops {
			h, ok := c.fragments[d.FragmentID]
			need := h.NeedFragments
			switch p.Kind {
			case "hero":
			case "weapon":
				weapon := c.equips[c.weaponFragments[d.FragmentID]]
				need = weapon.NeedFragments
				ok = weapon.ID != 0
			default:
				return fmt.Errorf("gacha.json id %d: unknown kind", id)
			}
			if !ok || (d.PityTarget && d.Count != need) || (!d.PityTarget && (d.Count <= 0 || d.Count >= need)) || d.Weight <= 0 {
				return fmt.Errorf("gacha.json id %d: invalid drop %d", id, i)
			}
			hasTarget = hasTarget || d.PityTarget
		}
		if !hasTarget {
			return fmt.Errorf("gacha.json id %d: missing pity_target", id)
		}
	}
	for id, s := range c.stages {
		if int(id) > len(c.stages) || s.Name == "" || len(s.Enemies) == 0 || len(s.FirstRewards) == 0 || len(s.NormalRewards) == 0 {
			return fmt.Errorf("stages.json id %d: nonconsecutive id or incomplete stage", id)
		}
		var prev int32
		for _, e := range s.Enemies {
			h, ok := c.heroes[e.HeroID]
			if !ok || e.Pos <= prev || e.Scale <= 0 || int64(min(h.Base.HP, h.Base.ATK, h.Base.SPD))*int64(e.Scale) < 10000 {
				return fmt.Errorf("stages.json id %d: invalid enemy at pos %d", id, e.Pos)
			}
			prev = e.Pos
		}
		for _, list := range [][]Reward{s.FirstRewards, s.NormalRewards} {
			for _, r := range list {
				if !c.validReward(r) {
					return fmt.Errorf("stages.json id %d: invalid reward %+v", id, r)
				}
			}
		}
	}
	return nil
}
