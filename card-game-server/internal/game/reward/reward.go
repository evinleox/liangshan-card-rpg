// Package reward applies validated configuration rewards within a player transaction.
package reward

import (
	"fmt"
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
func Grant(s *repo.PlayerState, c *config.Config, reason string, r config.Reward, mult int64) *pb.Reward {
	v := Item(r)
	v.Count *= mult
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
	case "diamond":
		s.Diamond += v.Count
		s.Record(reason, v.Kind, v.Count, s.Diamond)
	case "gold":
		s.Gold += v.Count
		s.Record(reason, v.Kind, v.Count, s.Gold)
	case "item", "fragment":
		s.Items[v.Id] += v.Count
		s.Record(reason, fmt.Sprintf("item:%d", v.Id), v.Count, s.Items[v.Id])
	case "equip":
		spec, _ := c.Equip(v.Id)
		for i := int64(0); i < v.Count; i++ {
			attr.GrantEquip(s, spec, reason)
		}
	}
	return v
}
