package crossboss

import (
	"card-game-server/internal/cross"
	"card-game-server/internal/game/router"
	"card-game-server/pkg/config"
	"card-game-server/pkg/pb"
)

type Module struct {
	cfg    config.Source
	client cross.Client
}

func New(c config.Source, client cross.Client) *Module {
	return &Module{cfg: c, client: client}
}
func (*Module) Name() string { return "cross_boss" }
func (m *Module) Register(r *router.Router) {
	router.BindQuery(r, pb.CmdID_CMD_CROSS_BOSS_INFO_REQ, m.info)
	router.BindQuery(r, pb.CmdID_CMD_CROSS_BOSS_RANK_REQ, m.rank)
	router.Bind(r, pb.CmdID_CMD_CROSS_BOSS_CHALLENGE_REQ, m.challenge)
	router.Bind(r, pb.CmdID_CMD_CROSS_BOSS_CLAIM_WEEKLY_REWARD_REQ, m.claim)
}
