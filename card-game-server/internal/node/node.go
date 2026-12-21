package node

import (
	"context"
	"errors"
	"fmt"
	"io"
	"log"
	"net"
	"net/http"
	"os"
	"os/signal"
	"sync"
	"syscall"
	"time"

	"card-game-server/internal/admin"
	"card-game-server/internal/cross"
	"card-game-server/internal/game/actor"
	"card-game-server/internal/game/module"
	"card-game-server/internal/game/router"
	"card-game-server/internal/gate"
	"card-game-server/internal/login"
	"card-game-server/internal/repo"
	"card-game-server/internal/repo/memory"
	"card-game-server/internal/repo/sqlredis"
	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"
)

func env(name, def string) string {
	if v := os.Getenv(name); v != "" {
		return v
	}
	return def
}

func Main(role string) {
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	if err := Run(ctx, role); err != nil {
		log.Fatal(err)
	}
}

type resources struct {
	accounts login.Accounts
	players  repo.PlayerRepo
	arena    arena
	redis    *sqlredis.Redis
	closers  []io.Closer
}

func (d *resources) open(ctx context.Context, role string) error {
	switch env("STORAGE_DRIVER", "memory") {
	case "memory":
		db := memory.New()
		d.accounts, d.players, d.arena = db, db, db
		return nil
	case "sqlredis":
		if role == "login" || role == "game" {
			db, err := sqlredis.OpenMySQL(ctx, os.Getenv("MYSQL_DSN"))
			if err != nil {
				return err
			}
			d.accounts, d.players = db, db
			d.closers = append(d.closers, db)
		}
		r, err := sqlredis.OpenRedis(ctx, os.Getenv("REDIS_ADDR"), os.Getenv("REDIS_PASSWORD"), os.Getenv("REDIS_PREFIX"))
		if err != nil {
			return err
		}
		d.redis, d.arena = r, r
		d.closers = append(d.closers, r)
		return nil
	default:
		return errors.New("unsupported STORAGE_DRIVER")
	}
}

