package battlepass

import (
	"card-game-server/internal/game/modtest"
	"card-game-server/internal/game/module/gacha"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
	"testing"
)

func TestTracks(t *testing.T) {
	h := modtest.New(t)
	q := &pb.BattlePassClaimReq{Level: 1}
	cmd := pb.CmdID_CMD_BATTLE_PASS_CLAIM_REQ
	h.CheckGate(New(h.C), cmd, q)
	h.Call(cmd, q, errcode.ERR_LEVEL_LOCKED)
	gacha.New(h.C).Register(h.R.ForModule("gacha"))
	h.Call(pb.CmdID_CMD_GACHA_DRAW_REQ, &pb.GachaDrawReq{PoolId: 2, Count: 10}, 0)
	info := h.Call(pb.CmdID_CMD_BATTLE_PASS_INFO_REQ, &pb.BattlePassInfoReq{}, 0).(*pb.BattlePassInfoResp)
	if info.State.Level != 1 || info.State.Exp != 100 {
		t.Fatal(info)
	}
	h.Call(cmd, q, 0)
	h.Call(cmd, q, errcode.ERR_ALREADY_CLAIMED)
	q.Premium = true
	h.Call(cmd, q, errcode.ERR_PREMIUM_LOCKED)
	unlock := pb.CmdID_CMD_BATTLE_PASS_UNLOCK_PREMIUM_REQ
	h.Call(unlock, &pb.BattlePassUnlockPremiumReq{}, 0)
	h.Call(unlock, &pb.BattlePassUnlockPremiumReq{}, errcode.ERR_ALREADY_UNLOCKED)
	h.Call(cmd, q, 0)
	h.Call(cmd, q, errcode.ERR_ALREADY_CLAIMED)
	s := h.State()
	if s.Diamond != 400 || s.Gold != 11000 || !s.Pass.Paid[1] || !s.Pass.Free[1] {
		t.Fatal(s)
	}
}
