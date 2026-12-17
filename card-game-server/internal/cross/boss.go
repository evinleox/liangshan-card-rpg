// Package cross owns one authoritative boss scoreboard per war zone.
package cross

import (
	"cmp"
	"slices"
	"sync"
	"time"

	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"
)

type Clock interface{ Now() time.Time }
type SystemClock struct{}

func (SystemClock) Now() time.Time { return time.Now() }

// AlarmClock can schedule proactive settlements. Clocks with only Now still
// trigger an exact-boundary catch-up on Refresh or the next operation.
// At must schedule asynchronously and return a non-blocking cancellation.
type AlarmClock interface {
	Clock
	At(deadline time.Time, callback func()) func()
}

func (SystemClock) At(deadline time.Time, callback func()) func() {
	timer := time.AfterFunc(time.Until(deadline), callback)
	return func() { timer.Stop() }
}

const daySeconds int64 = 86400
const weekSeconds = 7 * daySeconds

// WeekID is the Unix timestamp of the most recent Monday midnight in UTC+8.
func WeekID(t time.Time) int64 {
	local := t.In(time.FixedZone("UTC+8", 8*3600))
	days := (int(local.Weekday()) + 6) % 7
	return time.Date(local.Year(), local.Month(), local.Day()-days, 0, 0, 0, 0, local.Location()).Unix()
}

type Entry struct {
	UID, Damage int64
	Rank        int32
}
type Status struct {
	WeekID, DayID int64
	Remaining     int32
	Entry
	ClaimableWeekID int64
}
type Report struct {
	UID, WeekID, DayID int64
	Attempt            int32
	Damage             int64
}
type Prize struct {
	WeekID, SettledAt, ExpireAt int64
	Rank                        int32
	Tier                        config.BossTier
}

// Client is shared by the Game nodes in a zone. UIDs are globally unique.
type Client interface {
	Info(uid int64) Status
	ReportDamage(Report) (Status, errcode.Code)
	Rank(limit int32) (int64, []Entry)
	Claim(uid, weekID int64) (Prize, errcode.Code)
}

type BossScore struct {
	Damage int64
	Day    int64
	Used   int32
}
type BossAward struct {
	Prize   Prize
	Claimed bool
}
type Service struct {
	storage     CrossBossRepo
	revision    int64
	stale       bool
	mu          sync.Mutex
	clock       Clock
	rules       config.CrossBoss
	week        int64
	scores      map[int64]BossScore
	previous    map[int64]BossAward
	cancelAlarm func()
}

var _ Client = (*Service)(nil)

func New(c config.Source, clock Clock) *Service {
	svc := &Service{clock: clock, rules: c.Current().CrossBoss(), week: WeekID(clock.Now()), scores: make(map[int64]BossScore)}
	if store, ok := c.(*config.Store); ok {
		store.OnReload(func(next *config.Config) {
			svc.mu.Lock()
			defer svc.mu.Unlock()
			svc.advance()
			svc.rules = next.CrossBoss()
		})
	}
	return svc
}

// Only an active board needs a timer. All operations also check rollover under
// lock so a delayed timer cannot accept a late write or extend a title.
func (s *Service) schedule() {
	clock, ok := s.clock.(AlarmClock)
	if !ok || s.cancelAlarm != nil {
		return
	}
	deadline := time.Unix(s.week+weekSeconds, 0)
	s.cancelAlarm = clock.At(deadline, s.Refresh)
}

func (s *Service) Refresh() {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.advance()
}

func (s *Service) advance() int64 {
	if s.stale && s.restore() != nil {
		return -1
	}
	now := s.clock.Now()
	week := WeekID(now)
	if week > s.week {
		if s.cancelAlarm != nil {
			s.cancelAlarm()
			s.cancelAlarm = nil
		}
		s.previous = make(map[int64]BossAward)
		// Missed weeks have no participants. Older awards have already expired.
		if week == s.week+weekSeconds {
			s.settle(week)
		}
		if !s.commit(Change{Week: week, Settlement: s.previous}) {
			return -1
		}
		s.week = week
		s.scores = make(map[int64]BossScore)
	}
	return (now.Unix() + 8*3600) / daySeconds
}

func (s *Service) settle(boundary int64) {
	rows := s.sorted()
	for _, e := range rows {
		if e.Rank > s.rules.Top {
			break
		}
		for _, tier := range s.rules.Weekly {
			if e.Rank < tier.From || e.Rank > tier.To {
				continue
			}
			s.previous[e.UID] = BossAward{Prize: Prize{
				WeekID: s.week, SettledAt: boundary, ExpireAt: boundary + int64(s.rules.TitleDays)*daySeconds,
				Rank: e.Rank, Tier: tier,
			}}
			break
		}
	}
}

