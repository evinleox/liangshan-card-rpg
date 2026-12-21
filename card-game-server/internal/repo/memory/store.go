package memory

import (
	"context"
	"slices"
	"sort"
	"sync"

	"card-game-server/internal/repo"
	"card-game-server/pkg/pb"

	"google.golang.org/protobuf/proto"
)

type account struct {
	uid  int64
	hash string
}

type Store struct {
	towerOrder map[int64]int64
	sequence   int64
	mu         sync.RWMutex
	accounts   map[string]account
	players    map[int64]*repo.PlayerState
	unsaved    map[int64]*repo.PlayerState
	snapshots  map[int64]*pb.PvpSnapshot
	ranks      map[int64]int64
	audits     []repo.Audit
}

func New() *Store {
	return &Store{unsaved: map[int64]*repo.PlayerState{}, accounts: map[string]account{}, players: map[int64]*repo.PlayerState{}, snapshots: map[int64]*pb.PvpSnapshot{}, ranks: map[int64]int64{}}
}

var _ repo.AccountRepo = (*Store)(nil)
var _ repo.PlayerRepo = (*Store)(nil)
var _ repo.CrossRepo = (*Store)(nil)

func (s *Store) GetOrCreate(ctx context.Context, name, hash string) (int64, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := ctx.Err(); err != nil {
		return 0, err
	}
	a, ok := s.accounts[name]
	if !ok {
		a = account{int64(len(s.accounts)) + 1, hash}
		s.accounts[name] = a
	}
	if a.hash != hash {
		return 0, repo.ErrPassword
	}
	return a.uid, nil
}

func (s *Store) Load(ctx context.Context, uid int64) (*repo.PlayerState, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	p := s.players[uid]
	if p == nil {
		return nil, repo.ErrNotFound
	}
	return p.Clone(), nil
}

func (s *Store) Save(ctx context.Context, p *repo.PlayerState) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := ctx.Err(); err != nil {
		return err
	}
	v := p.Clone()
	s.audits = append(s.audits, v.Pending...)
	v.Pending = nil
	if old := s.players[p.UID]; v.Tower.MaxFloor > 0 && (old == nil || old.Tower.MaxFloor < v.Tower.MaxFloor) {
		if s.towerOrder == nil {
			s.towerOrder = map[int64]int64{}
		}
		s.sequence++
		s.towerOrder[p.UID] = s.sequence
	}
	s.players[p.UID] = v
	delete(s.unsaved, p.UID)
	return nil
}

// RememberDefense preserves the inputs of a published snapshot until the next
// player save. Reload must also cover changes still buffered by online actors.
func (s *Store) RememberDefense(p *repo.PlayerState) {
	inputs := &repo.PlayerState{UID: p.UID, Nickname: p.Nickname, Heroes: p.Heroes, Equips: p.Equips, Formations: p.Formations}
	snapshot := inputs.Clone()
	s.mu.Lock()
	defer s.mu.Unlock()
	s.unsaved[p.UID] = snapshot
}

// RefreshDefenses replaces derived data only. Ranking remains authoritative.
func (s *Store) RefreshDefenses(build func(*repo.PlayerState) *pb.PvpSnapshot) {
	s.mu.Lock()
	defer s.mu.Unlock()
	for id := range s.snapshots {
		p := s.unsaved[id]
		if p == nil {
			p = s.players[id]
		}
		if p != nil {
			next := build(p.Clone())
			next.Player.Score = s.ranks[id]
			s.snapshots[id] = next
		}
	}
}

func (s *Store) Audits() []repo.Audit {
	s.mu.RLock()
	defer s.mu.RUnlock()
	return slices.Clone(s.audits)
}

func (s *Store) SaveSnapshot(ctx context.Context, p *pb.PvpSnapshot) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := ctx.Err(); err != nil {
		return err
	}
	uid := p.Player.Uid
	v := proto.Clone(p).(*pb.PvpSnapshot)
	if score, ok := s.ranks[uid]; ok {
		v.Player.Score = score
	} else {
		s.ranks[uid] = v.Player.Score
	}
	s.snapshots[uid] = v
	return nil
}

