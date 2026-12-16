package module_test

import (
	"context"
	"testing"

	"card-game-server/internal/game/actor"
	"card-game-server/internal/game/module"
	"card-game-server/internal/game/router"
	"card-game-server/internal/repo"
	"card-game-server/internal/repo/memory"
	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"

	"google.golang.org/protobuf/proto"
)

type example struct{}

func (example) Name() string { return "shop" }
func (example) Register(r *router.Router) {
	router.BindQuery(r, pb.CmdID_CMD_PLAYER_INFO_REQ, func(s *repo.PlayerState, _ *pb.PlayerInfoReq) (proto.Message, errcode.Code) {
		s.Gold = 0
		return &pb.PlayerInfoResp{Uid: s.UID}, errcode.OK
	})
}

func TestRegistryScope(t *testing.T) {
	c, err := config.Load("../../../configs")
	if err != nil {
		t.Fatal(err)
	}
	db := memory.New()
	m := actor.NewManager(db, db, c)
	gate := router.NewFeatureGate(c.Modules())
	r := router.New(gate, m)
	reg := module.NewRegistry(r)
	reg.Register(example{})
	ctx := context.Background()
	call := func() errcode.Code {
		_, code := r.Dispatch(ctx, 1, pb.CmdID_CMD_PLAYER_INFO_REQ, &pb.PlayerInfoReq{})
		return code
	}
	gate.SetEnabled("shop", false)
	if call() != errcode.ERR_MODULE_DISABLED {
		t.Fatal("missing gate")
	}
	gate.SetEnabled("shop", true)
	if call() != errcode.OK {
		t.Fatal("still disabled")
	}
	if err := m.Shutdown(ctx); err != nil {
		t.Fatal(err)
	}
	s, err := db.Load(ctx, 1)
	if err != nil || s.Gold != c.Growth().Gold {
		t.Fatal("query changed state")
	}
	defer func() {
		if recover() == nil {
			t.Fatal("duplicate registration accepted")
		}
	}()
	reg.Register(example{})
}
