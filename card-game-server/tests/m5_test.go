package tests

import (
	"context"
	"sync"
	"testing"
	"time"

	"card-game-server/internal/cross"
	"card-game-server/internal/game/actor"
	"card-game-server/internal/game/module"
	"card-game-server/internal/game/router"
	"card-game-server/internal/repo/memory"
	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"

	"google.golang.org/protobuf/proto"
)

type zoneClock struct{ now time.Time }

func (z *zoneClock) Now() time.Time { return z.now }

func TestSharedZoneWeeklyTitle(t *testing.T) {
	c, err := config.Load("../configs")
	if err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()
	monday := time.Date(2026, 12, 20, 16, 0, 0, 0, time.UTC)
	clock := &zoneClock{monday.Add(-time.Second)}
	zone := cross.New(c, clock)
	node := func(db *memory.Store) (*router.Router, *actor.ActorManager, *router.FeatureGate) {
		actors := actor.NewManager(db, db, c)
		g := router.NewFeatureGate(c.Modules())
		r := router.New(g, actors)
		module.RegisterWithCross(r, c, zone, clock)
		t.Cleanup(func() {
			if err := actors.Shutdown(ctx); err != nil {
				t.Error(err)
			}
		})
		return r, actors, g
	}
	dbs := []*memory.Store{memory.New(), memory.New()}
	a, ma, _ := node(dbs[0])
	b, mb, _ := node(dbs[1])
	nodes := []*router.Router{a, b}
	managers := []*actor.ActorManager{ma, mb}
	call := func(r *router.Router, uid int64, cmd pb.CmdID, q proto.Message, want errcode.Code) proto.Message {
		t.Helper()
		v, code := r.Dispatch(ctx, uid, cmd, q)
		if code != want {
			t.Fatalf("%s uid=%d got %s want %s", cmd, uid, code, want)
		}
		return v
	}
	info := func(r *router.Router, uid int64) *pb.CrossBossInfoResp {
		return call(r, uid, pb.CmdID_CMD_CROSS_BOSS_INFO_REQ, &pb.CrossBossInfoReq{}, 0).(*pb.CrossBossInfoResp)
	}
	old := info(a, 1).WeekId
	var totals [2]int64
	for i, r := range nodes {
		uid := int64(i + 1)
		for stage := int32(1); stage <= 4; stage++ {
			v := call(r, uid, pb.CmdID_CMD_PVE_CHALLENGE_REQ, &pb.PveChallengeReq{StageId: stage}, 0).(*pb.PveChallengeResp)
			if !v.Report.AttackerWon {
				t.Fatalf("stage %d", stage)
			}
		}
		for n := 0; n < 2; n++ {
			v := call(r, uid, pb.CmdID_CMD_CROSS_BOSS_CHALLENGE_REQ, &pb.CrossBossChallengeReq{}, 0).(*pb.CrossBossChallengeResp)
			totals[i] += v.Report.TotalDamage
			if v.WeeklyDamage != totals[i] || v.WeekId != old {
				t.Fatal(v.WeeklyDamage)
			}
		}
	}
	for i, r := range nodes {
		rows := call(r, int64(i+1), pb.CmdID_CMD_CROSS_BOSS_RANK_REQ, &pb.CrossBossRankReq{Limit: 2}, 0).(*pb.CrossBossRankResp)
		if len(rows.Entries) != 2 || rows.Entries[0].Damage < rows.Entries[1].Damage {
			t.Fatal(rows)
		}
		for _, e := range rows.Entries {
			if e.Damage != totals[e.Uid-1] || info(nodes[e.Uid-1], e.Uid).Rank != e.Rank {
				t.Fatal(e)
			}
		}
	}
	uid := int64(1)
	if totals[1] > totals[0] {
		uid = 2
	}
	r := nodes[uid-1]
	clock.now = monday
	v := info(r, uid)
	if v.ClaimableWeekId != old || v.Hp != 10000000 || v.WeekId != monday.Unix() || v.Remaining != 3 || v.WeeklyDamage != 0 {
		t.Fatal(v)
	}
	claim := pb.CmdID_CMD_CROSS_BOSS_CLAIM_WEEKLY_REWARD_REQ
	q := &pb.CrossBossClaimWeeklyRewardReq{WeekId: old}
	equip := pb.CmdID_CMD_EQUIP_TITLE_REQ
	title := &pb.EquipTitleReq{TitleId: 1}
	call(r, uid, equip, title, errcode.ERR_TITLE_NOT_OWNED)
	clock.now = monday.Add(2 * 24 * time.Hour)
	var wg sync.WaitGroup
	results := make(chan errcode.Code, 20)
	for i := 0; i < 20; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			msg, code := r.Dispatch(ctx, uid, claim, q)
			if code == 0 {
				out := msg.(*pb.CrossBossClaimWeeklyRewardResp)
				if out.Title.ExpireAt != monday.Add(7*24*time.Hour).Unix() || out.SettleTime != monday.Unix() || out.Title.Name != "梁山第一猛将" || out.Rank != 1 {
					t.Error(out)
				}
			}
			results <- code
		}()
	}
	wg.Wait()
	close(results)
	wins := 0
	for code := range results {
		if code == 0 {
			wins++
		} else if code != errcode.ERR_ALREADY_CLAIMED {
			t.Fatal(code)
		}
	}
	if wins != 1 {
		t.Fatal(wins)
	}
	call(r, uid, equip, title, 0)
	if err := managers[uid-1].Shutdown(ctx); err != nil {
		t.Fatal(err)
	}
	state, err := dbs[uid-1].Load(ctx, uid)
	if err != nil || state.Diamond != 5100 || state.Items[301002] != 30 || state.LastBossClaimWeek != old {
		t.Fatal(err, state)
	}
	restarted, _, gate := node(dbs[uid-1])
	call(restarted, uid, claim, q, errcode.ERR_ALREADY_CLAIMED)
	gate.SetEnabled("cross_boss", false)
	player := func() *pb.PlayerInfoResp {
		return call(restarted, uid, pb.CmdID_CMD_PLAYER_INFO_REQ, &pb.PlayerInfoReq{}, 0).(*pb.PlayerInfoResp)
	}
	clock.now = monday.Add(7*24*time.Hour - time.Nanosecond)
	if p := player(); p.EquippedTitleId != 1 || len(p.Titles) != 1 {
		t.Fatal(p)
	}
	clock.now = clock.now.Add(time.Nanosecond)
	if p := player(); p.EquippedTitleId != 0 || len(p.Titles) != 1 {
		t.Fatal(p)
	}
	call(restarted, uid, equip, title, errcode.ERR_TITLE_EXPIRED)
}
