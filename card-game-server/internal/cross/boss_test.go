package cross

import (
	"sync"
	"testing"
	"time"

	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"
)

type fakeClock struct {
	t        time.Time
	alarm    func()
	deadline time.Time
}

func (c *fakeClock) At(deadline time.Time, callback func()) func() {
	c.deadline = deadline
	c.alarm = callback
	return func() { c.alarm = nil }
}

func (c *fakeClock) Now() time.Time { return c.t }

// Sunday 15:59:59 UTC is one second before Monday in UTC+8.
func fixture(t *testing.T) (*Service, *fakeClock) {
	t.Helper()
	c, err := config.Load("../../configs")
	if err != nil {
		t.Fatal(err)
	}
	clock := &fakeClock{t: time.Date(2026, 12, 20, 15, 59, 59, 0, time.UTC)}
	return New(c, clock), clock
}
func attempt(s *Service, uid, damage int64) Report {
	v := s.Info(uid)
	return Report{UID: uid, WeekID: v.WeekID, DayID: v.DayID, Attempt: 4 - v.Remaining, Damage: damage}
}

func TestMondaySettlement(t *testing.T) {
	s, clock := fixture(t)
	monday := time.Date(2026, 12, 20, 16, 0, 0, 0, time.UTC)
	old := monday.AddDate(0, 0, -7).Unix()
	if got := WeekID(monday.Add(-time.Nanosecond)); got != old {
		t.Fatal(got)
	}
	if got := WeekID(monday); got != monday.Unix() {
		t.Fatal(got)
	}
	for id := int64(51); id >= 1; id-- {
		// Equal damage must yield stable, unique ranks regardless of arrival order.
		if _, code := s.ReportDamage(attempt(s, id, 500)); code != 0 {
			t.Fatal(code)
		}
	}
	if week, rows := s.Rank(100); week != old || len(rows) != 50 || rows[0].UID != 1 || rows[49].UID != 50 {
		t.Fatal(week, rows)
	}
	if _, code := s.Claim(1, old); code != errcode.ERR_NO_WEEKLY_REWARD {
		t.Fatal(code)
	}
	late := attempt(s, 1, 100)
	clock.t = monday
	if _, code := s.ReportDamage(late); code != errcode.ERR_BOSS_PERIOD_CHANGED {
		t.Fatal(code)
	}
	s.Refresh()
	if w, rows := s.Rank(5); w != monday.Unix() || len(rows) != 0 {
		t.Fatal(w, rows)
	}
	if v := s.Info(1); v.Damage != 0 || v.Rank != 0 || v.Remaining != 3 || v.ClaimableWeekID != old {
		t.Fatal(v)
	}
	if _, code := s.ReportDamage(attempt(s, 51, 1000)); code != 0 {
		t.Fatal(code)
	}
	if _, code := s.Claim(51, old); code != errcode.ERR_NO_WEEKLY_REWARD {
		t.Fatal(code)
	}
	if _, code := s.Claim(1, monday.Unix()); code != errcode.ERR_NO_WEEKLY_REWARD {
		t.Fatal(code)
	}
	clock.t = monday.Add(36 * time.Hour)
	for _, tc := range []struct {
		first, last, diamond, frags int32
		title                       string
	}{
		{1, 1, 2000, 30, "梁山第一猛将"}, {2, 3, 1200, 15, "天罡战神"}, {4, 10, 800, 0, "聚义先锋"}, {11, 50, 400, 0, "梁山好汉"},
	} {
		for i := tc.first; i <= tc.last; i++ {
			p, code := s.Claim(int64(i), old)
			if code != 0 || p.WeekID != old || p.Rank != i || p.SettledAt != monday.Unix() || p.ExpireAt != monday.Add(7*24*time.Hour).Unix() || p.Tier.Title != tc.title {
				t.Fatal(i, p, code)
			}
			var diamond, frags int32
			for _, r := range p.Tier.Rewards {
				if r.Kind == "diamond" {
					diamond += r.Count
				}
				if r.Kind == "fragment" && r.ID == 301002 {
					frags += r.Count
				}
			}
			if diamond != tc.diamond || frags != tc.frags {
				t.Fatal(i, diamond, frags)
			}
			p.Tier.Rewards[0].Count = 0
			s.Refresh()
			if _, code := s.Claim(int64(i), 0); code != errcode.ERR_ALREADY_CLAIMED {
				t.Fatal(i, code)
			}
		}
	}
	if v := s.Info(1); v.ClaimableWeekID != 0 {
		t.Fatal(v)
	}
	clock.t = monday.Add(7 * 24 * time.Hour)
	if p, code := s.Claim(51, 0); code != 0 || p.Rank != 1 || p.WeekID != monday.Unix() {
		t.Fatal(p, code)
	}
}

