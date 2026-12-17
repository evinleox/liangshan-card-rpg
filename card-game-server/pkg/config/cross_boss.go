package config

import (
	"fmt"
	"math"
	"slices"
)

type CrossBoss struct {
	ID              int32
	Name            string
	Base            Attr
	NormalSkillIDs  []int32 `json:"normal_skill_ids"`
	UltimateSkillID int32   `json:"ultimate_skill_id"`
	DailyLimit      int32   `json:"daily_limit"`
	Top             int32
	TitleDays       int32 `json:"title_days"`
	Participation   []Reward
	DamageBonus     []DamageBonus `json:"damage_bonus"`
	Weekly          []BossTier
}

type DamageBonus struct {
	MinDamage int64 `json:"min_damage"`
	Bonus     int32
}

// ChallengeRewards grants the highest qualifying tier once, on top of base pay.
func (b CrossBoss) ChallengeRewards(damage int64) []Reward {
	out := slices.Clone(b.Participation)
	for i, r := range out {
		if r.Kind != "boss_coin" {
			continue
		}
		for _, tier := range b.DamageBonus {
			if damage < tier.MinDamage {
				break
			}
			out[i].Count = r.Count + tier.Bonus
		}
	}
	return out
}

type BossTier struct {
	From, To int32
	TitleID  int32 `json:"title_id"`
	Title    string
	Rewards  []Reward
}

func (c *Config) CrossBoss() CrossBoss {
	b := c.boss
	b.NormalSkillIDs = slices.Clone(b.NormalSkillIDs)
	b.Participation = slices.Clone(b.Participation)
	b.DamageBonus = slices.Clone(b.DamageBonus)
	b.Weekly = slices.Clone(b.Weekly)
	for i, tier := range b.Weekly {
		b.Weekly[i].Rewards = slices.Clone(tier.Rewards)
	}
	return b
}

func (c *Config) loadBoss(path string) error {
	var rows map[int32]CrossBoss
	if err := readTable(path, &rows, func(b CrossBoss) int32 { return b.ID }); err != nil {
		return err
	}
	if len(rows) != 1 {
		return fmt.Errorf("%s: expected one active boss", path)
	}
	for _, b := range rows {
		c.boss = b
	}
	b := c.boss
	if b.Name == "" || b.Base.HP <= 0 || b.Base.ATK <= 0 || b.Base.DEF < 0 || b.Base.SPD <= 0 || b.Top <= 0 || b.DailyLimit <= 0 || b.TitleDays != 7 {
		return fmt.Errorf("%s: invalid stats, limits or title lifetime", path)
	}
	if len(b.NormalSkillIDs) != 3 {
		return fmt.Errorf("%s: expected three normal skills", path)
	}
	for _, id := range append(slices.Clone(b.NormalSkillIDs), b.UltimateSkillID) {
		if c.skills[id].ID == 0 {
			return fmt.Errorf("%s: missing skill %d", path, id)
		}
	}
	if len(b.Participation) == 0 || len(b.Weekly) == 0 {
		return fmt.Errorf("%s: empty reward table", path)
	}
	var base int32
	for _, r := range b.Participation {
		if r.Kind == "boss_coin" {
			if base != 0 {
				return fmt.Errorf("%s: duplicate boss_coin", path)
			}
			base = r.Count
		}
		if !c.validReward(r) {
			return fmt.Errorf("%s: invalid participation reward", path)
		}
	}
	if base <= 0 {
		return fmt.Errorf("%s: missing boss_coin participation reward", path)
	}
	var prev DamageBonus
	for _, tier := range b.DamageBonus {
		if tier.MinDamage <= prev.MinDamage || tier.MinDamage > int64(b.Base.HP) || tier.Bonus <= prev.Bonus || tier.Bonus > math.MaxInt32-base {
			return fmt.Errorf("%s: invalid damage bonus", path)
		}
		prev = tier
	}
	titles := map[int32]bool{}
	next := int32(1)
	for _, t := range b.Weekly {
		if t.From != next || t.To < t.From || t.To > b.Top || t.TitleID <= 0 || titles[t.TitleID] || t.Title == "" {
			return fmt.Errorf("%s: invalid rank range or title at %d", path, next)
		}
		titles[t.TitleID] = true
		next = t.To + 1
		diamonds, fragments, coins := false, false, false
		for _, r := range t.Rewards {
			if !c.validReward(r) || (r.Kind != "boss_coin" && r.Kind != "diamond" && (r.Kind != "fragment" || c.weaponFragments[r.ID] == 0)) {
				return fmt.Errorf("%s: invalid weekly reward at %d", path, t.From)
			}
			coins = coins || r.Kind == "boss_coin"
			diamonds = diamonds || r.Kind == "diamond"
			fragments = fragments || r.Kind == "fragment"
		}
		if t.From <= 3 && !fragments {
			return fmt.Errorf("%s: missing weapon fragment reward at %d", path, t.From)
		}
		if !coins {
			return fmt.Errorf("%s: missing weekly boss_coin at %d", path, t.From)
		}
		if !diamonds {
			return fmt.Errorf("%s: missing diamond reward at %d", path, t.From)
		}
	}
	if b.Weekly[len(b.Weekly)-1].To != b.Top {
		return fmt.Errorf("%s: incomplete weekly tiers", path)
	}
	return nil
}
