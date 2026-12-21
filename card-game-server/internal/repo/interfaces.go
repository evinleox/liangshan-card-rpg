package repo

import (
	"context"
	"errors"
	"maps"
	"slices"
	"time"

	"card-game-server/pkg/pb"

	"google.golang.org/protobuf/proto"
)

var ErrVersionConflict = errors.New("player version conflict")
var ErrNotFound = errors.New("record not found")
var ErrPassword = errors.New("password mismatch")

type TokenRepo interface {
	PutToken(context.Context, int64, string, time.Duration) error
	ConsumeToken(context.Context, int64, string) (bool, error)
}
type FeatureRepo interface {
	SetFeature(context.Context, string, bool) error
	Features(context.Context) (map[string]bool, error)
}

type AccountRepo interface {
	GetOrCreate(ctx context.Context, account, passwordHash string) (int64, error)
}

type PlayerRepo interface {
	Load(context.Context, int64) (*PlayerState, error)
	// Save persists state and pending audits atomically. Caller clears Pending on success.
	Save(context.Context, *PlayerState) error
}

type CrossRepo = ArenaRepo

type ArenaRepo interface {
	SaveSnapshot(context.Context, *pb.PvpSnapshot) error
	GetSnapshot(context.Context, int64) (*pb.PvpSnapshot, error)
	UpdateScore(context.Context, int64, int64) error
	GetTopRank(context.Context, int) ([]*pb.RankEntry, error)
	MatchOpponents(context.Context, int64, int64, int) ([]*pb.PvpSnapshot, error)
}

// RankedSnapshots commits the defense and score, returning the rank at that commit.
type RankedSnapshots interface {
	SaveRankedSnapshot(context.Context, *pb.PvpSnapshot) (int32, error)
}

type Audit struct {
	UID    int64  `json:"uid"`
	Reason string `json:"reason"`
	Asset  string `json:"asset"`
	Delta  int64  `json:"delta"`
	After  int64  `json:"after"`
	TS     int64  `json:"ts"`
}

type Purchase struct{ Day, Count int64 }
type Subscription struct{ Expires, ClaimDay int64 }
type PassState struct {
	SeasonID   int32
	Exp        int64
	Premium    bool
	Free, Paid map[int32]bool
}
type Title struct {
	Name     string
	ExpireAt int64
}
type TowerState struct {
	MaxFloor  int32
	ReachedAt int64
	SweepDay  int64
	Swept     bool
}

type TowerBoard interface {
	TowerRank(context.Context, int64, int) ([]*pb.RankEntry, int32, error)
}

type PlayerState struct {
	Tower TowerState
	SocialState
	Version              int64
	Titles               map[int32]Title
	EquippedTitleID      int32
	LastBossClaimWeek    int64
	Purchases            map[int32]Purchase
	Cards                map[int32]Subscription
	Pass                 PassState
	LastEquipUID         int64
	UID                  int64
	Nickname             string
	Diamond, Gold, Score int64
	ArenaCoin, BossCoin  int64
	MaxStageID           int32
	Heroes               map[int32]*pb.Hero
	Items                map[int32]int64
	Equips               map[int64]*pb.Equip
	Formations           map[pb.FormationType]*pb.Formation
	Pity                 map[int32]int32
	Pending              []Audit
}

// ActiveTitleID is the effective title, even if the player was offline at expiry.
func (s *PlayerState) ActiveTitleID(now int64) int32 {
	if s.Titles[s.EquippedTitleID].ExpireAt <= now {
		return 0
	}
	return s.EquippedTitleID
}

func (s *PlayerState) Record(reason, asset string, delta, after int64) {
	if delta != 0 {
		s.Pending = append(s.Pending, Audit{s.UID, reason, asset, delta, after, time.Now().UnixMilli()})
	}
}

func cloneMap[K comparable, V proto.Message](m map[K]V) map[K]V {
	out := make(map[K]V, len(m))
	for k, v := range m {
		out[k] = proto.Clone(v).(V)
	}
	return out
}

func (s *PlayerState) Clone() *PlayerState {
	v := *s
	v.Daily.Progress = maps.Clone(s.Daily.Progress)
	v.Daily.Claimed = maps.Clone(s.Daily.Claimed)
	v.Daily.Chests = maps.Clone(s.Daily.Chests)
	v.Mail = maps.Clone(s.Mail)
	if s.Welcome != nil {
		v.Welcome = proto.Clone(s.Welcome).(*pb.MailItem)
	}
	v.Titles = maps.Clone(s.Titles)
	v.Purchases = maps.Clone(s.Purchases)
	v.Cards = maps.Clone(s.Cards)
	v.Pass.Free = maps.Clone(s.Pass.Free)
	v.Pass.Paid = maps.Clone(s.Pass.Paid)
	v.Heroes = cloneMap(s.Heroes)
	v.Equips = cloneMap(s.Equips)
	v.Formations = cloneMap(s.Formations)
	v.Items = maps.Clone(s.Items)
	v.Pity = maps.Clone(s.Pity)
	v.Pending = slices.Clone(s.Pending)
	return &v
}
