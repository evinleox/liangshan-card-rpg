package hero

import (
	"fmt"

	"card-game-server/internal/game/attr"
	"card-game-server/internal/repo"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"

	"google.golang.org/protobuf/proto"
)

func (m *Module) synthesize(s *repo.PlayerState, q *pb.SynthesizeHeroReq) (proto.Message, errcode.Code) {
	cfg := m.cfg.Current()
	spec, ok := cfg.Hero(q.HeroId)
	if !ok {
		return nil, errcode.ERR_HERO_NOT_FOUND
	}
	if s.Heroes[spec.ID] != nil {
		return nil, errcode.ERR_HERO_ALREADY_OWNED
	}
	cost := int64(spec.NeedFragments)
	if s.Items[spec.FragmentID] < cost {
		return nil, errcode.ERR_FRAGMENT_NOT_ENOUGH
	}
	h := attr.NewHero(spec)
	attr.RecalcAttr(h, s.Equips, cfg)
	remaining := spend(s, "synthesize", spec.FragmentID, cost, 0)
	s.Heroes[spec.ID] = h
	s.Record("synthesize", fmt.Sprintf("hero:%d", spec.ID), 1, 1)
	return &pb.SynthesizeHeroResp{Hero: h, Remaining: remaining}, errcode.OK
}

func spend(s *repo.PlayerState, reason string, id int32, count, gold int64) *pb.Item {
	s.Items[id] -= count
	s.Gold -= gold
	s.Record(reason, fmt.Sprintf("item:%d", id), -count, s.Items[id])
	s.Record(reason, "gold", -gold, s.Gold)
	return &pb.Item{ItemId: id, Count: s.Items[id]}
}

func (m *Module) upgrade(s *repo.PlayerState, id int32, star bool) (proto.Message, errcode.Code) {
	cfg := m.cfg.Current()
	spec, ok := cfg.Hero(id)
	if !ok {
		return nil, errcode.ERR_HERO_NOT_FOUND
	}
	h := s.Heroes[id]
	if h == nil {
		return nil, errcode.ERR_HERO_NOT_OWNED
	}
	var fragments, gold int64
	var next string
	reason := "upgrade_rarity"
	if star {
		if h.Star >= 5 {
			return nil, errcode.ERR_HERO_MAX_STAR
		}
		g := cfg.Growth()
		fragments, gold = int64(h.Star)*g.StarFragments, int64(h.Star)*g.StarGold
		reason = "upgrade_star"
	} else {
		tier, ok := cfg.NextRarity(h.Rarity)
		if !ok {
			return nil, errcode.ERR_HERO_MAX_RARITY
		}
		fragments, gold, next = int64(tier.Fragments), int64(tier.Gold), tier.Name
	}
	if s.Items[spec.FragmentID] < fragments {
		return nil, errcode.ERR_FRAGMENT_NOT_ENOUGH
	}
	if s.Gold < gold {
		return nil, errcode.ERR_CURRENCY_NOT_ENOUGH
	}
	remaining := spend(s, reason, spec.FragmentID, fragments, gold)
	if star {
		h.Star++
	} else {
		h.Rarity = next
	}
	attr.RecalcAttr(h, s.Equips, cfg)
	if star {
		return &pb.UpgradeHeroStarResp{Hero: h, Remaining: remaining, Gold: s.Gold}, errcode.OK
	}
	return &pb.UpgradeHeroRarityResp{Hero: h, Remaining: remaining, Gold: s.Gold}, errcode.OK
}

func (m *Module) rarity(s *repo.PlayerState, q *pb.UpgradeHeroRarityReq) (proto.Message, errcode.Code) {
	return m.upgrade(s, q.HeroId, false)
}

func (m *Module) star(s *repo.PlayerState, q *pb.UpgradeHeroStarReq) (proto.Message, errcode.Code) {
	return m.upgrade(s, q.HeroId, true)
}
