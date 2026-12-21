package config

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestQuestReload(t *testing.T) {
	c, err := Load(sample)
	if err != nil {
		t.Fatal(err)
	}
	d := c.Daily()
	d.Chests[0].Rewards[0].Count = 0
	d.Quests[0].Rewards[0].Count = 0
	if c.Daily().Chests[0].Rewards[0].Count == 0 || c.Daily().Quests[0].Rewards[0].Count == 0 {
		t.Fatal("mutable rewards")
	}
	s := NewStore(c)
	dir := copyTables(t, "225")
	path := filepath.Join(dir, "quests.json")
	raw, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	for _, tc := range []struct{ from, to string }{{"pass_exp", "unknown"}, {`"threshold": 20`, `"threshold": 21`}, {`"event": "shop"`, `"event": "arena"`}} {
		if err = os.WriteFile(path, []byte(strings.Replace(string(raw), tc.from, tc.to, 1)), 0600); err != nil {
			t.Fatal(err)
		}
		if s.Reload(dir) == nil || s.Current() != c {
			t.Fatal(tc)
		}
	}
	if err = os.WriteFile(path, []byte(strings.Replace(string(raw), `"count": 500`, `"count": 501`, 1)), 0600); err != nil {
		t.Fatal(err)
	}
	if err = s.Reload(dir); err != nil || s.Current().Daily().Quests[0].Rewards[0].Count != 501 {
		t.Fatal(err)
	}
}
