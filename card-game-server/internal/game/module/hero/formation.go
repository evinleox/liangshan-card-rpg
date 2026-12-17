package hero

import (
	"cmp"
	"slices"

	"card-game-server/internal/repo"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"

	"google.golang.org/protobuf/proto"
)

func (m *Module) formation(s *repo.PlayerState, q *pb.SetFormationReq) (proto.Message, errcode.Code) {
	f := q.Formation
	if f == nil || (f.Type != pb.FormationType_FORMATION_PVE && f.Type != pb.FormationType_FORMATION_PVP_DEF) || len(f.Members) < 1 || len(f.Members) > 5 {
		return nil, errcode.ERR_INVALID_FORMATION
	}
	var positions [6]bool
	seen := map[int32]bool{}
	for _, p := range f.Members {
		if p == nil || p.Pos < 1 || p.Pos > 5 || positions[p.Pos] {
			return nil, errcode.ERR_INVALID_POSITION
		}
		if seen[p.HeroId] {
			return nil, errcode.ERR_DUPLICATE_HERO
		}
		if s.Heroes[p.HeroId] == nil {
			return nil, errcode.ERR_HERO_NOT_OWNED
		}
		positions[p.Pos] = true
		seen[p.HeroId] = true
	}
	v := proto.Clone(f).(*pb.Formation)
	slices.SortFunc(v.Members, func(a, b *pb.Position) int { return cmp.Compare(a.Pos, b.Pos) })
	s.Formations[v.Type] = v
	return &pb.SetFormationResp{Formation: v}, errcode.OK
}

func keys[K cmp.Ordered, V any](m map[K]V) []K {
	ids := make([]K, 0, len(m))
	for k := range m {
		ids = append(ids, k)
	}
	slices.Sort(ids)
	return ids
}

func (m *Module) info(s *repo.PlayerState, _ *pb.PlayerInfoReq) (proto.Message, errcode.Code) {
	resp := &pb.PlayerInfoResp{Uid: s.UID, Nickname: s.Nickname, Diamond: s.Diamond, Gold: s.Gold, ArenaCoin: s.ArenaCoin, BossCoin: s.BossCoin, MaxStageId: s.MaxStageID, PvpScore: s.Score}
	resp.EquippedTitleId = s.ActiveTitleID(m.now().Unix())
	for _, id := range keys(s.Titles) {
		v := s.Titles[id]
		resp.Titles = append(resp.Titles, &pb.PlayerTitle{TitleId: id, Name: v.Name, ExpireAt: v.ExpireAt})
	}
	for _, k := range keys(s.Formations) {
		resp.Formations = append(resp.Formations, s.Formations[k])
	}
	return resp, errcode.OK
}

func (m *Module) list(s *repo.PlayerState, _ *pb.HeroListReq) (proto.Message, errcode.Code) {
	resp := &pb.HeroListResp{}
	for _, k := range keys(s.Heroes) {
		resp.Heroes = append(resp.Heroes, s.Heroes[k])
	}
	return resp, errcode.OK
}

func (m *Module) bag(s *repo.PlayerState, _ *pb.BagListReq) (proto.Message, errcode.Code) {
	resp := &pb.BagListResp{}
	for _, k := range keys(s.Items) {
		resp.Items = append(resp.Items, &pb.Item{ItemId: k, Count: s.Items[k]})
	}
	for _, k := range keys(s.Equips) {
		resp.Equips = append(resp.Equips, s.Equips[k])
	}
	return resp, errcode.OK
}
