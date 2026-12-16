package config

import (
	"fmt"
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
	Weekly          []BossTier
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
	for _, r := range b.Participation {
		if !c.validReward(r) {
			return fmt.Errorf("%s: invalid participation reward", path)
		}
	}
	titles := map[int32]bool{}
	next := int32(1)
	for _, t := range b.Weekly {
		if t.From != next || t.To < t.From || t.To > b.Top || t.TitleID <= 0 || titles[t.TitleID] || t.Title == "" {
			return fmt.Errorf("%s: invalid rank range or title at %d", path, next)
		}
		titles[t.TitleID] = true
		next = t.To + 1
		diamonds, fragments := false, false
		for _, r := range t.Rewards {
			if !c.validReward(r) || (r.Kind != "diamond" && (r.Kind != "fragment" || c.weaponFragments[r.ID] == 0)) {
				return fmt.Errorf("%s: invalid weekly reward at %d", path, t.From)
			}
			diamonds = diamonds || r.Kind == "diamond"
			fragments = fragments || r.Kind == "fragment"
		}
		if t.From <= 3 && !fragments {
			return fmt.Errorf("%s: missing weapon fragment reward at %d", path, t.From)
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
