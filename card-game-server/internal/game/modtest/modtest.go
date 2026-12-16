// Package modtest exercises a module through the same route binding, gate and actor as production.
package modtest

import (
	"context"
	"testing"

	"card-game-server/internal/game/actor"
	"card-game-server/internal/game/router"
	"card-game-server/internal/repo"
	"card-game-server/internal/repo/memory"
	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
	"google.golang.org/protobuf/proto"
)

type Harness struct {
	T      *testing.T
	DB     *memory.Store
	C      *config.Config
	R      *router.Router
	Gate   *router.FeatureGate
	Actors *actor.ActorManager
}

func New(t *testing.T) *Harness {
	t.Helper()
	c, err := config.Load("../../../../configs")
	if err != nil {
		t.Fatal(err)
	}
	db := memory.New()
	m := actor.NewManager(db, db, c)
	t.Cleanup(func() {
		if err := m.Shutdown(context.Background()); err != nil {
			t.Error(err)
		}
	})
	g := router.NewFeatureGate(c.Modules())
	return &Harness{t, db, c, router.New(g, m), g, m}
}
func (h *Harness) CheckGate(m interface {
	Name() string
	Register(*router.Router)
}, id pb.CmdID, q proto.Message) {
	h.T.Helper()
	m.Register(h.R.ForModule(m.Name()))
	h.Gate.SetEnabled(m.Name(), false)
	h.Call(id, q, errcode.ERR_MODULE_DISABLED)
	if _, err := h.DB.GetSnapshot(context.Background(), 1); err != repo.ErrNotFound {
		h.T.Fatal("disabled request reached actor")
	}
	h.Gate.SetEnabled(m.Name(), true)
}
func (h *Harness) Call(id pb.CmdID, q proto.Message, want errcode.Code) proto.Message {
	h.T.Helper()
	v, code := h.R.Dispatch(context.Background(), 1, id, q)
	if code != want {
		h.T.Fatalf("%s: got %s want %s", id, code, want)
	}
	return v
}
func (h *Harness) State() *repo.PlayerState {
	h.T.Helper()
	a, err := h.Actors.GetOrLoad(1)
	if err != nil {
		h.T.Fatal(err)
	}
	if err := a.Offline(context.Background()); err != nil {
		h.T.Fatal(err)
	}
	s, err := h.DB.Load(context.Background(), 1)
	if err != nil {
		h.T.Fatal(err)
	}
	return s
}
