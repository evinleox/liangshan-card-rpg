package tests

import (
	"context"
	"sync"
	"testing"

	"card-game-server/internal/game/actor"
	"card-game-server/internal/game/module"
	"card-game-server/internal/game/router"
	"card-game-server/internal/repo/memory"
	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"

	"google.golang.org/protobuf/proto"
)

// Exercise production wiring, concurrent first clears, and a clean actor restart.
func TestChapterCommit(t *testing.T) {
	c, err := config.Load("../configs")
	if err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()
	db := memory.New()
	start := func() (*router.Router, *actor.ActorManager) {
		m := actor.NewManager(db, db, c)
		r := router.New(router.NewFeatureGate(c.Modules()), m)
		module.RegisterAll(r, c)
		t.Cleanup(func() {
			if err := m.Shutdown(ctx); err != nil {
				t.Error(err)
			}
		})
		return r, m
	}
	r, m := start()
	var wg sync.WaitGroup
	for i := 0; i < 20; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			msg, code := r.Dispatch(ctx, 1, pb.CmdID_CMD_PVE_CHALLENGE_REQ, &pb.PveChallengeReq{StageId: 1})
			if code != 0 {
				t.Error(code)
				return
			}
			data, err := proto.Marshal(msg)
			if err != nil {
				t.Error(err)
				return
			}
			var decoded pb.PveChallengeResp
			if err := proto.Unmarshal(data, &decoded); err != nil || !proto.Equal(msg, &decoded) || !decoded.Report.AttackerWon {
				t.Error("wire report mismatch")
			}
		}()
	}
	wg.Wait()
	if err := m.Shutdown(ctx); err != nil {
		t.Fatal(err)
	}
	s, err := db.Load(ctx, 1)
	if err != nil || s.MaxStageID != 2 || len(s.Equips) != 2 || s.Items[201001] != 0 || s.Gold != 19500 {
		t.Fatal(err, s)
	}
	r, _ = start()
	info, code := r.Dispatch(ctx, 1, pb.CmdID_CMD_BATTLE_PASS_INFO_REQ, &pb.BattlePassInfoReq{})
	if code != 0 || info.(*pb.BattlePassInfoResp).State.Exp != 2000 {
		t.Fatal(info)
	}
	q := &pb.BattlePassClaimReq{Level: 1}
	if _, code := r.Dispatch(ctx, 1, pb.CmdID_CMD_BATTLE_PASS_CLAIM_REQ, q); code != 0 {
		t.Fatal(code)
	}
	if _, code := r.Dispatch(ctx, 1, pb.CmdID_CMD_BATTLE_PASS_CLAIM_REQ, q); code != errcode.ERR_ALREADY_CLAIMED {
		t.Fatal(code)
	}
}
