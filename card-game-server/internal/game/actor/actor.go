// Package actor serializes player transactions and persistence in one mailbox per UID.
package actor

import (
	"context"
	"errors"
	"sync"
	"time"

	"card-game-server/internal/game/attr"
	"card-game-server/internal/repo"
	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"

	"google.golang.org/protobuf/proto"
)

// RankedResponse requests a single atomic score, defense and rank operation.
type RankedResponse interface {
	proto.Message
	SetRank(int32)
}

type Handler func(*repo.PlayerState) (proto.Message, errcode.Code)
type result struct {
	msg  proto.Message
	code errcode.Code
	err  error
}

type envelope struct {
	ctx     context.Context
	run     Handler
	reply   chan result
	offline bool
	query   bool
	durable bool
}

type PlayerActor struct {
	applied      *config.Config
	uid          int64
	manager      *ActorManager
	mailbox      chan envelope
	done         chan struct{}
	state        *repo.PlayerState
	dirty        bool
	conflicted   bool
	offlineSince time.Time
	// Protected by manager.mu; the player state itself is confined to loop.
	stopped bool
	saveErr error
}

type ActorManager struct {
	mu             sync.Mutex
	actors         map[int64]*PlayerActor
	closed         bool
	players        repo.PlayerRepo
	cross          repo.CrossRepo
	cfg            config.Source
	interval, idle time.Duration
}

func NewManager(p repo.PlayerRepo, cross repo.CrossRepo, c config.Source) *ActorManager {
	return &ActorManager{actors: map[int64]*PlayerActor{}, players: p, cross: cross, cfg: c, interval: 30 * time.Second, idle: 5 * time.Minute}
}

var ErrStopped = errors.New("actor stopped")

func (m *ActorManager) GetOrLoad(uid int64) (*PlayerActor, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.closed {
		return nil, ErrStopped
	}
	if uid <= 0 {
		return nil, repo.ErrNotFound
	}
	if a := m.actors[uid]; a != nil {
		return a, nil
	}
	a := &PlayerActor{uid: uid, manager: m, mailbox: make(chan envelope, 64), done: make(chan struct{})}
	m.actors[uid] = a
	go a.loop()
	return a, nil
}

// Admission and mailbox closure are mutually exclusive. Never block while holding mu.
func (a *PlayerActor) submit(e envelope) result {
	m := a.manager
	e.reply = make(chan result, 1)
	m.mu.Lock()
	if a.stopped || m.closed {
		m.mu.Unlock()
		return result{code: errcode.ERR_SERVER_BUSY, err: ErrStopped}
	}
	select {
	case a.mailbox <- e:
		m.mu.Unlock()
	default:
		m.mu.Unlock()
		return result{code: errcode.ERR_SERVER_BUSY, err: errors.New("mailbox full")}
	}
	// Once admitted, observe the actual transaction outcome even if the caller cancels.
	return <-e.reply
}

func (a *PlayerActor) Send(ctx context.Context, run Handler) (proto.Message, errcode.Code) {
	r := a.submit(envelope{ctx: ctx, run: run})
	return r.msg, r.code
}

func (a *PlayerActor) SendDurable(ctx context.Context, run Handler) (proto.Message, errcode.Code) {
	r := a.submit(envelope{ctx: ctx, run: run, durable: true})
	return r.msg, r.code
}

func (m *ActorManager) TowerBoard() repo.TowerBoard {
	board, _ := m.players.(repo.TowerBoard)
	return board
}

// Query runs against a detached snapshot and never commits its changes.
func (a *PlayerActor) Query(ctx context.Context, run Handler) (proto.Message, errcode.Code) {
	r := a.submit(envelope{ctx: ctx, run: run, query: true})
	return r.msg, r.code
}

func (a *PlayerActor) Offline(ctx context.Context) error {
	return a.submit(envelope{ctx: ctx, offline: true}).err
}

func (a *PlayerActor) save(ctx context.Context) error {
	if !a.dirty {
		return nil
	}
	if a.conflicted {
		return repo.ErrVersionConflict
	}
	if err := a.manager.players.Save(ctx, a.state); err != nil {
		// Keep the unsaved state for diagnosis. Never replay it over a newer owner.
		if errors.Is(err, repo.ErrVersionConflict) {
			a.conflicted = true
		}
		return err
	}
	a.state.Pending = nil
	a.dirty = false
	return nil
}

