package config

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestTowerBondReload(t *testing.T) {
	c, err := Load(sample)
	if err != nil {
		t.Fatal(err)
	}
	if len(c.Bonds()) != 6 || !c.Modules()["tower"] || c.TowerFloors() != 30 {
		t.Fatal("incomplete tables")
	}
	for i := int32(1); i <= 30; i++ {
		f, ok := c.TowerFloor(i)
		if !ok || f.IsBoss != (i%5 == 0) || f.IsBoss != (f.BossHeroID != 0) {
			t.Fatal(f)
		}
		f.Enemies[0].HeroID = 0
		f.SweepRewards[0].Count = 0
		v, _ := c.TowerFloor(i)
		if v.Enemies[0].HeroID == 0 || v.SweepRewards[0].Count == 0 {
			t.Fatal("mutable floor")
		}
	}
	c.Bonds()[0].HeroIDs[0] = 0
	if c.Bonds()[0].HeroIDs[0] != 1001 {
		t.Fatal("mutable bond")
	}
	dir := copyTables(t, "225")
	change := func(table, from, to string) {
		path := filepath.Join(dir, table+".json")
		data, err := os.ReadFile(path)
		if err != nil {
			t.Fatal(err)
		}
		if err = os.WriteFile(path, []byte(strings.Replace(string(data), from, to, 1)), 0600); err != nil {
			t.Fatal(err)
		}
	}
	store := NewStore(c)
	change("bonds", "1004", "1001")
	change("tower", `"scale": 1800`, `"scale": 1900`)
	if store.Reload(dir) == nil || store.Current() != c {
		t.Fatal("accepted duplicate bond or partial publication")
	}
	change("bonds", "1001", "1004")
	change("bonds", `"start_rage": 15`, `"start_rage": 20`)
	if err = store.Reload(dir); err != nil {
		t.Fatal(err)
	}
	next := store.Current()
	f, _ := next.TowerFloor(1)
	if next.Bonds()[0].StartRage != 20 || f.Enemies[0].Scale != 1900 {
		t.Fatal("stale config")
	}
	change("tower", `"count": 110`, `"count": 2147483647`)
	if store.Reload(dir) == nil || store.Current() != next {
		t.Fatal("sweep overflow")
	}
}
