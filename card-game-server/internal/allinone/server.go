// Package allinone owns the listeners and lifecycle shared by the executable and E2E tests.
package allinone

import (
	"context"
	"errors"
	"net"
	"net/http"
	"time"

	"card-game-server/internal/admin"
	"card-game-server/internal/cross"
	"card-game-server/internal/game/actor"
	"card-game-server/internal/game/attr"
	"card-game-server/internal/game/module"
	"card-game-server/internal/game/router"
	"card-game-server/internal/gate"
	"card-game-server/internal/login"
	"card-game-server/internal/repo"
	"card-game-server/internal/repo/memory"
	"card-game-server/pkg/config"
	"card-game-server/pkg/pb"
)

type Options struct {
	ConfigDir, HTTPAddr, TCPAddr, WSAddr string
	AdminToken                           string
	HeartbeatTimeout                     time.Duration
}
type Server struct {
	zone                      *cross.Service
	HTTPAddr, TCPAddr, WSAddr string
	DB                        *memory.Store
	errors                    chan error
	login, ws                 *http.Server
	tcp                       net.Listener
	gate                      *gate.Server
	actors                    *actor.ActorManager
}

func listen(addr string) (net.Listener, error) {
	if addr == "" {
		addr = "127.0.0.1:0"
	}
	return net.Listen("tcp", addr)
}
func web(h http.Handler) *http.Server {
	return &http.Server{Handler: h, ReadHeaderTimeout: 5 * time.Second, ReadTimeout: 10 * time.Second, WriteTimeout: 15 * time.Second, IdleTimeout: time.Minute}
}
func Start(o Options) (*Server, error) {
	if o.ConfigDir == "" {
		o.ConfigDir = "configs"
	}
	c, err := config.Load(o.ConfigDir)
	if err != nil {
		return nil, err
	}
	api, err := listen(o.HTTPAddr)
	if err != nil {
		return nil, err
	}
	tcp, err := listen(o.TCPAddr)
	if err != nil {
		api.Close()
		return nil, err
	}
	ws, err := listen(o.WSAddr)
	if err != nil {
		api.Close()
		tcp.Close()
		return nil, err
	}

	db := memory.New()
	store := config.NewStore(c)
	actors := actor.NewManager(db, db, store)
	defaults := c.Modules()
	flags := router.NewFeatureGate(defaults)
	store.OnReload(func(next *config.Config) {
		nextDefaults := next.Modules()
		flags.Refresh(defaults, nextDefaults)
		defaults = nextDefaults
		db.RefreshDefenses(func(p *repo.PlayerState) *pb.PvpSnapshot {
			attr.Refresh(p, next)
			return attr.Defense(p, next)
		})
	})
	game := router.New(flags, actors)

	s := &Server{HTTPAddr: "http://" + api.Addr().String(), TCPAddr: tcp.Addr().String(), WSAddr: "ws://" + ws.Addr().String() + "/ws",
		DB: db, errors: make(chan error, 3), tcp: tcp, actors: actors}
	auth := login.New(db, s.TCPAddr, s.WSAddr)

	s.gate = gate.New(auth, game, actors, o.HeartbeatTimeout)
	clock := cross.SystemClock{}
	zone := cross.New(store, clock)
	s.zone = zone
	reg := module.RegisterServices(game, store, zone, clock, new(memory.Social), s.gate)
	s.login = web(admin.Wrap(auth.Handler(store, flags, o.ConfigDir, o.AdminToken), o.AdminToken, reg.Ops()))
	mux := http.NewServeMux()
	mux.Handle("GET /ws", s.gate.WebSocket())
	s.ws = web(mux)
	go s.serve(s.login.Serve, api)
	go s.serve(s.ws.Serve, ws)
	go s.serve(s.gate.ServeTCP, tcp)
	return s, nil
}
func (s *Server) serve(run func(net.Listener) error, l net.Listener) {
	if err := run(l); err != nil && !errors.Is(err, http.ErrServerClosed) && !errors.Is(err, net.ErrClosed) {
		s.errors <- err
	}
}
func (s *Server) Errors() <-chan error { return s.errors }

func (s *Server) Shutdown(ctx context.Context) error {
	defer s.zone.Close()
	_ = s.tcp.Close()
	pending := make(chan error, 2)
	for _, srv := range []*http.Server{s.login, s.ws} {
		go func(h *http.Server) { pending <- h.Shutdown(ctx) }(srv)
	}
	gateErr := s.gate.Shutdown(ctx)
	httpErr := errors.Join(<-pending, <-pending)
	return errors.Join(gateErr, httpErr, s.actors.Shutdown(ctx))
}
