package arena

import (
	"card-game-server/internal/game/router"
	"card-game-server/internal/repo"
	"card-game-server/pkg/config"
	"card-game-server/pkg/pb"
)

type Module struct {
	cfg   config.Source
	store repo.CrossRepo
}

func New(c config.Source, store repo.CrossRepo) *Module { return &Module{cfg: c, store: store} }
func (*Module) Name() string                            { return "arena" }
func (m *Module) Register(r *router.Router) {
	router.BindQuery(r, pb.CmdID_CMD_ARENA_LIST_OPPONENTS_REQ, m.list)
	router.Bind(r, pb.CmdID_CMD_ARENA_CHALLENGE_REQ, m.challenge)
	router.BindQuery(r, pb.CmdID_CMD_ARENA_RANK_REQ, m.rank)
}
