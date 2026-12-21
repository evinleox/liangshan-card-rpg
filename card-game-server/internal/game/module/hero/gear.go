package hero

import (
	"crypto/rand"
	"fmt"
	"math/big"

	"card-game-server/internal/game/attr"
	"card-game-server/internal/repo"
	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
	"google.golang.org/protobuf/proto"
)

func (m *Module) bonds(s *repo.PlayerState, _ *pb.BondListReq) (proto.Message, errcode.Code) {
	return &pb.BondListResp{Bonds: attr.Bonds(s, m.cfg.Current())}, errcode.OK
}

func gear(s *repo.PlayerState, id int64) (*pb.Equip, *pb.Hero, errcode.Code) {
	e := s.Equips[id]
	if e == nil {
		return nil, nil, errcode.ERR_EQUIP_NOT_FOUND
	}
	if e.OwnerHeroId == 0 {
		return e, nil, errcode.OK
	}
	h := s.Heroes[e.OwnerHeroId]
	if h == nil || e.Slot < 0 || int(e.Slot) >= len(h.EquipUids) || h.EquipUids[e.Slot] != id {
		return nil, nil, errcode.ERR_EQUIP_NOT_OWNED
	}
	return e, h, errcode.OK
}

func (m *Module) enhance(s *repo.PlayerState, q *pb.EquipEnhanceReq) (proto.Message, errcode.Code) {
	e, h, code := gear(s, q.EquipUid)
	if code != errcode.OK {
		return nil, code
	}
	if e.Level >= config.MaxEquipLevel {
		return nil, errcode.ERR_EQUIP_MAX_LEVEL
	}
	c := m.cfg.Current()
	spec, ok := c.Equip(e.CfgId)
	if !ok || e.Level < 0 {
		return nil, errcode.ERR_CONFIG_NOT_FOUND
	}
	cost := int64(e.Level+1) * c.Growth().EnhanceStep
	if s.Gold < cost {
		return nil, errcode.ERR_CURRENCY_NOT_ENOUGH
	}
	s.Gold -= cost
	e.Level++
	attr.ApplyLevel(e, spec, c.Growth())
	s.Record("equip.enhance", "gold", -cost, s.Gold)
	s.Record("equip.enhance", fmt.Sprintf("equip:%d:level", e.EquipUid), 1, int64(e.Level))
	if h != nil {
		attr.RecalcAttr(h, s.Equips, c)
	}
	return &pb.EquipEnhanceResp{Equip: e, Hero: h, Gold: s.Gold}, errcode.OK
}

func (m *Module) reforge(s *repo.PlayerState, q *pb.EquipReforgeReq) (proto.Message, errcode.Code) {
	e, h, code := gear(s, q.EquipUid)
	if code != errcode.OK {
		return nil, code
	}
	if e.Slot <= 0 || e.Slot >= config.SlotCount || len(e.Affixes) == 0 {
		return nil, errcode.ERR_EQUIP_NO_AFFIX
	}
	locked := make([]bool, len(e.Affixes))
	if len(q.LockIndices) >= len(locked) {
		return nil, errcode.ERR_INVALID_ARGUMENT
	}
	for _, i := range q.LockIndices {
		if i < 0 || int(i) >= len(locked) || locked[i] {
			return nil, errcode.ERR_INVALID_ARGUMENT
		}
		locked[i] = true
	}
	c := m.cfg.Current()
	g := c.Growth()
	diamonds := int64(len(q.LockIndices)) * g.LockDiamond
	if s.Gold < g.ReforgeGold || s.Diamond < diamonds {
		return nil, errcode.ERR_CURRENCY_NOT_ENOUGH
	}
	pool := c.AffixPool(e.CfgId)
	rolled := make([]*pb.Affix, len(locked))
	for i, old := range e.Affixes {
		if locked[i] {
			rolled[i] = old
			continue
		}
		var choices []*pb.Affix
		for _, a := range pool {
			v := attr.Affix(a)
			if !proto.Equal(v, old) {
				choices = append(choices, v)
			}
		}
		if len(choices) == 0 {
			return nil, errcode.ERR_CONFIG_NOT_FOUND
		}
		idx, err := rand.Int(rand.Reader, big.NewInt(int64(len(choices))))
		if err != nil {
			return nil, errcode.ERR_INTERNAL
		}
		rolled[i] = choices[idx.Int64()]
	}
	e.Affixes = rolled
	s.Gold -= g.ReforgeGold
	s.Diamond -= diamonds
	reason := fmt.Sprintf("equip.reforge:%d", e.EquipUid)
	s.Record(reason, "gold", -g.ReforgeGold, s.Gold)
	if diamonds > 0 {
		s.Record(reason, "diamond", -diamonds, s.Diamond)
	}
	if h != nil {
		attr.RecalcAttr(h, s.Equips, c)
	}
	return &pb.EquipReforgeResp{Equip: e, Hero: h, Gold: s.Gold, Diamond: s.Diamond}, errcode.OK
}
