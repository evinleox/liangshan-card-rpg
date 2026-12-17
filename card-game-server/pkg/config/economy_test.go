package config

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestEconomyReload(t *testing.T) {
	cfg, err := Load(sample)
	if err != nil {
		t.Fatal(err)
	}
	store := NewStore(cfg)
	dir := copyTables(t, "225")
	path := filepath.Join(dir, "shop.json")
	data, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	apply := func(s string) error {
		if err := os.WriteFile(path, []byte(s), 0600); err != nil {
			t.Fatal(err)
		}
		return store.Reload(dir)
	}
	good := strings.Replace(string(data), `"tab": "general",`, "", 1)
	good = strings.Replace(good, `"price": 100,`, `"price": 117,`, 1)
	good = strings.Replace(good, `"tab": "arena"`, `"tab": "crossboss"`, 1)
	good = strings.Replace(good, `"currency": "arena_coin"`, `"currency": "boss_coin"`, 1)
	if err = apply(good); err != nil {
		t.Fatal(err)
	}
	prev := store.Current()
	if g, _ := prev.Goods(101); g.Tab != "crossboss" || g.Currency != "boss_coin" {
		t.Fatal(g)
	}
	if g, _ := prev.Goods(1); g.Tab != "general" {
		t.Fatal(g)
	}
	if g, _ := prev.Goods(3); g.Price != 117 {
		t.Fatal(g)
	}
	for _, bad := range []string{strings.Replace(good, `"tab": "arena"`, `"tab": "invalid"`, 1), strings.Replace(good, `"currency": "boss_coin"`, `"currency": "invalid"`, 1)} {
		if apply(bad) == nil || store.Current() != prev {
			t.Fatal("bad shop replaced active tables")
		}
	}
}

func TestBossCoinTiers(t *testing.T) {
	cfg, err := Load(sample)
	if err != nil {
		t.Fatal(err)
	}
	b := cfg.CrossBoss()
	for damage, want := range map[int64]int32{0: 80, 4999: 80, 5000: 100, 14999: 100, 15000: 120, 29999: 120, 30000: 160, 10000000: 160} {
		var got int32
		for _, v := range b.ChallengeRewards(damage) {
			if v.Kind == "boss_coin" {
				got += v.Count
			}
		}
		if got != want {
			t.Fatal(damage, got)
		}
	}
	b.DamageBonus[0].Bonus = 0
	if cfg.CrossBoss().DamageBonus[0].Bonus != 20 {
		t.Fatal("mutable config")
	}
	for i, tier := range b.Weekly {
		var coins int32
		for _, v := range tier.Rewards {
			if v.Kind == "boss_coin" {
				coins += v.Count
			}
		}
		if coins != []int32{2000, 1200, 800, 400}[i] {
			t.Fatal(tier)
		}
	}
}