func (s *Store) SaveRankedSnapshot(ctx context.Context, p *pb.PvpSnapshot) (int32, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := ctx.Err(); err != nil {
		return 0, err
	}
	uid, score := p.Player.Uid, p.Player.Score
	s.snapshots[uid] = proto.Clone(p).(*pb.PvpSnapshot)
	s.ranks[uid] = score
	rank := int32(1)
	for other, v := range s.ranks {
		if v > score || v == score && other < uid {
			rank++
		}
	}
	return rank, nil
}

func (s *Store) GetSnapshot(ctx context.Context, id int64) (*pb.PvpSnapshot, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	v := s.snapshots[id]
	if v == nil {
		return nil, repo.ErrNotFound
	}
	return proto.Clone(v).(*pb.PvpSnapshot), nil
}

func (s *Store) UpdateScore(ctx context.Context, id, score int64) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := ctx.Err(); err != nil {
		return err
	}
	s.ranks[id] = score
	if v := s.snapshots[id]; v != nil {
		v.Player.Score = score
	}
	return nil
}

func (s *Store) GetTopRank(ctx context.Context, n int) ([]*pb.RankEntry, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	var rows []*pb.RankEntry
	for id, score := range s.ranks {
		row := &pb.RankEntry{Uid: id, Score: score}
		if snap := s.snapshots[id]; snap != nil {
			row = proto.Clone(snap.Player).(*pb.RankEntry)
		}
		rows = append(rows, row)
	}
	sort.Slice(rows, func(i, j int) bool {
		a, b := rows[i], rows[j]
		if a.Score == b.Score {
			return a.Uid < b.Uid
		}
		return a.Score > b.Score
	})
	rows = rows[:min(len(rows), max(n, 0))]
	for i, v := range rows {
		v.Rank = int32(i + 1)
	}
	return rows, nil
}

func (s *Store) MatchOpponents(ctx context.Context, id, score int64, n int) ([]*pb.PvpSnapshot, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	var rows []*pb.PvpSnapshot
	for uid, v := range s.snapshots {
		if uid != id {
			rows = append(rows, v)
		}
	}
	dist := func(v int64) int64 { return max(score-v, v-score) }
	sort.Slice(rows, func(i, j int) bool {
		a, b := rows[i].Player, rows[j].Player
		if dist(a.Score) == dist(b.Score) {
			return a.Uid < b.Uid
		}
		return dist(a.Score) < dist(b.Score)
	})
	rows = rows[:min(len(rows), max(n, 0))]
	for i, v := range rows {
		rows[i] = proto.Clone(v).(*pb.PvpSnapshot)
	}
	return rows, nil
}

func (s *Store) LookupAccount(ctx context.Context, name string) (int64, string, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	if err := ctx.Err(); err != nil {
		return 0, "", err
	}
	a, ok := s.accounts[name]
	if !ok {
		return 0, "", repo.ErrNotFound
	}
	return a.uid, a.hash, nil
}

func (s *Store) TowerRank(ctx context.Context, uid int64, limit int) ([]*pb.RankEntry, int32, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	if err := ctx.Err(); err != nil {
		return nil, 0, err
	}
	var entries []*pb.RankEntry
	for id, p := range s.players {
		if p.Tower.MaxFloor > 0 {
			entries = append(entries, &pb.RankEntry{Uid: id, Nickname: p.Nickname, Score: int64(p.Tower.MaxFloor)})
		}
	}
	sort.Slice(entries, func(i, j int) bool {
		a, b := entries[i], entries[j]
		if a.Score != b.Score {
			return a.Score > b.Score
		}
		x, y := s.players[a.Uid].Tower.ReachedAt, s.players[b.Uid].Tower.ReachedAt
		if x != y {
			return x < y
		}
		return s.towerOrder[a.Uid] < s.towerOrder[b.Uid]
	})
	var mine int32
	for i, e := range entries {
		e.Rank = int32(i + 1)
		if e.Uid == uid {
			mine = e.Rank
		}
	}
	return entries[:min(limit, len(entries))], mine, nil
}
