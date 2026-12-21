package quest

import (
	"card-game-server/internal/game/modtest"
	"card-game-server/internal/repo"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
	"context"
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

func TestDailyCycle(t *testing.T) {
	h := modtest.New(t)
	now := time.Date(2026, 12, 20, 15, 59, 59, 0, time.UTC)
	m := New(h.C, func() time.Time { return now })
	h.CheckGate(m, pb.CmdID_CMD_QUEST_LIST_REQ, &pb.QuestListReq{})
	list := func() *pb.QuestListResp {
		return h.Call(pb.CmdID_CMD_QUEST_LIST_REQ, &pb.QuestListReq{}, 0).(*pb.QuestListResp)
	}
	if v := list(); v.DayKey != "2026-12-20" || len(v.Quests) != 6 || v.Quests[0].Progress != 1 {
		t.Fatal(v)
	}
	claim := pb.CmdID_CMD_QUEST_CLAIM_REQ
	chest := pb.CmdID_CMD_QUEST_CHEST_CLAIM_REQ
	h.Call(claim, &pb.QuestClaimReq{QuestId: 2}, errcode.ERR_QUEST_INCOMPLETE)
	h.Call(chest, &pb.QuestChestClaimReq{Threshold: 20}, errcode.ERR_QUEST_INCOMPLETE)
	h.Call(claim, &pb.QuestClaimReq{QuestId: 1}, 0)
	h.Call(claim, &pb.QuestClaimReq{QuestId: 1}, errcode.ERR_ALREADY_CLAIMED)
	var wins atomic.Int32
	var wg sync.WaitGroup
	for i := 0; i < 20; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			_, code := h.R.Dispatch(context.Background(), 1, chest, &pb.QuestChestClaimReq{Threshold: 20})
			if code == 0 {
				wins.Add(1)
			} else if code != errcode.ERR_ALREADY_CLAIMED {
				t.Error(code)
			}
		}()
	}
	wg.Wait()
	s := h.State()
	if wins.Load() != 1 || s.Pass.Exp != 50 || s.Gold != h.C.Growth().Gold+1500 || s.Diamond != h.C.Growth().Diamond+20 {
		t.Fatal(wins.Load(), s.Pass.Exp, s.Gold)
	}
	now = now.Add(time.Second)
	if v := list(); v.DayKey != "2026-12-21" || v.Activity != 0 || v.Quests[0].Claimed || len(v.ClaimedChests) != 0 {
		t.Fatal(v)
	}
	h.Call(claim, &pb.QuestClaimReq{QuestId: 1}, 0)
	h.Call(chest, &pb.QuestChestClaimReq{Threshold: 20}, 0)
	if h.State().Pass.Exp != 100 {
		t.Fatal("wrong pass exp")
	}
}
func TestTrainingProgress(t *testing.T) {
	h := modtest.New(t)
	m := New(h.C, time.Now)
	s := new(repo.PlayerState)
	for _, cmd := range []pb.CmdID{pb.CmdID_CMD_UPGRADE_HERO_STAR_REQ, pb.CmdID_CMD_UPGRADE_HERO_RARITY_REQ, pb.CmdID_CMD_SYNTHESIZE_HERO_REQ} {
		s.Daily = repo.DailyState{}
		m.track(s, cmd, nil)
		if s.Daily.Progress[5] != 1 {
			t.Fatal(cmd, s.Daily)
		}
	}
}
