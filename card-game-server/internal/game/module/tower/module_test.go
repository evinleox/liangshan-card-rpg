package tower

import (
	"context"
	"testing"
	"time"

	"card-game-server/internal/game/attr"
	"card-game-server/internal/game/modtest"
	"card-game-server/internal/game/module/quest"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
	"google.golang.org/protobuf/proto"
)

const (
	fight = pb.CmdID_CMD_TOWER_CHALLENGE_REQ
	sweep = pb.CmdID_CMD_TOWER_SWEEP_REQ
	info  = pb.CmdID_CMD_TOWER_INFO_REQ
	rank  = pb.CmdID_CMD_TOWER_RANK_REQ
)

func TestProgressAndSweep(t *testing.T) {
	h := modtest.New(t)
	now := time.Date(2026, 12, 1, 15, 59, 59, 0, time.UTC)
	clock := func() time.Time { return now }
	quest.New(h.C, clock).Register(h.R.ForModule("quest"))
	h.CheckGate(New(h.C, clock), fight, &pb.TowerChallengeReq{Floor: 1})
	h.Call(sweep, new(pb.TowerSweepReq), errcode.ERR_TOWER_NO_CLEAR_FLOOR)
	h.Call(fight, &pb.TowerChallengeReq{Floor: 2}, errcode.ERR_TOWER_FLOOR_LOCKED)
	for i := int32(1); i <= 2; i++ {
		q := &pb.TowerChallengeReq{Floor: i}
		v := h.Call(fight, q, 0).(*pb.TowerChallengeResp)
		if v.MaxFloor != i || !v.Report.AttackerWon || len(v.Rewards) != 3 {
			t.Fatal(v)
		}
		h.Call(fight, q, errcode.ERR_TOWER_FLOOR_LOCKED)
	}
	s, err := h.DB.Load(context.Background(), 1)
	if err != nil || s.Gold != 12300 || s.Diamond != 3060 || s.Items[201001] != 2 || s.Daily.Progress[2] != 1 {
		t.Fatal(s, err)
	}
	v := h.Call(info, new(pb.TowerInfoReq), 0).(*pb.TowerInfoResp)
	if v.TotalFloors != 30 || v.MyRank != 1 || v.NextFloor.Floor != 3 || v.SweptToday || len(v.SweepPreview) != 1 {
		t.Fatal(v)
	}
	const n = 12
	results := make(chan errcode.Code, n)
	for i := 0; i < n; i++ {
		go func() {
			_, code := h.R.Dispatch(context.Background(), 1, sweep, new(pb.TowerSweepReq))
			results <- code
		}()
	}
	wins := 0
	for i := 0; i < n; i++ {
		switch code := <-results; code {
		case errcode.OK:
			wins++
		case errcode.ERR_TOWER_ALREADY_SWEPT:
		default:
			t.Fatal(code)
		}
	}
	if wins != 1 || h.State().Gold != 12530 {
		t.Fatal("duplicate sweep", wins)
	}
	now = now.Add(time.Second)
	w := h.Call(sweep, new(pb.TowerSweepReq), 0).(*pb.TowerSweepResp)
	if !proto.Equal(w.Rewards[0], v.SweepPreview[0]) || w.SweptFloors != 2 || h.State().Gold != 12760 {
		t.Fatal(w)
	}
}

func TestRankAndDefeat(t *testing.T) {
	h := modtest.New(t)
	ctx := context.Background()
	for i, id := range []int64{9, 1, 3, 2} {
		p := attr.NewPlayer(id, h.C)
		p.Tower.MaxFloor = 29
		p.Tower.ReachedAt = 100
		if i == 2 {
			p.Tower.MaxFloor = 30
		}
		if i == 3 {
			p.Tower.ReachedAt = 99
		}
		if err := h.DB.Save(ctx, p); err != nil {
			t.Fatal(err)
		}
	}
	New(h.C, time.Now).Register(h.R.ForModule("tower"))
	r := h.Call(rank, &pb.TowerRankReq{Limit: 3}, 0).(*pb.TowerRankResp)
	if r.MyRank != 4 || len(r.Entries) != 3 || r.Entries[0].Uid != 3 || r.Entries[1].Uid != 2 || r.Entries[2].Uid != 9 {
		t.Fatal(r)
	}
	v := h.Call(info, new(pb.TowerInfoReq), 0).(*pb.TowerInfoResp)
	if !v.NextFloor.IsBoss || v.NextFloor.BossHeroId != 1001 {
		t.Fatal(v)
	}
	out := h.Call(fight, &pb.TowerChallengeReq{Floor: 30}, 0).(*pb.TowerChallengeResp)
	if out.Report.AttackerWon || out.MaxFloor != 29 || len(out.Rewards) != 0 || h.State().Gold != 10000 {
		t.Fatal(out)
	}
	top, code := h.R.Dispatch(ctx, 3, info, new(pb.TowerInfoReq))
	if code != 0 || top.(*pb.TowerInfoResp).NextFloor != nil {
		t.Fatal(top)
	}
}
