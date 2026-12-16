package battlepass

import (
	"card-game-server/internal/game/router"
	"card-game-server/pkg/config"
	"card-game-server/pkg/pb"
)

type Module struct {
	cfg config.Source
}

func New(c config.Source) *Module { return &Module{cfg: c} }
func (*Module) Name() string      { return "battlepass" }
func (m *Module) Register(r *router.Router) {
	router.BindQuery(r, pb.CmdID_CMD_BATTLE_PASS_INFO_REQ, m.info)
	router.Bind(r, pb.CmdID_CMD_BATTLE_PASS_UNLOCK_PREMIUM_REQ, m.unlock)
	router.Bind(r, pb.CmdID_CMD_BATTLE_PASS_CLAIM_REQ, m.claim)
}
