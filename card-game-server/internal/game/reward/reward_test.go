package reward

import (
	"math"
	"testing"

	"card-game-server/internal/repo"
	"card-game-server/pkg/config"
)

func TestCoinGrant(t *testing.T) {
	s := &repo.PlayerState{UID: 17}
	for i, k := range []string{"gold", "diamond", "arena_coin", "boss_coin"} {
		drop := config.Reward{Kind: k, Count: 3}
		if got := Grant(s, nil, "test", drop, 1<<32); got == nil || got.Count != 3<<32 || got.Kind != k {
			t.Fatal(got)
		}
		a := s.Pending[i]
		if a.UID != 17 || a.Reason != "test" || a.Asset != k || a.Delta != 3<<32 || a.After != a.Delta || a.TS == 0 {
			t.Fatal(a)
		}
		b := Balance(s, k)
		*b = math.MaxInt64 - 4
		if Fits(s, []config.Reward{drop, drop}) || Grant(s, nil, "test", drop, 2) != nil || Grant(s, nil, "test", drop, math.MaxInt64) != nil || *b != math.MaxInt64-4 || len(s.Pending) != i+1 {
			t.Fatal("overflow", k)
		}
	}
	if Balance(s, "unknown") != nil {
		t.Fatal("unknown currency")
	}
}
