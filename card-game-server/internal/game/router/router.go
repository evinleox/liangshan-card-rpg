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
	request        func() proto.Message
	ModuleName     string
	query, durable bool
	handle         func(*repo.PlayerState, proto.Message) (proto.Message, errcode.Code)
}

// Hook stages player updates in the actor. Its optional callback receives
// the detached response only after the transaction (including rank) commits.
type Hook func(*repo.PlayerState, pb.CmdID, proto.Message, proto.Message) func(proto.Message)
type hooks struct {
	success []Hook
	ready   func(int64)
}
type Router struct {
	hooks  *hooks
	gate   *FeatureGate
	actors *actor.ActorManager
	routes map[pb.CmdID]route
	module string
}

func New(g *FeatureGate, m *actor.ActorManager) *Router {
	return &Router{hooks: &hooks{}, gate: g, actors: m, routes: map[pb.CmdID]route{}}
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
	r.routes[id] = route{func() proto.Message { var zero T; return zero.ProtoReflect().New().Interface() }, r.module, query, false, func(s *repo.PlayerState, msg proto.Message) (proto.Message, errcode.Code) {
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
	} else if rt.durable {
		send = a.SendDurable
	}
	var committed []func(proto.Message)
	resp, code := send(ctx, func(s *repo.PlayerState) (proto.Message, errcode.Code) {
		if !r.gate.IsEnabled(rt.ModuleName) {
			return nil, errcode.ERR_MODULE_DISABLED
		}
		v, code := rt.handle(s, req)
		if code == errcode.OK && !rt.query {
			committed = r.stage(s, id, req, v)
		}
		return v, code
	})
	if code != errcode.OK {
		return fail(code)
	}
	for _, after := range committed {
		after(resp)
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
func (r *Router) Enabled(name string) bool { return r.gate.IsEnabled(name) }
func (r *Router) OnSuccess(h Hook)         { r.hooks.success = append(r.hooks.success, h) }
func (r *Router) stage(s *repo.PlayerState, id pb.CmdID, q, v proto.Message) []func(proto.Message) {
	var callbacks []func(proto.Message)
	for _, h := range r.hooks.success {
		if after := h(s, id, q, v); after != nil {
			callbacks = append(callbacks, after)
		}
	}
	return callbacks
}
func (r *Router) Login(s *repo.PlayerState) (proto.Message, errcode.Code) {
	r.stage(s, pb.CmdID_CMD_AUTH_REQ, nil, nil)
	return nil, errcode.OK
}
func (r *Router) OnReady(h func(int64)) { r.hooks.ready = h }
func (r *Router) Ready(id int64) {
	if h := r.hooks.ready; h != nil {
		h(id)
	}
}
func (r *Router) Inspect(ctx context.Context, uid int64, h actor.Handler) (proto.Message, errcode.Code) {
	a, err := r.actors.GetOrLoad(uid)
	if err != nil {
		return nil, errcode.ERR_SERVER_BUSY
	}
	return a.Query(ctx, h)
}

func (r *Router) TowerBoard() repo.TowerBoard { return r.actors.TowerBoard() }

// BindDurable waits for an optimistic player save before acknowledging the action.
func BindDurable[T proto.Message](r *Router, id pb.CmdID, h func(*repo.PlayerState, T) (proto.Message, errcode.Code)) {
	Bind(r, id, h)
	rt := r.routes[id]
	rt.durable = true
	r.routes[id] = rt
}
