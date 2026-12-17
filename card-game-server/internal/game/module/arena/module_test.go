package arena

import (
	"context"
	"testing"

	"card-game-server/internal/game/attr"
	"card-game-server/internal/game/modtest"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
)

func TestArena(t *testing.T) {
	h := modtest.New(t)
	cmd := pb.CmdID_CMD_ARENA_LIST_OPPONENTS_REQ
	q := &pb.ArenaListOpponentsReq{}
	h.CheckGate(New(h.C, h.DB), cmd, q)
	ctx := context.Background()
	target := attr.Defense(attr.NewPlayer(2, h.C), h.C)
	target.Defense.Units[0].Attr.Hp = 1
	if err := h.DB.SaveSnapshot(ctx, target); err != nil {
		t.Fatal(err)
	}
	list := h.Call(cmd, q, 0).(*pb.ArenaListOpponentsResp)
	if len(list.Opponents) != 4 || list.Opponents[0].Uid != 2 || list.Opponents[1].Uid >= 0 {
		t.Fatal(list)
	}
	fight := pb.CmdID_CMD_ARENA_CHALLENGE_REQ
	h.Call(fight, &pb.ArenaChallengeReq{TargetUid: 1}, errcode.ERR_INVALID_TARGET)
	h.Call(fight, &pb.ArenaChallengeReq{TargetUid: 99}, errcode.ERR_OPPONENT_NOT_FOUND)
	v := h.Call(fight, &pb.ArenaChallengeReq{TargetUid: 2}, 0).(*pb.ArenaChallengeResp)
	if len(v.Rewards) != 1 || v.Rewards[0].Kind != "arena_coin" || v.Rewards[0].Count != 120 || v.Score != 20 || v.Rank != 1 || !v.Report.AttackerWon {
		t.Fatal(v.Score)
	}
	rows := h.Call(pb.CmdID_CMD_ARENA_RANK_REQ, &pb.ArenaRankReq{Limit: 1}, 0).(*pb.ArenaRankResp)
	if len(rows.Entries) != 1 || rows.Entries[0].Uid != 1 || rows.Entries[0].Score != 20 {
		t.Fatal(rows)
	}
	for _, want := range []int64{10, 0, 0} {
		v = h.Call(fight, &pb.ArenaChallengeReq{TargetUid: -4}, 0).(*pb.ArenaChallengeResp)
		if len(v.Rewards) != 1 || v.Rewards[0].Kind != "arena_coin" || v.Rewards[0].Count != 50 || v.Score != want || v.Report.AttackerWon || len(v.Report.Defender.Units) != 5 {
			t.Fatal(v.Score)
		}
	}
	if s := h.State(); s.Pass.Exp != 200 || s.ArenaCoin != 270 || s.BossCoin != 0 {
		t.Fatal("arena exp")
	}
}
