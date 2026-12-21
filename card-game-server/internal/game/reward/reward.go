// Package reward applies validated configuration rewards within a player transaction.
package reward

import (
	"fmt"
	"math"
	"time"

	"card-game-server/internal/game/attr"
	"card-game-server/internal/repo"
	"card-game-server/pkg/config"
	"card-game-server/pkg/pb"
)

func Day(t time.Time) int64 { return (t.Unix() + 8*3600) / 86400 }
func Season(s *repo.PlayerState, p config.Pass) *repo.PassState {
	if s.Pass.SeasonID != p.ID {
		s.Pass = repo.PassState{SeasonID: p.ID, Free: map[int32]bool{}, Paid: map[int32]bool{}}
	}
	return &s.Pass
}
func AddExp(s *repo.PlayerState, p config.Pass, amount int64, reason string) {
	Season(s, p).Exp += amount
	s.Record(reason, "bp_exp", amount, s.Pass.Exp)
}
func Item(r config.Reward) *pb.Reward {
	return &pb.Reward{Kind: r.Kind, Id: r.ID, Count: int64(r.Count)}
}

// Balance returns the wallet field owned by the current actor transaction.
// Unknown currency names never fall back to gold.
func Balance(s *repo.PlayerState, kind string) *int64 {
	switch kind {
	case "gold":
		return &s.Gold
	case "diamond":
		return &s.Diamond
	case "arena_coin":
		return &s.ArenaCoin
	case "boss_coin":
		return &s.BossCoin
	}
	return nil
}

// Fits checks a batch before a remote settlement consumes a ticket or prize.
func Fits(s *repo.PlayerState, items []config.Reward) bool {
	type asset struct {
		kind string
		id   int32
	}
	totals := map[asset]int64{}
	for _, r := range items {
		key := asset{r.Kind, r.ID}
		var balance int64
		if b := Balance(s, r.Kind); b != nil {
			if r.ID != 0 {
				return false
			}
			balance = *b
		} else if r.Kind == "item" || r.Kind == "fragment" {
			key.kind = "item"
			balance = s.Items[r.ID]
		} else {
			continue
		}
		if r.Count <= 0 || balance < 0 || int64(r.Count) > math.MaxInt64-balance-totals[key] {
			return false
		}
		totals[key] += int64(r.Count)
	}
	return true
}

// Grant returns nil on invalid amounts or overflow. Callers reject the actor
// transaction in that case, including any staged costs and audit records.
func Grant(s *repo.PlayerState, c *config.Config, reason string, r config.Reward, mult int64) *pb.Reward {
	v := Item(r)
	if mult <= 0 || v.Count <= 0 || mult > math.MaxInt64/v.Count {
		return nil
	}
	v.Count *= mult
	if balance := Balance(s, v.Kind); balance != nil {
		if v.Id != 0 || *balance < 0 || *balance > math.MaxInt64-v.Count {
			return nil
		}
		*balance += v.Count
		s.Record(reason, v.Kind, v.Count, *balance)
		return v
	}
	if v.Kind == "hero" {
		spec, _ := c.Hero(v.Id)
		if s.Heroes[v.Id] == nil {
			h := attr.NewHero(spec)
			attr.RecalcAttr(h, s.Equips, c)
			s.Heroes[v.Id] = h
			s.Record(reason, fmt.Sprintf("hero:%d", v.Id), 1, 1)
			return v
		}
		v.Kind = "fragment"
		v.Id = spec.FragmentID
		v.Count = int64(spec.NeedFragments)
	}
	switch v.Kind {
	case "pass_exp":
		pass := c.Pass()
		if Season(s, pass).Exp > math.MaxInt64-v.Count {
			return nil
		}
		AddExp(s, pass, v.Count, reason)
	case "item", "fragment":
		if s.Items[v.Id] > math.MaxInt64-v.Count {
			return nil
		}
		s.Items[v.Id] += v.Count
		s.Record(reason, fmt.Sprintf("item:%d", v.Id), v.Count, s.Items[v.Id])
	case "equip":
		spec, _ := c.Equip(v.Id)
		for i := int64(0); i < v.Count; i++ {
			attr.GrantEquip(s, spec, reason)
		}
	default:
		return nil
	}
	return v
}
func GrantBatch(s *repo.PlayerState, c *config.Config, reason string, rs []config.Reward) ([]*pb.Reward, bool) {
	if !Fits(s, rs) {
		return nil, false
	}
	out := make([]*pb.Reward, 0, len(rs))
	for _, r := range rs {
		v := Grant(s, c, reason, r, 1)
		if v == nil {
			return nil, false
		}
		out = append(out, v)
	}
	return out, true
}
