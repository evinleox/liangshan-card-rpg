package gacha

import (
	"crypto/rand"
	"math/big"

	"card-game-server/internal/game/router"
	"card-game-server/pkg/config"
	"card-game-server/pkg/pb"
)

type Module struct {
	cfg  config.Source
	roll func(int64) (int64, error)
}

func New(c config.Source) *Module {
	return &Module{cfg: c, roll: func(n int64) (int64, error) {
		v, err := rand.Int(rand.Reader, big.NewInt(n))
		if err != nil {
			return 0, err
		}
		return v.Int64(), nil
	}}
}

func (*Module) Name() string { return "gacha" }
func (m *Module) Register(r *router.Router) {
	router.Bind(r, pb.CmdID_CMD_GACHA_DRAW_REQ, m.draw)
}
