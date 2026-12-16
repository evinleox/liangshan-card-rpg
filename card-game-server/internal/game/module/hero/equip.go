package hero

import (
	"card-game-server/internal/game/attr"
	"card-game-server/internal/repo"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"

	"google.golang.org/protobuf/proto"
)

func (m *Module) equip(s *repo.PlayerState, q *pb.EquipItemReq) (proto.Message, errcode.Code) {
	cfg := m.cfg.Current()
	h := s.Heroes[q.HeroId]
	if h == nil {
		return nil, errcode.ERR_HERO_NOT_OWNED
	}
	e := s.Equips[q.EquipUid]
	if e == nil || q.EquipUid <= 0 {
		return nil, errcode.ERR_EQUIP_NOT_FOUND
	}
	spec, ok := cfg.Equip(e.CfgId)
	if !ok {
		return nil, errcode.ERR_CONFIG_NOT_FOUND
	}
	if spec.ExclusiveHeroID != 0 && spec.ExclusiveHeroID != h.HeroId {
		return nil, errcode.ERR_EQUIP_HERO_MISMATCH
	}
	if e.Slot != spec.Slot || int(e.Slot) >= len(h.EquipUids) {
		return nil, errcode.ERR_INVALID_SLOT
	}
	resp := &pb.EquipItemResp{Heroes: []*pb.Hero{h}, Equips: []*pb.Equip{e}}
	if e.OwnerHeroId == h.HeroId {
		return resp, errcode.OK
	}
	oldID := h.EquipUids[e.Slot]
	old := s.Equips[oldID]
	if oldID != 0 && (old == nil || old.OwnerHeroId != h.HeroId) {
		return nil, errcode.ERR_EQUIP_NOT_OWNED
	}
	if e.OwnerHeroId != 0 {
		prev := s.Heroes[e.OwnerHeroId]
		if prev == nil || prev.EquipUids[e.Slot] != e.EquipUid {
			return nil, errcode.ERR_EQUIP_NOT_OWNED
		}
		prev.EquipUids[e.Slot] = 0
		attr.RecalcAttr(prev, s.Equips, cfg)
		resp.Heroes = append(resp.Heroes, prev)
	}
	if oldID != 0 {
		old.OwnerHeroId = 0
		resp.Equips = append(resp.Equips, old)
	}
	h.EquipUids[e.Slot] = e.EquipUid
	e.OwnerHeroId = h.HeroId
	attr.RecalcAttr(h, s.Equips, cfg)
	return resp, errcode.OK
}

func (m *Module) unequip(s *repo.PlayerState, q *pb.UnequipItemReq) (proto.Message, errcode.Code) {
	cfg := m.cfg.Current()
	h := s.Heroes[q.HeroId]
	if h == nil {
		return nil, errcode.ERR_HERO_NOT_OWNED
	}
	if q.Slot < 0 || int(q.Slot) >= len(h.EquipUids) {
		return nil, errcode.ERR_INVALID_SLOT
	}
	id := h.EquipUids[q.Slot]
	if id == 0 {
		return nil, errcode.ERR_SLOT_EMPTY
	}
	e := s.Equips[id]
	if e == nil || e.OwnerHeroId != h.HeroId {
		return nil, errcode.ERR_EQUIP_NOT_OWNED
	}
	e.OwnerHeroId = 0
	h.EquipUids[q.Slot] = 0
	attr.RecalcAttr(h, s.Equips, cfg)
	return &pb.UnequipItemResp{Hero: h, Equip: e}, errcode.OK
}
func (m *Module) weapon(s *repo.PlayerState, q *pb.SynthesizeWeaponReq) (proto.Message, errcode.Code) {
	cfg := m.cfg.Current()
	e, ok := cfg.Equip(q.EquipCfgId)
	if !ok || e.ExclusiveHeroID == 0 {
		return nil, errcode.ERR_CONFIG_NOT_FOUND
	}
	n := int64(e.NeedFragments)
	if s.Items[e.FragmentID] < n {
		return nil, errcode.ERR_FRAGMENT_NOT_ENOUGH
	}
	remaining := spend(s, "weapon", e.FragmentID, n, 0)
	return &pb.SynthesizeWeaponResp{Equip: attr.GrantEquip(s, e, "weapon"), Remaining: remaining}, errcode.OK
}
