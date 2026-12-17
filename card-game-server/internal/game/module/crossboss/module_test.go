package crossboss

import (
	"context"
	"math"
	"testing"
	"time"

	"card-game-server/internal/cross"
	"card-game-server/internal/game/attr"
	"card-game-server/internal/game/modtest"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
)

type clock struct{ t time.Time }

func (c *clock) Now() time.Time { return c.t }

func TestGateAndFormation(t *testing.T) {
	h := modtest.New(t)
	now := &clock{time.Date(2026, 12, 17, 15, 59, 59, 0, time.UTC)}
	service := cross.New(h.C, now)
	cmd := pb.CmdID_CMD_CROSS_BOSS_CHALLENGE_REQ
	q := &pb.CrossBossChallengeReq{}
	h.CheckGate(New(h.C, service), cmd, q)
	h.Gate.SetEnabled("cross_boss", false)
	h.Call(pb.CmdID_CMD_CROSS_BOSS_INFO_REQ, &pb.CrossBossInfoReq{}, errcode.ERR_MODULE_DISABLED)
	h.Call(pb.CmdID_CMD_CROSS_BOSS_RANK_REQ, &pb.CrossBossRankReq{}, errcode.ERR_MODULE_DISABLED)
	h.Call(pb.CmdID_CMD_CROSS_BOSS_CLAIM_WEEKLY_REWARD_REQ, &pb.CrossBossClaimWeeklyRewardReq{}, errcode.ERR_MODULE_DISABLED)
	h.Gate.SetEnabled("cross_boss", true)
	h.Call(cmd, q, errcode.ERR_INVALID_FORMATION)
	h.Call(pb.CmdID_CMD_CROSS_BOSS_RANK_REQ, &pb.CrossBossRankReq{Limit: -1}, errcode.ERR_INVALID_ARGUMENT)
	if v := service.Info(1); v.Remaining != 3 || v.Damage != 0 || v.Rank != 0 {
		t.Fatal(v)
	}
}