func (a *PlayerActor) handle(e envelope) (out result) {
	defer func() {
		if recover() != nil {
			out = result{code: errcode.ERR_INTERNAL, err: errors.New("player handler panic")}
		}
	}()
	if err := e.ctx.Err(); err != nil {
		return result{code: errcode.ERR_SERVER_BUSY, err: err}
	}
	if e.offline {
		a.offlineSince = time.Now()
		return result{err: a.save(e.ctx)}
	}
	if a.conflicted {
		return result{code: errcode.ERR_SERVER_BUSY, err: repo.ErrVersionConflict}
	}
	a.offlineSince = time.Time{}
	m := a.manager
	cfg := m.cfg.Current()
	live, hot := m.cfg.(*config.Store)
	if hot {
		pinned, release := live.Pin()
		defer release()
		cfg = pinned
	}
	remember := func(p *repo.PlayerState) {
		if cache, ok := m.cross.(interface{ RememberDefense(*repo.PlayerState) }); hot && ok {
			cache.RememberDefense(p)
		}
	}
	if a.state == nil {
		s, err := m.players.Load(e.ctx, a.uid)
		fresh := errors.Is(err, repo.ErrNotFound)
		if fresh {
			s = attr.NewPlayer(a.uid, cfg)
		} else if err != nil {
			return result{code: errcode.ERR_INTERNAL}
		}
		if !fresh && hot {
			attr.Refresh(s, cfg)
		}
		if err := m.cross.SaveSnapshot(e.ctx, attr.Defense(s, cfg)); err != nil {
			return result{code: errcode.ERR_INTERNAL}
		}
		remember(s)
		a.state = s
		a.dirty = fresh || hot
		a.applied = cfg
	} else if a.applied != cfg {
		refreshed := a.state.Clone()
		attr.Refresh(refreshed, cfg)
		if err := m.cross.SaveSnapshot(e.ctx, attr.Defense(refreshed, cfg)); err != nil {
			return result{code: errcode.ERR_INTERNAL}
		}
		a.state = refreshed
		a.applied = cfg
		a.dirty = true
	}
	// A rejected transaction cannot leak partial mutations, including audit entries.
	next := a.state.Clone()
	msg, code := e.run(next)
	if code != errcode.OK {
		return result{code: code}
	}
	if e.query {
		return result{msg: msg}
	}
	def := attr.Defense(next, cfg)
	if e.durable {
		// Commit assets, progression and audits before publishing derived defenses.
		if err := m.players.Save(e.ctx, next); err != nil {
			if errors.Is(err, repo.ErrVersionConflict) {
				a.conflicted = true
			}
			return result{code: errcode.ERR_INTERNAL}
		}
		next.Pending = nil
		if !proto.Equal(attr.Defense(a.state, cfg), def) {
			if err := m.cross.SaveSnapshot(e.ctx, def); err != nil {
				// Player save already committed. Retry projection on the next turn.
				a.applied = nil
			}
		}
	} else if ranked, ok := msg.(RankedResponse); ok {
		store, ok := m.cross.(repo.RankedSnapshots)
		if !ok {
			return result{code: errcode.ERR_INTERNAL}
		}
		rank, err := store.SaveRankedSnapshot(e.ctx, def)
		if err != nil {
			return result{code: errcode.ERR_INTERNAL}
		}
		ranked.SetRank(rank)
		remember(next)
	} else if !proto.Equal(attr.Defense(a.state, cfg), def) {
		if err := m.cross.SaveSnapshot(e.ctx, def); err != nil {
			return result{code: errcode.ERR_INTERNAL}
		}
		remember(next)
	}
	if msg != nil {
		msg = proto.Clone(msg)
	}
	a.state = next
	a.dirty = !e.durable
	return result{msg: msg}
}

func (a *PlayerActor) loop() {
	defer close(a.done)
	ticker := time.NewTicker(a.manager.interval)
	defer ticker.Stop()
	for {
		select {
		case e, ok := <-a.mailbox:
			if !ok {
				a.saveErr = a.save(context.Background())
				return
			}
			e.reply <- a.handle(e)
		case now := <-ticker.C:
			if err := a.save(context.Background()); err != nil {
				continue
			}
			if !a.offlineSince.IsZero() && now.Sub(a.offlineSince) >= a.manager.idle {
				m := a.manager
				m.mu.Lock()
				if !m.closed && len(a.mailbox) == 0 {
					delete(m.actors, a.uid)
					a.stopped = true
					m.mu.Unlock()
					return
				}
				m.mu.Unlock()
			}
		}
	}
}

// Shutdown stops admission, drains accepted work and waits for every final save.
// A failed final save leaves the stopped actor available for a subsequent retry.
func (m *ActorManager) Shutdown(ctx context.Context) error {
	m.mu.Lock()
	retry := m.closed
	m.closed = true
	var actors []*PlayerActor
	for _, a := range m.actors {
		if !a.stopped {
			a.stopped = true
			close(a.mailbox)
		}
		actors = append(actors, a)
	}
	m.mu.Unlock()
	var failure error
	for _, a := range actors {
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-a.done:
		}
		m.mu.Lock()
		if retry && a.saveErr != nil {
			a.saveErr = a.save(ctx)
		}
		failure = errors.Join(failure, a.saveErr)
		m.mu.Unlock()
	}
	return failure
}
func (m *ActorManager) Snapshots() repo.CrossRepo { return m.cross }
