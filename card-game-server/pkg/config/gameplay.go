package config

import (
	"fmt"
	"path/filepath"
	"slices"
	"sort"
)

type Goods struct {
	ID                  int32
	Price, Limit        int64
	Name, Tab, Currency string
	LimitType           string `json:"limit_type"`
	Reward              Reward
}
type Card struct {
	ID                   int32
	Name                 string
	Days, Instant, Daily int64
}
type PassLevel struct{ Free, Premium Reward }
type Pass struct {
	ID                     int32
	ExpPerLevel            int64 `json:"exp_per_level"`
	Campaign, Arena, Gacha int64
	Levels                 []PassLevel
}
type Arena struct {
	ID             int32
	Win, Loss      int64
	WinReward      Reward `json:"win_reward"`
	LossReward     Reward `json:"loss_reward"`
	Opponents, Top int
	Bots           []Bot
}
type Bot struct {
	UID    int64
	Name   string
	Scale  int32
	Heroes []int32
}
type gameplay struct {
	shop  map[int32]Goods
	cards map[int32]Card
	pass  Pass
	arena Arena
}

func ValidShopTab(tab string) bool             { return tab == "general" || tab == "arena" || tab == "crossboss" }
func (c *Config) Goods(id int32) (Goods, bool) { g, ok := c.shop[id]; return g, ok }
func (c *Config) Card(id int32) (Card, bool)   { g, ok := c.cards[id]; return g, ok }
func sortedIDs[T any](m map[int32]T) []int32 {
	ids := make([]int32, 0, len(m))
	for id := range m {
		ids = append(ids, id)
	}
	sort.Slice(ids, func(i, j int) bool { return ids[i] < ids[j] })
	return ids
}
func (c *Config) GoodsIDs() []int32 { return sortedIDs(c.shop) }
func (c *Config) CardIDs() []int32  { return sortedIDs(c.cards) }
func (c *Config) Pass() Pass        { p := c.pass; p.Levels = slices.Clone(p.Levels); return p }
func (c *Config) Arena() Arena {
	a := c.arena
	a.Bots = slices.Clone(a.Bots)
	for i, b := range a.Bots {
		a.Bots[i].Heroes = slices.Clone(b.Heroes)
	}
	return a
}
func (c *Config) loadGameplay(dir string) error {
	if err := readTable(filepath.Join(dir, "shop.json"), &c.shop, func(v Goods) int32 { return v.ID }); err != nil {
		return err
	}
	for id, g := range c.shop {
		if g.Tab == "" {
			g.Tab = "general"
			c.shop[id] = g
		}
		if !ValidShopTab(g.Tab) || !slices.Contains([]string{"gold", "diamond", "arena_coin", "boss_coin"}, g.Currency) || g.Price <= 0 || !c.validReward(g.Reward) ||
			!(g.LimitType == "none" && g.Limit == 0 || (g.LimitType == "daily" || g.LimitType == "lifetime") && g.Limit > 0) ||
			g.Reward.Kind == "hero" {
			return fmt.Errorf("shop.json: invalid goods %d", id)
		}
	}
	if err := readTable(filepath.Join(dir, "monthlycard.json"), &c.cards, func(v Card) int32 { return v.ID }); err != nil {
		return err
	}
	for id, v := range c.cards {
		if v.Name == "" || v.Days <= 0 || v.Instant <= 0 || v.Daily <= 0 {
			return fmt.Errorf("monthlycard.json: invalid card %d", id)
		}
	}
	var passes map[int32]Pass
	if err := readTable(filepath.Join(dir, "battlepass.json"), &passes, func(v Pass) int32 { return v.ID }); err != nil {
		return err
	}
	if len(passes) != 1 {
		return fmt.Errorf("battlepass.json: expected one active season")
	}
	for _, p := range passes {
		if p.ExpPerLevel <= 0 || p.Arena <= 0 || p.Gacha <= 0 || p.Campaign <= 0 || len(p.Levels) == 0 {
			return fmt.Errorf("battlepass.json: invalid progression")
		}
		for i, v := range p.Levels {
			if !c.validReward(v.Free) || !c.validReward(v.Premium) {
				return fmt.Errorf("battlepass.json: invalid level %d", i+1)
			}
		}
		c.pass = p
	}
	var arenas map[int32]Arena
	if err := readTable(filepath.Join(dir, "arena.json"), &arenas, func(v Arena) int32 { return v.ID }); err != nil {
		return err
	}
	a := arenas[1]
	if !c.validReward(a.WinReward) || !c.validReward(a.LossReward) || a.WinReward.Kind != "arena_coin" || a.LossReward.Kind != "arena_coin" || a.WinReward.Count < a.LossReward.Count {
		return fmt.Errorf("arena.json: invalid challenge rewards")
	}
	if len(arenas) != 1 || a.Win <= 0 || a.Loss <= 0 || a.Top < 1 || a.Opponents < 3 || a.Opponents > 5 || len(a.Bots) < a.Opponents {
		return fmt.Errorf("arena.json: invalid rules")
	}
	ids := map[int64]bool{}
	for _, b := range a.Bots {
		if b.UID >= 0 || ids[b.UID] || b.Scale <= 0 || len(b.Heroes) != 5 {
			return fmt.Errorf("arena.json: invalid bot %d", b.UID)
		}
		ids[b.UID] = true
		seen := map[int32]bool{}
		for _, id := range b.Heroes {
			if c.heroes[id].ID == 0 || seen[id] {
				return fmt.Errorf("arena.json: invalid bot hero %d", id)
			}
			seen[id] = true
		}
	}
	c.arena = a
	return nil
}
