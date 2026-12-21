package hero_test

import (
	"context"
	"testing"

	"card-game-server/internal/game/attr"
	"card-game-server/internal/game/modtest"
	"card-game-server/internal/game/module/hero"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
	"google.golang.org/protobuf/proto"
)

func TestEnhanceAndReforge(t *testing.T) {
	h := modtest.New(t)
	ctx := context.Background()
	p := attr.NewPlayer(1, h.C)
	p.Gold = 61500
	spec, _ := h.C.Equip(3011)
	e := attr.GrantEquip(p, spec, "test")
	if err := h.DB.Save(ctx, p); err != nil {
		t.Fatal(err)
	}
	hero.New(h.C).Register(h.R.ForModule("hero"))
	h.Call(pb.CmdID_CMD_EQUIP_ITEM_REQ, &pb.EquipItemReq{HeroId: 1002, EquipUid: e.EquipUid}, 0)
	const enhance = pb.CmdID_CMD_EQUIP_ENHANCE_REQ
	const reforge = pb.CmdID_CMD_EQUIP_REFORGE_REQ
	q := &pb.EquipEnhanceReq{EquipUid: e.EquipUid}
	h.Call(reforge, &pb.EquipReforgeReq{EquipUid: 1}, errcode.ERR_EQUIP_NO_AFFIX)
	for _, locks := range [][]int32{{-1}, {2}, {0, 0}, {0, 1}} {
		h.Call(reforge, &pb.EquipReforgeReq{EquipUid: e.EquipUid, LockIndices: locks}, errcode.ERR_INVALID_ARGUMENT)
	}
	for level := int64(1); level <= 15; level++ {
		v := h.Call(enhance, q, 0).(*pb.EquipEnhanceResp)
		if int64(v.Equip.Level) != level || v.Gold != 61500-level*(level+1)*250 || v.Hero.Power <= p.Heroes[1002].Power || v.Equip.Flat.Hp != e.Flat.Hp*(100+level*8)/100 || v.Equip.Flat.Def != e.Flat.Def*(100+level*8)/100 {
			t.Fatal(v)
		}
	}
	h.Call(enhance, q, errcode.ERR_EQUIP_MAX_LEVEL)
	roll := &pb.EquipReforgeReq{EquipUid: e.EquipUid, LockIndices: []int32{1}}
	out := h.Call(reforge, roll, 0).(*pb.EquipReforgeResp)
	if out.Gold != 0 || out.Diamond != 2950 || !proto.Equal(e.Affixes[1], out.Equip.Affixes[1]) || proto.Equal(e.Affixes[0], out.Equip.Affixes[0]) {
		t.Fatal(out)
	}
	h.Call(reforge, roll, errcode.ERR_CURRENCY_NOT_ENOUGH)
	h.Call(enhance, &pb.EquipEnhanceReq{EquipUid: 1}, errcode.ERR_CURRENCY_NOT_ENOUGH)
	saved, err := h.DB.Load(ctx, 1)
	if err != nil || !proto.Equal(saved.Heroes[1002], out.Hero) || !proto.Equal(saved.Equips[e.EquipUid], out.Equip) {
		t.Fatal("not persisted", err)
	}
	attr.Refresh(saved, h.C)
	if !proto.Equal(saved.Heroes[1002], out.Hero) || !proto.Equal(saved.Equips[e.EquipUid], out.Equip) {
		t.Fatal("refresh overwrote upgrades")
	}
}

func TestStackedBonds(t *testing.T) {
	h := modtest.New(t)
	p := attr.NewPlayer(1, h.C)
	kind := pb.FormationType_FORMATION_PVE
	for i, id := range []int32{1001, 1004, 1005, 1010} {
		spec, _ := h.C.Hero(id)
		v := attr.NewHero(spec)
		attr.RecalcAttr(v, p.Equips, h.C)
		p.Heroes[id] = v
		p.Formations[kind].Members = append(p.Formations[kind].Members, &pb.Position{Pos: int32(i + 2), HeroId: id})
	}
	if err := h.DB.Save(context.Background(), p); err != nil {
		t.Fatal(err)
	}
	hero.New(h.C).Register(h.R.ForModule("hero"))
	query := func() []*pb.BondInfo {
		return h.Call(pb.CmdID_CMD_BOND_LIST_REQ, new(pb.BondListReq), 0).(*pb.BondListResp).Bonds
	}
	bonds := query()
	if len(bonds) != 6 || !bonds[0].Active || !bonds[4].Active || bonds[2].Active {
		t.Fatal(bonds)
	}
	a := attr.Snapshot(p, h.C, kind)
	for _, u := range a.Units {
		base := p.Heroes[u.HeroId].Attr
		if u.Rage != 25 || u.Attr.Atk != base.Atk*118/100 || u.Attr.Hp != base.Hp*108/100 {
			t.Fatal(u)
		}
	}
	d := p.Formations[pb.FormationType_FORMATION_PVP_DEF]
	if !proto.Equal(attr.Defense(p, h.C).Defense.Units[0].Attr, p.Heroes[1002].Attr) {
		t.Fatal("PVE bonuses leaked")
	}
	h.Call(pb.CmdID_CMD_SET_FORMATION_REQ, &pb.SetFormationReq{Formation: &pb.Formation{Type: kind, Members: d.Members}}, 0)
	for _, b := range query() {
		if b.Active {
			t.Fatal(b)
		}
	}
}

func TestAccessoryLockRequiresDiamonds(t *testing.T) {
	h := modtest.New(t)
	p := attr.NewPlayer(1, h.C)
	p.Diamond = 49
	spec, _ := h.C.Equip(3037)
	e := attr.GrantEquip(p, spec, "test")
	if err := h.DB.Save(context.Background(), p); err != nil {
		t.Fatal(err)
	}
	hero.New(h.C).Register(h.R.ForModule("hero"))
	req := &pb.EquipReforgeReq{EquipUid: e.EquipUid, LockIndices: []int32{0}}
	h.Call(pb.CmdID_CMD_EQUIP_REFORGE_REQ, req, errcode.ERR_CURRENCY_NOT_ENOUGH)
	state := h.State()
	if state.Gold != p.Gold || state.Diamond != 49 || !proto.Equal(state.Equips[e.EquipUid], e) {
		t.Fatal("partial reforge")
	}
	req.LockIndices = nil
	out := h.Call(pb.CmdID_CMD_EQUIP_REFORGE_REQ, req, 0).(*pb.EquipReforgeResp)
	if out.Hero != nil || out.Diamond != 49 || out.Gold != 8500 {
		t.Fatal(out)
	}
	for i, a := range e.Affixes {
		if proto.Equal(a, out.Equip.Affixes[i]) {
			t.Fatal("unlocked affix unchanged")
		}
	}
}
