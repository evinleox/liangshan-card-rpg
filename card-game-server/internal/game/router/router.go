package router

import (
	"context"
	"maps"
	"sync"

	"card-game-server/internal/game/actor"
	"card-game-server/internal/repo"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"

	"google.golang.org/protobuf/proto"
)

type FeatureGate struct {
	mu    sync.RWMutex
	flags map[string]bool
}

func NewFeatureGate(flags map[string]bool) *FeatureGate {
	return &FeatureGate{flags: maps.Clone(flags)}
}

func (g *FeatureGate) IsEnabled(name string) bool {
	if name == "hero" {
		return true
	}
	g.mu.RLock()
	defer g.mu.RUnlock()
	return g.flags[name]
}

func (g *FeatureGate) SetEnabled(name string, enabled bool) {
	g.mu.Lock()
	defer g.mu.Unlock()
	if _, ok := g.flags[name]; ok {
		g.flags[name] = enabled
	}
}

// Refresh applies changed defaults while retaining unrelated operations overrides.
func (g *FeatureGate) Refresh(prev, next map[string]bool) {
	g.mu.Lock()
	defer g.mu.Unlock()
	for k := range g.flags {
		if _, ok := next[k]; !ok {
			delete(g.flags, k)
		}
	}
	for k, v := range next {
		if old, ok := prev[k]; !ok || v != old {
			g.flags[k] = v
		}
	}
}

type route struct {
	request    func() proto.Message
	ModuleName string
	query      bool
	handle     func(*repo.PlayerState, proto.Message) (proto.Message, errcode.Code)
}

type Router struct {
	gate   *FeatureGate
	actors *actor.ActorManager
	routes map[pb.CmdID]route
	module string
}

func New(g *FeatureGate, m *actor.ActorManager) *Router {
	return &Router{gate: g, actors: m, routes: map[pb.CmdID]route{}}
}

// ForModule shares the startup route table and binds all registrations to name.
func (r Router) ForModule(name string) *Router { r.module = name; return &r }

// Bind is startup-only. The handler receives a private transaction inside the actor.
func Bind[T proto.Message](r *Router, id pb.CmdID, h func(*repo.PlayerState, T) (proto.Message, errcode.Code)) {
	bind(r, id, h, false)
}

// BindQuery uses the same gate and mailbox, discarding all state changes.
func BindQuery[T proto.Message](r *Router, id pb.CmdID, h func(*repo.PlayerState, T) (proto.Message, errcode.Code)) {
	bind(r, id, h, true)
}

func bind[T proto.Message](r *Router, id pb.CmdID, h func(*repo.PlayerState, T) (proto.Message, errcode.Code), query bool) {
	if _, exists := r.routes[id]; exists || r.module == "" {
		panic("duplicate or unscoped route: " + id.String())
	}
	r.routes[id] = route{func() proto.Message { var zero T; return zero.ProtoReflect().New().Interface() }, r.module, query, func(s *repo.PlayerState, msg proto.Message) (proto.Message, errcode.Code) {
		req, ok := msg.(T)
		if !ok || !req.ProtoReflect().IsValid() {
			return nil, errcode.ERR_INVALID_ARGUMENT
		}
		return h(s, req)
	}}
}

// Dispatch rejects disabled modules before loading player state. Error is wire-compatible
// with all response types (ErrorCode at field 1).
func (r *Router) Dispatch(ctx context.Context, uid int64, id pb.CmdID, req proto.Message) (proto.Message, errcode.Code) {
	fail := func(c errcode.Code) (proto.Message, errcode.Code) { return &pb.Error{Code: c}, c }
	rt, ok := r.routes[id]
	if !ok {
		return fail(errcode.ERR_UNKNOWN_CMD)
	}
	if !r.gate.IsEnabled(rt.ModuleName) {
		return fail(errcode.ERR_MODULE_DISABLED)
	}
	if uid <= 0 {
		return fail(errcode.ERR_AUTH_REQUIRED)
	}
	a, err := r.actors.GetOrLoad(uid)
	if err != nil {
		return fail(errcode.ERR_SERVER_BUSY)
	}
	send := a.Send
	if rt.query {
		send = a.Query
	}
	resp, code := send(ctx, func(s *repo.PlayerState) (proto.Message, errcode.Code) {
		if !r.gate.IsEnabled(rt.ModuleName) {
			return nil, errcode.ERR_MODULE_DISABLED
		}
		return rt.handle(s, req)
	})
	if code != errcode.OK {
		return fail(code)
	}
	return resp, code
}
func (r *Router) Snapshots() repo.CrossRepo { return r.actors.Snapshots() }
func (r *Router) NewRequest(id pb.CmdID) proto.Message {
	rt, ok := r.routes[id]
	if !ok {
		return nil
	}
	return rt.request()
}
