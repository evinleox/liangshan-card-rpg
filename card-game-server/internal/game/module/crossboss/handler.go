package crossboss

import (
	"fmt"
	"slices"

	"card-game-server/internal/cross"
	"card-game-server/internal/game/attr"
	"card-game-server/internal/game/combat"
	"card-game-server/internal/game/reward"
	"card-game-server/internal/repo"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"

	"google.golang.org/protobuf/proto"
)

func (m *Module) info(s *repo.PlayerState, _ *pb.CrossBossInfoReq) (proto.Message, errcode.Code) {
	cfg := m.cfg.Current()
	boss := cfg.CrossBoss()
	status := m.client.Info(s.UID)
	if status.WeekID == 0 {
		return nil, errcode.ERR_INTERNAL
	}
	return &pb.CrossBossInfoResp{
		BossId: boss.ID, Name: boss.Name, Hp: int64(boss.Base.HP),
		WeekId: status.WeekID, Remaining: status.Remaining, WeeklyDamage: status.Damage,
		Rank: status.Rank, ClaimableWeekId: status.ClaimableWeekID,
	}, errcode.OK
}

func (m *Module) rank(_ *repo.PlayerState, q *pb.CrossBossRankReq) (proto.Message, errcode.Code) {
	if q.Limit < 0 {
		return nil, errcode.ERR_INVALID_ARGUMENT
	}
	week, rows := m.client.Rank(q.Limit)
	if week == 0 {
		return nil, errcode.ERR_INTERNAL
	}
	out := &pb.CrossBossRankResp{WeekId: week}
	for _, e := range rows {
		out.Entries = append(out.Entries, &pb.BossRankEntry{Uid: e.UID, Damage: e.Damage, Rank: e.Rank})
	}
	return out, errcode.OK
}

func (m *Module) defender() *pb.FormationSnap {
	cfg := m.cfg.Current()
	b := cfg.CrossBoss()
	a := b.Base
	u := &pb.UnitSnap{
		HeroId: b.ID, Pos: 1, Rarity: "R", Star: 1,
		Attr:          &pb.Attr{Hp: int64(a.HP), Atk: int64(a.ATK), Def: int64(a.DEF), Spd: int64(a.SPD)},
		NormalSkillId: b.NormalSkillIDs[0], NormalSkillIds: slices.Clone(b.NormalSkillIDs), UltimateSkillId: b.UltimateSkillID,
	}
	return &pb.FormationSnap{Units: []*pb.UnitSnap{u}}
}

func (m *Module) challenge(s *repo.PlayerState, _ *pb.CrossBossChallengeReq) (proto.Message, errcode.Code) {
	cfg := m.cfg.Current()
	boss := cfg.CrossBoss()
	before := m.client.Info(s.UID)
	if before.WeekID == 0 {
		return nil, errcode.ERR_INTERNAL
	}
	if before.Remaining <= 0 {
		return nil, errcode.ERR_DAILY_LIMIT_REACHED
	}
	team := attr.Snapshot(s, cfg, pb.FormationType_FORMATION_PVE)
	if len(team.Units) != 5 {
		return nil, errcode.ERR_INVALID_FORMATION
	}
	report := combat.Run(cfg, team, m.defender())
	drops := boss.ChallengeRewards(report.TotalDamage)
	if !reward.Fits(s, drops) {
		return nil, errcode.ERR_INTERNAL
	}
	// Both timeout and defeat are valid results. Cross rejects late or repeated attempts.
	after, code := m.client.ReportDamage(cross.Report{
		UID: s.UID, WeekID: before.WeekID, DayID: before.DayID,
		Attempt: boss.DailyLimit - before.Remaining + 1, Damage: report.TotalDamage,
	})
	if code != errcode.OK {
		return nil, code
	}
	out := &pb.CrossBossChallengeResp{
		Report: report, Damage: report.TotalDamage, WeeklyDamage: after.Damage,
		Rank: after.Rank, Remaining: after.Remaining, WeekId: after.WeekID,
	}
	for _, r := range drops {
		item := reward.Grant(s, cfg, "cross_boss", r, 1)
		if item == nil {
			return nil, errcode.ERR_INTERNAL
		}
		out.Rewards = append(out.Rewards, item)
	}
	return out, errcode.OK
}

func (m *Module) claim(s *repo.PlayerState, q *pb.CrossBossClaimWeeklyRewardReq) (proto.Message, errcode.Code) {
	cfg := m.cfg.Current()
	week := q.WeekId
	// Current tables may differ from the awards frozen on Monday.
	if reader, ok := m.client.(cross.PrizeReader); ok {
		preview, code := reader.PreviewPrize(s.UID, week)
		if code != errcode.OK {
			return nil, code
		}
		if preview.WeekID <= s.LastBossClaimWeek {
			return nil, errcode.ERR_ALREADY_CLAIMED
		}
		if !reward.Fits(s, preview.Tier.Rewards) {
			return nil, errcode.ERR_INTERNAL
		}
		week = preview.WeekID
	}
	p, code := m.client.Claim(s.UID, week)
	if code != errcode.OK {
		return nil, code
	}
	if s.LastBossClaimWeek >= p.WeekID {
		return nil, errcode.ERR_ALREADY_CLAIMED
	}
	s.LastBossClaimWeek = p.WeekID
	t := p.Tier
	out := &pb.CrossBossClaimWeeklyRewardResp{
		WeekId: p.WeekID, Rank: p.Rank, SettleTime: p.SettledAt,
		Title: &pb.PlayerTitle{TitleId: t.TitleID, Name: t.Title, ExpireAt: p.ExpireAt},
	}
	reason := fmt.Sprintf("cross_boss.week:%d", p.WeekID)
	for _, r := range t.Rewards {
		item := reward.Grant(s, cfg, reason, r, 1)
		if item == nil {
			return nil, errcode.ERR_INTERNAL
		}
		out.Rewards = append(out.Rewards, item)
	}
	if s.Titles == nil {
		s.Titles = map[int32]repo.Title{}
	}
	// Do not reactivate an expired selection when the same title is earned again.
	s.EquippedTitleID = s.ActiveTitleID(p.SettledAt)
	s.Titles[t.TitleID] = repo.Title{Name: t.Title, ExpireAt: p.ExpireAt}
	s.Record(reason, fmt.Sprintf("title:%d", t.TitleID), 1, 1)
	return out, errcode.OK
}
