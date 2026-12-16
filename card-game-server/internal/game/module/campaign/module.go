package campaign

import (
	"card-game-server/internal/game/router"
	"card-game-server/pkg/config"
	"card-game-server/pkg/pb"
)

type Module struct {
	cfg config.Source
}

func New(c config.Source) *Module { return &Module{cfg: c} }
func (*Module) Name() string      { return "campaign" }
func (m *Module) Register(r *router.Router) {
	router.Bind(r, pb.CmdID_CMD_PVE_CHALLENGE_REQ, m.challenge)
}
