package battlepass

import (
	"card-game-server/internal/game/reward"
	"card-game-server/internal/repo"
	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
	"google.golang.org/protobuf/proto"
)

func state(s *repo.PlayerState, p config.Pass) *pb.PassState {
	v := reward.Season(s, p)
	out := &pb.PassState{SeasonId: p.ID, Exp: v.Exp, Level: int32(min(v.Exp/p.ExpPerLevel, int64(len(p.Levels)))), Premium: v.Premium}
	for i := int32(1); i <= out.Level; i++ {
		if v.Free[i] {
			out.FreeClaimed = append(out.FreeClaimed, i)
		}
		if v.Paid[i] {
			out.PremiumClaimed = append(out.PremiumClaimed, i)
		}
	}
	return out
}
func (m *Module) info(s *repo.PlayerState, _ *pb.BattlePassInfoReq) (proto.Message, errcode.Code) {
	cfg := m.cfg.Current()
	return &pb.BattlePassInfoResp{State: state(s, cfg.Pass())}, errcode.OK
}
func (m *Module) unlock(s *repo.PlayerState, _ *pb.BattlePassUnlockPremiumReq) (proto.Message, errcode.Code) {
	cfg := m.cfg.Current()
	p := cfg.Pass()
	v := reward.Season(s, p)
	if v.Premium {
		return nil, errcode.ERR_ALREADY_UNLOCKED
	}
	v.Premium = true
	s.Record("battlepass.unlock", "premium", 1, 1)
	return &pb.BattlePassUnlockPremiumResp{State: state(s, p)}, errcode.OK
}
func (m *Module) claim(s *repo.PlayerState, q *pb.BattlePassClaimReq) (proto.Message, errcode.Code) {
	cfg := m.cfg.Current()
	p := cfg.Pass()
	if q.Level < 1 || q.Level > state(s, p).Level {
		return nil, errcode.ERR_LEVEL_LOCKED
	}
	tier := p.Levels[q.Level-1]
	claims, r := s.Pass.Free, tier.Free
	if q.Premium {
		if !s.Pass.Premium {
			return nil, errcode.ERR_PREMIUM_LOCKED
		}
		claims, r = s.Pass.Paid, tier.Premium
	}
	if claims[q.Level] {
		return nil, errcode.ERR_ALREADY_CLAIMED
	}
	claims[q.Level] = true
	grant := reward.Grant(s, cfg, "battlepass", r, 1)
	if grant == nil {
		return nil, errcode.ERR_INTERNAL
	}
	return &pb.BattlePassClaimResp{State: state(s, p), Rewards: []*pb.Reward{grant}}, errcode.OK
}
