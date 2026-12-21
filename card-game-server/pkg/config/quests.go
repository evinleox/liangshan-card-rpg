package config

import (
	"fmt"
	"math"
	"slices"
)

type Quest struct {
	ID, Target, Activity int32
	Name, Event          string
	Rewards              []Reward
}
type Chest struct {
	Threshold int32
	Rewards   []Reward
}
type Daily struct {
	ID      int32
	Quests  []Quest
	Chests  []Chest
	Welcome []Reward
}

func (c *Config) Daily() Daily {
	d := c.daily
	d.Quests = slices.Clone(d.Quests)
	for i, q := range d.Quests {
		d.Quests[i].Rewards = slices.Clone(q.Rewards)
	}
	d.Chests = slices.Clone(d.Chests)
	for i, ch := range d.Chests {
		d.Chests[i].Rewards = slices.Clone(ch.Rewards)
	}
	d.Welcome = slices.Clone(d.Welcome)
	return d
}
func (c *Config) ValidAttachment(r Reward) bool {
	return c.validReward(r) && r.Kind != "item" && (r.Kind != "equip" || r.Count <= 10)
}
func (c *Config) loadDaily(path string) error {
	var table map[int32]Daily
	if err := readTable(path, &table, func(d Daily) int32 { return d.ID }); err != nil {
		return err
	}
	d := table[1]
	if len(table) != 1 || len(d.Quests) != 6 || len(d.Chests) != 4 {
		return fmt.Errorf("%s: expected six quests and four chests", path)
	}
	valid := func(rs []Reward, chest bool, required ...string) bool {
		seen := map[string]bool{}
		for _, r := range rs {
			if !(chest && r.Kind == "pass_exp" && r.ID == 0 && r.Count > 0) && !c.ValidAttachment(r) {
				return false
			}
			seen[r.Kind] = true
		}
		for _, k := range required {
			if !seen[k] {
				return false
			}
		}
		return len(rs) > 0
	}
	if !valid(d.Welcome, false, "gold", "diamond") {
		return fmt.Errorf("%s: invalid welcome", path)
	}
	events := map[string]bool{"login": true, "campaign": true, "arena": true, "cross_boss": true, "shop": true, "gacha": true}
	ids := map[int32]bool{}
	var total int64
	for _, q := range d.Quests {
		if q.ID <= 0 || ids[q.ID] || q.Name == "" || !events[q.Event] || q.Target <= 0 || q.Event == "login" && q.Target != 1 || q.Activity <= 0 || !valid(q.Rewards, false) {
			return fmt.Errorf("%s: invalid quest %d", path, q.ID)
		}
		ids[q.ID] = true
		delete(events, q.Event)
		total += int64(q.Activity)
	}
	if total < 100 || total > math.MaxInt32 {
		return fmt.Errorf("%s: invalid total activity", path)
	}
	for i, n := range []int32{20, 50, 80, 100} {
		ch := d.Chests[i]
		if ch.Threshold != n || !valid(ch.Rewards, true, "gold", "diamond", "pass_exp") {
			return fmt.Errorf("%s: invalid chest %d", path, n)
		}
	}
	c.daily = d
	return nil
}