func TestDefeatAndTimeoutBothScore(t *testing.T) {
	for _, timeout := range []bool{false, true} {
		h := modtest.New(t)
		now := &clock{time.Date(2026, 12, 17, 15, 59, 59, 0, time.UTC)}
		service := cross.New(h.C, now)
		s := attr.NewPlayer(1, h.C)
		team := &pb.Formation{Type: pb.FormationType_FORMATION_PVE}
		for i := int32(1); i <= 5; i++ {
			spec, _ := h.C.Hero(1000 + i)
			hero := attr.NewHero(spec)
			hp := int64(1)
			if timeout {
				hp = 1000000
			}
			hero.Attr = &pb.Attr{Hp: hp, Spd: 200, Atk: 200, Def: 10}
			s.Heroes[spec.ID] = hero
			team.Members = append(team.Members, &pb.Position{Pos: i, HeroId: spec.ID})
		}
		s.Formations[team.Type] = team
		if err := h.DB.Save(context.Background(), s); err != nil {
			t.Fatal(err)
		}
		cmd := pb.CmdID_CMD_CROSS_BOSS_CHALLENGE_REQ
		q := &pb.CrossBossChallengeReq{}
		h.CheckGate(New(h.C, service), cmd, q)
		var total, coins int64
		for i := int32(1); i <= 3; i++ {
			v := h.Call(cmd, q, 0).(*pb.CrossBossChallengeResp)
			total += v.Damage
			if v.Damage <= 0 || v.Damage != v.Report.TotalDamage || v.WeeklyDamage != total || v.Rank != 1 || v.Remaining != 3-i || len(v.Rewards) != 3 || v.Rewards[2].Kind != "boss_coin" || v.Rewards[2].Count != int64(h.C.CrossBoss().ChallengeRewards(v.Damage)[2].Count) {
				t.Fatal(v.Damage, total, v.Remaining)
			}
			coins += v.Rewards[2].Count
			if v.Report.Timeout != timeout || v.Report.AttackerWon || timeout && len(v.Report.Rounds) != 20 {
				t.Fatal(timeout, len(v.Report.Rounds))
			}
		}
		h.Call(cmd, q, errcode.ERR_DAILY_LIMIT_REACHED)
		persisted := h.State()
		if persisted.BossCoin != coins || coins < 240 || persisted.Diamond != 3150 || persisted.Gold != 16000 || service.Info(1).Damage != total {
			t.Fatal(persisted)
		}
		now.t = now.t.Add(time.Second)
		v := h.Call(cmd, q, 0).(*pb.CrossBossChallengeResp)
		if v.Remaining != 2 || v.WeeklyDamage != total+v.Damage {
			t.Fatal(v.Remaining, v.WeeklyDamage)
		}
	}
}
func TestWeeklyCoinClaim(t *testing.T) {
	h := modtest.New(t)
	now := &clock{time.Date(2026, 12, 20, 15, 59, 59, 0, time.UTC)}
	svc := cross.New(h.C, now)
	defer svc.Close()
	info := svc.Info(1)
	if _, code := svc.ReportDamage(cross.Report{UID: 1, WeekID: info.WeekID, DayID: info.DayID, Attempt: 1, Damage: 5000}); code != errcode.OK {
		t.Fatal(code)
	}
	cmd := pb.CmdID_CMD_CROSS_BOSS_CLAIM_WEEKLY_REWARD_REQ
	q := &pb.CrossBossClaimWeeklyRewardReq{WeekId: info.WeekID}
	h.CheckGate(New(h.C, svc), cmd, q)
	h.Call(cmd, q, errcode.ERR_NO_WEEKLY_REWARD)
	now.t = now.t.Add(time.Second)
	v := h.Call(cmd, q, 0).(*pb.CrossBossClaimWeeklyRewardResp)
	var coins int64
	for _, r := range v.Rewards {
		if r.Kind == "boss_coin" {
			coins += r.Count
		}
	}
	if coins != 2000 || v.Rank != 1 {
		t.Fatal(v)
	}
	h.Call(cmd, q, errcode.ERR_ALREADY_CLAIMED)
	if s := h.State(); s.BossCoin != coins || s.ArenaCoin != 0 || s.LastBossClaimWeek != info.WeekID || s.Diamond != 5000 || s.Items[301002] != 30 {
		t.Fatal(s)
	}
	var logs int
	for _, a := range h.DB.Audits() {
		if a.Asset == "boss_coin" {
			logs++
			if a.After != coins || a.Delta != coins {
				t.Fatal(a)
			}
		}
	}
	if logs != 1 {
		t.Fatal(logs)
	}
}
func TestWeeklyOverflowDoesNotConsumePrize(t *testing.T) {
	h := modtest.New(t)
	now := &clock{time.Date(2026, 12, 20, 15, 59, 59, 0, time.UTC)}
	svc := cross.New(h.C, now)
	defer svc.Close()
	info := svc.Info(1)
	if _, code := svc.ReportDamage(cross.Report{UID: 1, WeekID: info.WeekID, DayID: info.DayID, Attempt: 1, Damage: 5000}); code != errcode.OK {
		t.Fatal(code)
	}
	now.t = now.t.Add(time.Second)
	s := attr.NewPlayer(1, h.C)
	s.BossCoin = math.MaxInt64
	module := New(h.C, svc)
	q := &pb.CrossBossClaimWeeklyRewardReq{WeekId: info.WeekID}
	if _, code := module.claim(s, q); code != errcode.ERR_INTERNAL || svc.Info(1).ClaimableWeekID != info.WeekID || s.LastBossClaimWeek != 0 {
		t.Fatal("prize consumed", code)
	}
	s.BossCoin -= 2000
	if _, code := module.claim(s, q); code != 0 || s.BossCoin != math.MaxInt64 {
		t.Fatal("retry failed", code)
	}
}
