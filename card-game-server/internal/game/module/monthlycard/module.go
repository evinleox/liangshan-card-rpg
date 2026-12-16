package monthlycard

import (
	"time"

	"card-game-server/internal/game/router"
	"card-game-server/pkg/config"
	"card-game-server/pkg/pb"
)

type Module struct {
	cfg config.Source
	now func() time.Time
}

func New(c config.Source) *Module { return &Module{cfg: c, now: time.Now} }
func (*Module) Name() string      { return "monthlycard" }
func (m *Module) Register(r *router.Router) {
	router.BindQuery(r, pb.CmdID_CMD_MONTHLY_CARD_INFO_REQ, m.info)
	router.Bind(r, pb.CmdID_CMD_MONTHLY_CARD_ACTIVATE_REQ, m.activate)
	router.Bind(r, pb.CmdID_CMD_MONTHLY_CARD_CLAIM_REQ, m.claim)
}
