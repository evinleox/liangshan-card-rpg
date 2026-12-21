package actor

import (
	"context"
	"errors"
	"testing"
	"time"

	"card-game-server/internal/repo"
	"card-game-server/internal/repo/memory"
	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"

	"google.golang.org/protobuf/proto"
)

func manager(t *testing.T) (*ActorManager, *memory.Store) {
	t.Helper()
	cfg, err := config.Load("../../../configs")
	if err != nil {
		t.Fatal(err)
	}
	db := memory.New()
	return NewManager(db, db, cfg), db
}

func TestSaveOfflineAndIdle(t *testing.T) {
	ctx := context.Background()
	m, db := manager(t)
	m.interval = time.Millisecond * 5
	m.idle = time.Millisecond * 20
	a, _ := m.GetOrLoad(1)
	_, code := a.Send(ctx, func(s *repo.PlayerState) (proto.Message, errcode.Code) {
		s.Nickname = "saved"
		return nil, errcode.OK
	})
	if code != errcode.OK {
		t.Fatal(code)
	}
	deadline := time.After(3 * time.Second)
	for {
		if v, err := db.Load(ctx, 1); err == nil && v.Nickname == "saved" {
			break
		}
		select {
		case <-deadline:
			t.Fatal("periodic flush missing")
		case <-time.After(time.Millisecond):
		}
	}
	if err := a.Offline(ctx); err != nil {
		t.Fatal(err)
	}
	select {
	case <-a.done:
	case <-deadline:
		t.Fatal("idle actor not released")
	}
	b, _ := m.GetOrLoad(1)
	if a == b {
		t.Fatal("stale actor")
	}
	msg, code := b.Send(ctx, func(s *repo.PlayerState) (proto.Message, errcode.Code) {
		return &pb.PlayerInfoResp{Nickname: s.Nickname}, errcode.OK
	})
	if code != errcode.OK || msg.(*pb.PlayerInfoResp).Nickname != "saved" {
		t.Fatal(code)
	}
	if err := m.Shutdown(ctx); err != nil {
		t.Fatal(err)
	}
	if len(db.Audits()) != 4 {
		t.Fatal("duplicate audits")
	}
}

type flaky struct {
	*memory.Store
	fail bool
}

func (f *flaky) Save(ctx context.Context, s *repo.PlayerState) error {
	if f.fail {
		f.fail = false
		return errors.New("write failed")
	}
	return f.Store.Save(ctx, s)
}

func TestShutdownRetryAndRollback(t *testing.T) {
	ctx := context.Background()
	m, db := manager(t)
	m.players = &flaky{db, true}
	a, _ := m.GetOrLoad(1)
	_, code := a.Send(ctx, func(s *repo.PlayerState) (proto.Message, errcode.Code) {
		s.Diamond = 0
		s.Record("aborted", "diamond", -3000, 0)
		return nil, errcode.ERR_INVALID_ARGUMENT
	})
	if code != errcode.ERR_INVALID_ARGUMENT {
		t.Fatal(code)
	}
	if err := m.Shutdown(ctx); err == nil {
		t.Fatal("lost save error")
	}
	if err := m.Shutdown(ctx); err != nil {
		t.Fatal(err)
	}
	s, err := db.Load(ctx, 1)
	if err != nil || s.Diamond != 3000 || len(db.Audits()) != 4 {
		t.Fatal(err, s)
	}
	if _, code := a.Send(ctx, nil); code != errcode.ERR_SERVER_BUSY {
		t.Fatal(code)
	}
	if _, err := m.GetOrLoad(1); err != ErrStopped {
		t.Fatal(err)
	}
}

func TestShutdownDrainsMailbox(t *testing.T) {
	m, db := manager(t)
	a, _ := m.GetOrLoad(1)
	started, release := make(chan struct{}), make(chan struct{})
	result := make(chan errcode.Code, 1)
	go func() {
		_, code := a.Send(context.Background(), func(s *repo.PlayerState) (proto.Message, errcode.Code) {
			close(started)
			<-release
			s.Nickname = "last"
			return nil, errcode.OK
		})
		result <- code
	}()
	<-started
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if err := m.Shutdown(ctx); !errors.Is(err, context.Canceled) {
		t.Fatal(err)
	}
	close(release)
	if code := <-result; code != errcode.OK {
		t.Fatal(code)
	}
	if err := m.Shutdown(context.Background()); err != nil {
		t.Fatal(err)
	}
	s, err := db.Load(context.Background(), 1)
	if err != nil || s.Nickname != "last" {
		t.Fatal(s, err)
	}
}

type staleRepo struct{ repo.PlayerRepo }

func (staleRepo) Save(context.Context, *repo.PlayerState) error { return repo.ErrVersionConflict }
func TestVersionConflictStopsStaleActor(t *testing.T) {
	m, db := manager(t)
	m.players = staleRepo{db}
	a, err := m.GetOrLoad(1)
	if err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()
	calls := 0
	write := func(*repo.PlayerState) (proto.Message, errcode.Code) { calls++; return nil, errcode.OK }
	if _, code := a.Send(ctx, write); code != errcode.OK {
		t.Fatal(code)
	}
	if err = a.Offline(ctx); !errors.Is(err, repo.ErrVersionConflict) {
		t.Fatal(err)
	}
	if _, code := a.Send(ctx, write); code != errcode.ERR_SERVER_BUSY || calls != 1 {
		t.Fatal("stale writer accepted", code, calls)
	}
	if err = m.Shutdown(ctx); !errors.Is(err, repo.ErrVersionConflict) {
		t.Fatal(err)
	}
}

func TestDurableRetryDoesNotDoubleCharge(t *testing.T) {
	ctx := context.Background()
	m, db := manager(t)
	m.players = &flaky{db, true}
	defer m.Shutdown(ctx)
	a, err := m.GetOrLoad(1)
	if err != nil {
		t.Fatal(err)
	}
	spend := func(s *repo.PlayerState) (proto.Message, errcode.Code) {
		s.Gold -= 500
		s.Record("test.enhance", "gold", -500, s.Gold)
		return &pb.EquipEnhanceResp{Gold: s.Gold}, errcode.OK
	}
	if _, code := a.SendDurable(ctx, spend); code != errcode.ERR_INTERNAL || len(db.Audits()) != 0 {
		t.Fatal("failed save leaked", code)
	}
	msg, code := a.SendDurable(ctx, spend)
	saved, err := db.Load(ctx, 1)
	if err != nil || code != 0 || msg.(*pb.EquipEnhanceResp).Gold != 9500 || saved.Gold != 9500 || len(db.Audits()) != 5 {
		t.Fatal("retry", err, msg, code, db.Audits())
	}
}