func ahead(uid, damage, otherID, otherDamage int64) bool {
	return damage > otherDamage || damage == otherDamage && uid < otherID
}

func (s *Service) sorted() []Entry {
	rows := make([]Entry, 0, len(s.scores))
	for uid, v := range s.scores {
		rows = append(rows, Entry{UID: uid, Damage: v.Damage})
	}
	slices.SortFunc(rows, func(a, b Entry) int {
		if a.Damage != b.Damage {
			return cmp.Compare(b.Damage, a.Damage)
		}
		return cmp.Compare(a.UID, b.UID)
	})
	for i := range rows {
		rows[i].Rank = int32(i + 1)
	}
	return rows
}

func (s *Service) Rank(limit int32) (int64, []Entry) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.advance() < 0 {
		return 0, nil
	}
	if limit <= 0 || limit > s.rules.Top {
		limit = s.rules.Top
	}
	rows := s.sorted()
	return s.week, rows[:min(len(rows), int(limit))]
}

func (s *Service) status(uid, day int64) Status {
	out := Status{WeekID: s.week, DayID: day, Remaining: s.rules.DailyLimit, Entry: Entry{UID: uid}}
	if a, ok := s.previous[uid]; ok && !a.Claimed {
		out.ClaimableWeekID = a.Prize.WeekID
	}
	v, ok := s.scores[uid]
	if !ok {
		return out
	}
	if v.Day == day {
		out.Remaining = max(0, out.Remaining-v.Used)
	}
	out.Damage = v.Damage
	out.Rank = 1
	for id, row := range s.scores {
		if ahead(id, row.Damage, uid, v.Damage) {
			out.Rank++
		}
	}
	return out
}

func (s *Service) Info(uid int64) Status {
	s.mu.Lock()
	defer s.mu.Unlock()
	day := s.advance()
	if day < 0 {
		return Status{}
	}
	return s.status(uid, day)
}

// The day and ordinal form a per-player attempt key. Two servers reporting the
// same attempt cannot both consume a ticket or collect participation rewards.
func (s *Service) ReportDamage(r Report) (Status, errcode.Code) {
	s.mu.Lock()
	defer s.mu.Unlock()
	day := s.advance()
	if day < 0 {
		return Status{}, errcode.ERR_INTERNAL
	}
	if r.UID <= 0 || r.Damage < 0 || r.Damage > int64(s.rules.Base.HP) || r.Attempt < 1 {
		return Status{}, errcode.ERR_INVALID_ARGUMENT
	}
	if r.WeekID != s.week || r.DayID != day {
		return Status{}, errcode.ERR_BOSS_PERIOD_CHANGED
	}
	v := s.scores[r.UID]
	if v.Day != day {
		v.Day = day
		v.Used = 0
	}
	if v.Used >= s.rules.DailyLimit {
		return Status{}, errcode.ERR_DAILY_LIMIT_REACHED
	}
	if r.Attempt != v.Used+1 {
		return Status{}, errcode.ERR_BOSS_PERIOD_CHANGED
	}
	v.Used++
	v.Damage += r.Damage
	if !s.commit(Change{Week: s.week, UID: r.UID, Score: &v}) {
		return Status{}, errcode.ERR_INTERNAL
	}
	s.scores[r.UID] = v
	s.schedule()
	return s.status(r.UID, day), errcode.OK
}

// PrizeReader lets Game validate the frozen reward before consuming it.
type PrizeReader interface {
	PreviewPrize(uid, weekID int64) (Prize, errcode.Code)
}

func (s *Service) PreviewPrize(uid, weekID int64) (Prize, errcode.Code) {
	return s.prize(uid, weekID, false)
}
func (s *Service) Claim(uid, weekID int64) (Prize, errcode.Code) {
	return s.prize(uid, weekID, true)
}
func (s *Service) prize(uid, weekID int64, consume bool) (Prize, errcode.Code) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.advance() < 0 {
		return Prize{}, errcode.ERR_INTERNAL
	}
	a, ok := s.previous[uid]
	if !ok || weekID != 0 && weekID != a.Prize.WeekID {
		return Prize{}, errcode.ERR_NO_WEEKLY_REWARD
	}
	if a.Claimed {
		return Prize{}, errcode.ERR_ALREADY_CLAIMED
	}
	if consume {
		a.Claimed = true
		if !s.commit(Change{Week: s.week, UID: uid, Award: &a}) {
			return Prize{}, errcode.ERR_INTERNAL
		}
		s.previous[uid] = a
	}
	p := a.Prize
	p.Tier.Rewards = slices.Clone(p.Tier.Rewards)
	return p, errcode.OK
}
