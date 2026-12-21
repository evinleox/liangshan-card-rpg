package config

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"maps"
	"os"
	"path/filepath"
)

type Growth struct {
	EnhanceStep   int64 `json:"enhance_step"`
	EnhancePct    int64 `json:"enhance_pct"`
	ReforgeGold   int64 `json:"reforge_gold"`
	LockDiamond   int64 `json:"lock_diamond"`
	Diamond, Gold int64
	StarBonus     int64 `json:"star_bonus"`
	StarFragments int64 `json:"star_fragments"`
	StarGold      int64 `json:"star_gold"`
}

func (c *Config) Growth() Growth           { return c.growth }
func (c *Config) Modules() map[string]bool { return maps.Clone(c.modules) }
func (c *Config) NextRarity(name string) (Rarity, bool) {
	r, ok := c.Rarity(name)
	if !ok {
		return Rarity{}, false
	}
	next, ok := c.rarities[r.ID+1]
	return next, ok
}
func (c *Config) loadSettings(dir string) error {
	var flags map[string]*bool
	for name, dst := range map[string]any{"modules.json": &flags, "growth.json": &c.growth} {
		b, err := os.ReadFile(filepath.Join(dir, name))
		if err != nil {
			return err
		}
		d := json.NewDecoder(bytes.NewReader(b))
		d.DisallowUnknownFields()
		if err := d.Decode(dst); err != nil {
			return fmt.Errorf("%s: %w", name, err)
		}
		if d.Decode(new(any)) != io.EOF {
			return fmt.Errorf("%s: trailing data", name)
		}
	}
	g := c.growth
	if g.EnhanceStep <= 0 || g.EnhanceStep > 1e9 || g.EnhancePct <= 0 || g.EnhancePct > 10000 || g.ReforgeGold <= 0 || g.LockDiamond <= 0 || g.LockDiamond > 1e9 || g.Diamond < 0 || g.Gold < 0 || g.StarBonus <= 0 || g.StarGold <= 0 || g.StarFragments <= 0 {
		return fmt.Errorf("growth.json: invalid growth")
	}
	c.modules = make(map[string]bool)
	for k, v := range flags {
		if k == "" || k == "hero" || v == nil {
			return fmt.Errorf("modules.json: invalid flag %q", k)
		}
		c.modules[k] = *v
	}
	for _, k := range []string{"campaign", "arena", "gacha", "battlepass", "monthlycard", "shop", "cross_boss", "quest", "mail", "chat", "tower"} {
		if flags[k] == nil {
			return fmt.Errorf("modules.json: missing %s", k)
		}
	}
	return nil
}
