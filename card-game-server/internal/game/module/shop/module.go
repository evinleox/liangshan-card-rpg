package shop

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
func (*Module) Name() string      { return "shop" }
func (m *Module) Register(r *router.Router) {
	router.BindQuery(r, pb.CmdID_CMD_SHOP_LIST_REQ, m.list)
	router.Bind(r, pb.CmdID_CMD_SHOP_BUY_REQ, m.buy)
}
