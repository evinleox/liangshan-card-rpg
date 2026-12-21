package arena

import (
	"card-game-server/internal/game/attr"
	"card-game-server/internal/game/combat"
	"card-game-server/internal/game/reward"
	"card-game-server/internal/repo"
	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
	"context"
	"errors"
	"google.golang.org/protobuf/proto"
)

func bot(c *config.Config, b config.Bot) *pb.PvpSnapshot {
	p := &pb.PvpSnapshot{Player: &pb.RankEntry{Uid: b.UID, Nickname: b.Name}, Defense: &pb.FormationSnap{}}
	for i, id := range b.Heroes {
		u := combat.Enemy(c, id, int32(i+1), b.Scale)
		p.Defense.Units = append(p.Defense.Units, u)
	}
	attr.ApplyBonds(p.Defense, c)
	for _, u := range p.Defense.Units {
		p.Player.Power += attr.Power(u.Attr)
	}
	return p
}
func (m *Module) list(s *repo.PlayerState, _ *pb.ArenaListOpponentsReq) (proto.Message, errcode.Code) {
	cfg := m.cfg.Current()
	rules := cfg.Arena()
	team, err := m.store.MatchOpponents(context.Background(), s.UID, s.Score, rules.Opponents)
	if err != nil {
		return nil, errcode.ERR_INTERNAL
	}
	out := &pb.ArenaListOpponentsResp{}
	for _, p := range team {
		out.Opponents = append(out.Opponents, p.Player)
	}
	for _, b := range rules.Bots {
		if len(out.Opponents) >= rules.Opponents {
			break
		}
		out.Opponents = append(out.Opponents, bot(cfg, b).Player)
	}
	return out, errcode.OK
}

// The actor fills Rank during commit, then returns a detached protobuf response.
type settlement struct{ *pb.ArenaChallengeResp }

func (v *settlement) SetRank(rank int32) { v.Rank = rank }

func (m *Module) challenge(s *repo.PlayerState, q *pb.ArenaChallengeReq) (proto.Message, errcode.Code) {
	cfg := m.cfg.Current()
	if q.TargetUid == s.UID || q.TargetUid == 0 {
		return nil, errcode.ERR_INVALID_TARGET
	}
	rules := cfg.Arena()
	var opp *pb.PvpSnapshot
	if q.TargetUid < 0 {
		for _, b := range rules.Bots {
			if b.UID == q.TargetUid {
				opp = bot(cfg, b)
				break
			}
		}
	} else {
		var err error
		opp, err = m.store.GetSnapshot(context.Background(), q.TargetUid)
		if err != nil && !errors.Is(err, repo.ErrNotFound) {
			return nil, errcode.ERR_INTERNAL
		}
	}
	if opp == nil {
		return nil, errcode.ERR_OPPONENT_NOT_FOUND
	}
	a := attr.Snapshot(s, cfg, pb.FormationType_FORMATION_PVE)
	if len(a.Units) == 0 || len(opp.GetDefense().GetUnits()) == 0 {
		return nil, errcode.ERR_INVALID_FORMATION
	}
	r := combat.Run(cfg, a, opp.Defense)
	old := s.Score
	drop := rules.LossReward
	if r.AttackerWon {
		drop = rules.WinReward
		s.Score += rules.Win
	} else {
		s.Score = max(0, s.Score-rules.Loss)
	}
	s.Record("arena", "score", s.Score-old, s.Score)
	item := reward.Grant(s, cfg, "arena", drop, 1)
	if item == nil {
		return nil, errcode.ERR_INTERNAL
	}
	pass := cfg.Pass()
	reward.AddExp(s, pass, pass.Arena, "arena")
	return &settlement{&pb.ArenaChallengeResp{Report: r, Score: s.Score, Rewards: []*pb.Reward{item}}}, errcode.OK
}
func (m *Module) rank(_ *repo.PlayerState, q *pb.ArenaRankReq) (proto.Message, errcode.Code) {
	cfg := m.cfg.Current()
	limit := cfg.Arena().Top
	if q.Limit < 0 {
		return nil, errcode.ERR_INVALID_ARGUMENT
	}
	if q.Limit > 0 {
		limit = min(int(q.Limit), limit)
	}
	rows, err := m.store.GetTopRank(context.Background(), limit)
	if err != nil {
		return nil, errcode.ERR_INTERNAL
	}
	return &pb.ArenaRankResp{Entries: rows}, errcode.OK
}