func Run(ctx context.Context, role string) error {
	key := os.Getenv("RPC_SECRET")
	if key == "" {
		return errors.New("RPC_SECRET must be shared by all four nodes")
	}
	loginAddr := env("LOGIN_ADDR", "127.0.0.1:9000")
	tcpAddr := env("GATE_TCP_ADDR", "127.0.0.1:9001")
	wsAddr := env("GATE_WS_ADDR", "127.0.0.1:9002")
	gameAddr := env("GAME_ADDR", "127.0.0.1:9100")
	crossAddr := env("CROSS_ADDR", "127.0.0.1:9200")
	dir := env("CONFIG_DIR", "configs")
	var d resources
	defer func() {
		for _, c := range d.closers {
			c.Close()
		}
	}()
	if err := d.open(ctx, role); err != nil {
		return err
	}
	mux := http.NewServeMux()
	var addr string
	var handler http.Handler = protect(mux, key)
	var stop func(context.Context) error
	var tcp net.Listener
	var g *gate.Server
	if role == "gate" {
		addr = wsAddr
		timeout, err := time.ParseDuration(env("HEARTBEAT_TIMEOUT", "60s"))
		if err != nil || timeout <= 0 {
			return errors.New("invalid HEARTBEAT_TIMEOUT")
		}
		game := newPeer(gameAddr, key)
		defer game.client.CloseIdleConnections()
		var tokens gate.Tokens
		if d.redis != nil {
			tokens = &login.Service{Tickets: d.redis}
		} else {
			auth := newPeer(loginAddr+"/internal", key)
			defer auth.client.CloseIdleConnections()
			tokens = auth
		}
		g = gate.NewRemote(tokens, game, timeout)
		mux.Handle("/ws", g.WebSocket())
		bindPush(mux, g, key)
		handler = mux
		tcp, err = net.Listen("tcp", tcpAddr)
		if err != nil {
			return err
		}
		defer tcp.Close()
		stop = g.Shutdown
	} else {
		cfg, err := config.Load(dir)
		if err != nil {
			return err
		}
		store := config.NewStore(cfg)
		flags := router.NewFeatureGate(cfg.Modules())
		switch role {
		case "login":
			addr = loginAddr
			game := newPeer(gameAddr, key)
			defer game.client.CloseIdleConnections()
			svc := login.New(d.accounts, env("PUBLIC_TCP_ADDR", tcpAddr), env("PUBLIC_WS_URL", "ws://"+wsAddr+"/ws"))
			svc.Admin = game
			if d.redis != nil {
				svc.Tickets = d.redis
			} else {
				internal := http.NewServeMux()
				bind(internal, "consume", func(_ context.Context, q ticket) (errcode.Code, error) { return svc.Consume(q.UID, q.Token), nil })
				mux.Handle("/internal/", http.StripPrefix("/internal", protect(internal, key)))
			}
			secret := os.Getenv("ADMIN_TOKEN")
			mux.Handle("/", admin.Wrap(svc.Handler(store, flags, dir, secret), secret, game.ops()))
			handler = mux
		case "game":
			addr = gameAddr
			zone := newPeer(crossAddr, key)
			defer zone.client.CloseIdleConnections()
			var features repo.FeatureRepo
			if d.redis != nil {
				features = d.redis
			}
			if err = bindAdmin(ctx, mux, flags, features, store, dir, zone); err != nil {
				return err
			}
			actors := actor.NewManager(d.players, zone, store)
			r := router.New(flags, actors)
			var social repo.Social = new(memory.Social)
			if d.redis != nil {
				social = d.redis
			}
			push := newPeer(wsAddr+"/internal", key)
			defer push.client.CloseIdleConnections()
			reg := module.RegisterServices(r, store, zone, cross.SystemClock{}, social, push)
			bindOps(mux, reg.Ops())
			handler = admin.Wrap(handler, os.Getenv("ADMIN_TOKEN"), reg.Ops())
			bind(mux, "ready", func(_ context.Context, id int64) (empty, error) { r.Ready(id); return empty{}, nil })
			bindGame(mux, gate.LocalGame{Router: r, Actors: actors})
			stop = func(ctx context.Context) error {
				if err := actors.Shutdown(ctx); err != nil {
					return actors.Shutdown(ctx)
				}
				return nil
			}
		case "cross":
			addr = crossAddr
			var boss *cross.Service
			if d.redis != nil {
				boss, err = cross.NewPersistent(store, cross.SystemClock{}, d.redis)
				if err != nil {
					return err
				}
			} else {
				boss = cross.New(store, cross.SystemClock{})
			}
			defer boss.Close()
			bindCross(mux, d.arena, boss)
			bind(mux, "reload", func(context.Context, empty) (empty, error) { return empty{}, store.Reload(dir) })
		default:
			return fmt.Errorf("unknown role %s", role)
		}
	}
	l, err := net.Listen("tcp", addr)
	if err != nil {
		return err
	}
	srv := &http.Server{Handler: handler, ReadHeaderTimeout: 5 * time.Second, ReadTimeout: 15 * time.Second, WriteTimeout: 30 * time.Second, IdleTimeout: time.Minute}
	failures := make(chan error, 2)
	go func() { failures <- srv.Serve(l) }()
	if tcp != nil {
		go func() { failures <- g.ServeTCP(tcp) }()
	}
	log.Printf("%s listening on %s", role, l.Addr())
	select {
	case <-ctx.Done():
	case err = <-failures:
	}
	drain, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	if tcp != nil {
		_ = tcp.Close()
	}
	err = errors.Join(err, srv.Shutdown(drain))
	if stop != nil {
		err = errors.Join(err, stop(drain))
	}
	return err
}

// Game owns the effective switches. Serialize admin updates with table reloads.
func bindAdmin(ctx context.Context, m *http.ServeMux, flags *router.FeatureGate, db repo.FeatureRepo, store *config.Store, dir string, zone peer) error {
	if db != nil {
		overrides, err := db.Features(ctx)
		if err != nil {
			return err
		}
		for name, on := range overrides {
			flags.SetEnabled(name, on)
		}
	}
	var mu sync.Mutex
	bind(m, "toggle", func(ctx context.Context, q toggle) (empty, error) {
		mu.Lock()
		defer mu.Unlock()
		if _, ok := store.Current().Modules()[q.Name]; !ok {
			return empty{}, repo.ErrNotFound
		}
		if db != nil {
			if err := db.SetFeature(ctx, q.Name, q.Enabled); err != nil {
				return empty{}, err
			}
		}
		flags.SetEnabled(q.Name, q.Enabled)
		return empty{}, nil
	})
	prev := store.Current().Modules()
	store.OnReload(func(next *config.Config) { flags.Refresh(prev, next.Modules()); prev = next.Modules() })
	bind(m, "reload", func(ctx context.Context, _ empty) (empty, error) {
		mu.Lock()
		defer mu.Unlock()
		old := prev
		if _, err := config.Load(dir); err != nil {
			return empty{}, err
		}
		if err := zone.Reload(ctx); err != nil {
			return empty{}, err
		}
		if err := store.Reload(dir); err != nil {
			return empty{}, err
		}
		if db != nil {
			for name, on := range prev {
				if before, ok := old[name]; !ok || before != on {
					if err := db.SetFeature(ctx, name, on); err != nil {
						return empty{}, err
					}
				}
			}
		}
		return empty{}, nil
	})
	return nil
}
