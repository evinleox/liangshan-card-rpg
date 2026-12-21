package tests

import (
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
	"google.golang.org/protobuf/proto"
	"testing"
)

func towerJourney(t *testing.T, srv cluster, key string, ws *peer) *pb.TowerChallengeResp {
	t.Helper()
	bonds := new(pb.BondListResp)
	ws.call(pb.CmdID_CMD_BOND_LIST_REQ, new(pb.BondListReq), bonds, 0)
	if len(bonds.Bonds) != 6 || !bonds.Bonds[1].Active || !bonds.Bonds[5].Active {
		t.Fatal(bonds)
	}
	ws.call(pb.CmdID_CMD_SHOP_BUY_REQ, &pb.ShopBuyReq{GoodsId: 2, Count: 1}, new(pb.ShopBuyResp), 0)
	bag := new(pb.BagListResp)
	ws.call(pb.CmdID_CMD_BAG_LIST_REQ, new(pb.BagListReq), bag, 0)
	var uid int64
	for _, e := range bag.Equips {
		if e.CfgId == 3011 {
			uid = e.EquipUid
		}
	}
	if uid == 0 {
		t.Fatal("missing helmet")
	}
	ws.call(pb.CmdID_CMD_EQUIP_ITEM_REQ, &pb.EquipItemReq{HeroId: 1003, EquipUid: uid}, new(pb.EquipItemResp), 0)
	enhanced := new(pb.EquipEnhanceResp)
	ws.call(pb.CmdID_CMD_EQUIP_ENHANCE_REQ, &pb.EquipEnhanceReq{EquipUid: uid}, enhanced, 0)
	rolled := new(pb.EquipReforgeResp)
	ws.call(pb.CmdID_CMD_EQUIP_REFORGE_REQ, &pb.EquipReforgeReq{EquipUid: uid, LockIndices: []int32{0}}, rolled, 0)
	if enhanced.Equip.Level != 1 || rolled.Hero.GetHeroId() != 1003 || rolled.Gold != enhanced.Gold-1500 || !proto.Equal(rolled.Equip.Affixes[0], enhanced.Equip.Affixes[0]) {
		t.Fatal(rolled)
	}
	url := srv.HTTPAddr + "/admin/module/toggle"
	post(t, url, `{"module":"tower","enabled":false}`, key, 200)
	ws.call(pb.CmdID_CMD_TOWER_INFO_REQ, new(pb.TowerInfoReq), new(pb.TowerInfoResp), errcode.ERR_MODULE_DISABLED)
	post(t, url, `{"module":"tower","enabled":true}`, key, 200)
	fight := new(pb.TowerChallengeResp)
	ws.call(pb.CmdID_CMD_TOWER_CHALLENGE_REQ, &pb.TowerChallengeReq{Floor: 1}, fight, 0)
	if fight.MaxFloor != 1 || fight.ReplayId == "" || len(fight.Rewards) != 3 {
		t.Fatal(fight)
	}
	info := new(pb.TowerInfoResp)
	ws.call(pb.CmdID_CMD_TOWER_INFO_REQ, new(pb.TowerInfoReq), info, 0)
	rank := new(pb.TowerRankResp)
	ws.call(pb.CmdID_CMD_TOWER_RANK_REQ, new(pb.TowerRankReq), rank, 0)
	if info.NextFloor.GetFloor() != 2 || info.MyRank != 1 || rank.MyRank != 1 || len(rank.Entries) != 1 {
		t.Fatal(info, rank)
	}
	sweep := new(pb.TowerSweepResp)
	ws.call(pb.CmdID_CMD_TOWER_SWEEP_REQ, new(pb.TowerSweepReq), sweep, 0)
	if !sweep.SweptToday || sweep.SweptFloors != 1 || len(sweep.Rewards) != 1 || !proto.Equal(sweep.Rewards[0], info.SweepPreview[0]) {
		t.Fatal(sweep)
	}
	ws.call(pb.CmdID_CMD_TOWER_SWEEP_REQ, new(pb.TowerSweepReq), new(pb.TowerSweepResp), errcode.ERR_TOWER_ALREADY_SWEPT)
	return fight
}
