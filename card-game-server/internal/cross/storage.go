package cross

import (
	"card-game-server/pkg/config"
	"errors"
)

// CrossBossRepo persists the active board and frozen previous settlement.
// Each write compares the revision loaded by this zone's single writer.
type CrossBossRepo interface {
	LoadBoss() (Board, error)
	SaveBoss(revision int64, change Change) error
}
type Board struct {
	Week, Revision int64
	Scores         map[int64]BossScore
	Previous       map[int64]BossAward
}

// UID zero rolls the week. Otherwise exactly one record is changed.
type Change struct {
	Week, UID  int64
	Score      *BossScore
	Award      *BossAward
	Settlement map[int64]BossAward
}

func NewPersistent(c config.Source, clock Clock, db CrossBossRepo) (*Service, error) {
	svc := New(c, clock)
	svc.storage = db
	svc.mu.Lock()
	defer svc.mu.Unlock()
	if err := svc.restore(); err != nil {
		return nil, err
	}
	if svc.advance() < 0 {
		return nil, errors.New("cannot persist weekly settlement")
	}
	return svc, nil
}

func (s *Service) restore() error {
	b, err := s.storage.LoadBoss()
	if err != nil {
		return err
	}
	if s.cancelAlarm != nil {
		s.cancelAlarm()
		s.cancelAlarm = nil
	}
	s.week, s.revision, s.scores, s.previous = b.Week, b.Revision, b.Scores, b.Previous
	if s.week == 0 {
		s.week = WeekID(s.clock.Now())
	}
	if s.scores == nil {
		s.scores = map[int64]BossScore{}
	}
	s.stale = false
	if len(s.scores) > 0 && s.week >= WeekID(s.clock.Now()) {
		s.schedule()
	}
	return nil
}
func (s *Service) commit(change Change) bool {
	if s.storage == nil {
		return true
	}
	if s.storage.SaveBoss(s.revision, change) != nil {
		// A reply may have been lost after Redis committed. Restore before serving again.
		s.stale = true
		return false
	}
	s.revision++
	return true
}
func (s *Service) Close() {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.cancelAlarm != nil {
		s.cancelAlarm()
		s.cancelAlarm = nil
	}
}
