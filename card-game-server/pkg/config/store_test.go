package config

import (
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
	"testing"
)

func copyTables(t *testing.T, atk string) string {
	t.Helper()
	dir := t.TempDir()
	paths, err := filepath.Glob(filepath.Join(sample, "*.json"))
	if err != nil {
		t.Fatal(err)
	}
	for _, p := range paths {
		b, err := os.ReadFile(p)
		if err != nil {
			t.Fatal(err)
		}
		if filepath.Base(p) == "heroes.json" {
			b = []byte(strings.Replace(string(b), `"atk": 225`, `"atk": `+atk, 1))
		}
		if err := os.WriteFile(filepath.Join(dir, filepath.Base(p)), b, 0600); err != nil {
			t.Fatal(err)
		}
	}
	return dir
}

func TestAtomicReload(t *testing.T) {
	c, err := Load(sample)
	if err != nil {
		t.Fatal(err)
	}
	store := NewStore(c)
	valid := copyTables(t, "444")
	invalid := copyTables(t, "0")
	late := copyTables(t, "333")
	if err := os.WriteFile(filepath.Join(late, "cross_boss.json"), []byte("[]"), 0600); err != nil {
		t.Fatal(err)
	}
	calls := 0
	store.OnReload(func(v *Config) {
		calls++
		if store.Current() != v {
			t.Error("callback before publish")
		}
	})
	var wg sync.WaitGroup
	stop := make(chan struct{})
	for i := 0; i < 32; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for {
				select {
				case <-stop:
					return
				default:
				}
				runtime.Gosched()
				v := store.Current()
				h, ok := v.Hero(1002)
				if !ok || h.Base.ATK != 225 && h.Base.ATK != 444 {
					t.Error("partial snapshot")
					return
				}
				if _, ok := v.Skill(h.UltimateSkillID); !ok {
					t.Error("missing skill")
					return
				}
			}
		}()
	}
	defer func() { close(stop); wg.Wait() }()
	for i := 0; i < 6; i++ {
		if err := store.Reload(valid); err != nil {
			t.Fatal(err)
		}
		good := store.Current()
		if h, _ := good.Hero(1002); h.Base.ATK != 444 {
			t.Fatal(h)
		}
		for _, dir := range []string{invalid, late} {
			if store.Reload(dir) == nil || store.Current() != good {
				t.Fatal("failed reload replaced live snapshot")
			}
		}
		if err := store.Reload(sample); err != nil {
			t.Fatal(err)
		}
	}
	if calls != 12 {
		t.Fatal(calls)
	}
	if h, _ := c.Hero(1002); h.Base.ATK != 225 {
		t.Fatal("old config mutated")
	}
}