func TestConcurrentReplayAndClaim(t *testing.T) {
	s, clock := fixture(t)
	once := func(do func() errcode.Code, reject errcode.Code) {
		t.Helper()
		var wg sync.WaitGroup
		codes := make(chan errcode.Code, 32)
		for i := 0; i < 32; i++ {
			wg.Add(1)
			go func() { defer wg.Done(); codes <- do() }()
		}
		wg.Wait()
		close(codes)
		wins := 0
		for code := range codes {
			if code == 0 {
				wins++
			} else if code != reject {
				t.Fatal(code)
			}
		}
		if wins != 1 {
			t.Fatal(wins)
		}
	}
	q := attempt(s, 1, 123)
	once(func() errcode.Code { _, code := s.ReportDamage(q); return code }, errcode.ERR_BOSS_PERIOD_CHANGED)
	if v := s.Info(1); v.Damage != 123 || v.Remaining != 2 {
		t.Fatal(v)
	}
	clock.t = clock.t.Add(time.Second)
	once(func() errcode.Code { s.Refresh(); _, code := s.Claim(1, q.WeekID); return code }, errcode.ERR_ALREADY_CLAIMED)
}

func TestMidnightAndSkippedWeeks(t *testing.T) {
	s, clock := fixture(t)
	clock.t = clock.t.Add(24 * time.Hour)
	for _, d := range []int64{-1, 10000001} {
		if _, code := s.ReportDamage(attempt(s, 8, d)); code != errcode.ERR_INVALID_ARGUMENT {
			t.Fatal(code)
		}
	}
	for i := 0; i < 3; i++ {
		if _, code := s.ReportDamage(attempt(s, 8, 50)); code != 0 {
			t.Fatal(code)
		}
	}
	stale := attempt(s, 8, 77)
	if _, code := s.ReportDamage(stale); code != errcode.ERR_DAILY_LIMIT_REACHED {
		t.Fatal(code)
	}
	clock.t = clock.t.Add(time.Second)
	if _, code := s.ReportDamage(stale); code != errcode.ERR_BOSS_PERIOD_CHANGED {
		t.Fatal(code)
	}
	if v := s.Info(8); v.Remaining != 3 || v.Damage != 150 || v.WeekID != stale.WeekID {
		t.Fatal(v)
	}
	if v, code := s.ReportDamage(attempt(s, 8, 80)); code != 0 || v.Damage != 230 {
		t.Fatal(v, code)
	}
	clock.t = clock.t.AddDate(0, 0, 15)
	if _, code := s.Claim(8, 0); code != errcode.ERR_NO_WEEKLY_REWARD {
		t.Fatal(code)
	}
	if v := s.Info(8); v.Damage != 0 || v.Remaining != 3 {
		t.Fatal(v)
	}
}
func TestScheduledSettlementWithoutTraffic(t *testing.T) {
	s, clock := fixture(t)
	q := attempt(s, 42, 500)
	if _, code := s.ReportDamage(q); code != 0 {
		t.Fatal(code)
	}
	if clock.alarm == nil || !clock.deadline.Equal(clock.t.Add(time.Second)) {
		t.Fatal("no Monday alarm", clock.deadline)
	}
	trigger := clock.alarm
	// No queries arrive. A delayed callback must still settle at the exact boundary.
	clock.t = clock.deadline.Add(2 * time.Hour)
	trigger()
	if len(s.scores) != 0 || len(s.previous) != 1 || clock.alarm != nil {
		t.Fatal("automatic rollover failed")
	}
	p, code := s.Claim(42, q.WeekID)
	if code != 0 || p.SettledAt != clock.deadline.Unix() {
		t.Fatal(code, p)
	}
	trigger()
	if _, code = s.Claim(42, q.WeekID); code != errcode.ERR_ALREADY_CLAIMED {
		t.Fatal("replayed settlement", code)
	}
}
