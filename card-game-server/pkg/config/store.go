package config

import (
	"fmt"
	"sync"
	"sync/atomic"
)

// Source accepts a fixed snapshot in tests or a live Store in a running server.
type Source interface{ Current() *Config }

func (c *Config) Current() *Config { return c }

// Store publishes only complete immutable snapshots. Current never blocks on IO.
type Store struct {
	active    atomic.Pointer[Config]
	reload    sync.Mutex
	turns     sync.RWMutex
	callbacks []func(*Config)
}

func NewStore(initial *Config) *Store {
	if initial == nil {
		panic("nil initial configuration")
	}
	s := new(Store)
	s.active.Store(initial)
	return s
}
func (s *Store) Current() *Config { return s.active.Load() }

// Pin keeps related lookups and cache updates on the same version for one actor turn.
func (s *Store) Pin() (*Config, func()) {
	s.turns.RLock()
	return s.Current(), s.turns.RUnlock
}

// OnReload registers a short synchronous cache refresh. Callbacks must not
// recursively reload, pin, or wait on actors.
func (s *Store) OnReload(fn func(*Config)) {
	s.reload.Lock()
	defer s.reload.Unlock()
	s.callbacks = append(s.callbacks, fn)
}

func (s *Store) Reload(dir string) error {
	s.reload.Lock()
	defer s.reload.Unlock()
	next, err := Load(dir)
	if err != nil {
		return err
	}
	// Saved rosters and equipment instances reference these keys even when
	// a new set of tables is internally consistent without them.
	prev := s.Current()
	if prev != nil {
		for id := range prev.heroes {
			if _, ok := next.heroes[id]; !ok {
				return fmt.Errorf("heroes.json: cannot remove owned template %d on reload", id)
			}
		}
		for id, e := range prev.equips {
			n, ok := next.equips[id]
			if !ok || len(n.Affixes) != len(e.Affixes) || n.Slot != e.Slot || n.ExclusiveHeroID != e.ExclusiveHeroID {
				return fmt.Errorf("equips.json: incompatible template %d", id)
			}
		}
	}
	s.turns.Lock()
	defer s.turns.Unlock()
	s.active.Store(next)
	for _, fn := range s.callbacks {
		fn(next)
	}
	return nil
}
