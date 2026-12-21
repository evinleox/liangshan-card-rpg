package sqlredis

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"card-game-server/internal/cross"
	"card-game-server/internal/game/attr"
	"card-game-server/internal/repo"
	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
)

func check(t *testing.T, err error) {
	t.Helper()
	if err != nil {
		t.Fatal(err)
	}
}

func TestMySQLIntegration(t *testing.T) {
	dsn := os.Getenv("MYSQL_DSN")
	if dsn == "" {
		t.Skip("MYSQL_DSN not set")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	s, err := OpenMySQL(ctx, dsn)
	check(t, err)
	defer s.Close()
	name := fmt.Sprintf("m7_%d", time.Now().UnixNano())
	uid, err := s.GetOrCreate(ctx, name, "test-hash")
	check(t, err)
	defer func() {
		for _, table := range []string{"asset_audit_logs", "players", "accounts"} {
			if _, e := s.db.ExecContext(ctx, "DELETE FROM "+table+" WHERE uid=?", uid); e != nil {
				t.Error(e)
			}
		}
	}()
	got, err := s.GetOrCreate(ctx, name, "test-hash")
	check(t, err)
	if got != uid || got == 0 {
		t.Fatal("unstable account")
	}
	if _, err = s.GetOrCreate(ctx, name, "different"); !errors.Is(err, repo.ErrPassword) {
		t.Fatal("wrong password", err)
	}
	if _, err = s.Load(ctx, uid); !errors.Is(err, repo.ErrNotFound) {
		t.Fatal("unexpected player", err)
	}
	cfg, err := config.Load("../../../configs")
	check(t, err)
	p := attr.NewPlayer(uid, cfg)
	p.Tower = repo.TowerState{MaxFloor: 1, ReachedAt: time.Now().UnixNano()}
	p.ArenaCoin, p.BossCoin = 1<<40, 1<<41
	p.Nickname = "测试"
	p.Pass = repo.PassState{SeasonID: 1, Free: map[int32]bool{1: true}}
	p.Titles = map[int32]repo.Title{42: {Name: "测试", ExpireAt: 1234}}
	p.EquippedTitleID = 42
	p.LastBossClaimWeek = 100
	p.Purchases[2] = repo.Purchase{Day: 1, Count: 2}
	p.Cards[3] = repo.Subscription{Expires: 5}
	p.Pity[1] = 7
	first := p.Clone()
	check(t, s.Save(ctx, p))
	_, rank, err := s.TowerRank(ctx, uid, 0)
	check(t, err)
	if rank < 1 {
		t.Fatal("missing saved tower progress")
	}
	if p.Version != 1 {
		t.Fatal(p.Version)
	}
	if err = s.Save(ctx, first); !errors.Is(err, repo.ErrVersionConflict) {
		t.Fatal("duplicate insert", err)
	}
	logs := len(p.Pending)
	p.Pending = nil
	loaded, err := s.Load(ctx, uid)
	check(t, err)
	want, err := json.Marshal(p)
	check(t, err)
	actual, err := json.Marshal(loaded)
	check(t, err)
	if string(want) != string(actual) {
		t.Fatal("player round trip mismatch")
	}
	loaded.Gold++
	loaded.ArenaCoin++
	loaded.BossCoin--
	loaded.Record("test", "gold", 1, loaded.Gold)
	check(t, s.Save(ctx, loaded))
	if loaded.Version != 2 {
		t.Fatal("version not advanced")
	}
	if err = s.Save(ctx, p); !errors.Is(err, repo.ErrVersionConflict) {
		t.Fatal("stale write", err)
	}
	loaded.Pending = append(loaded.Pending, repo.Audit{UID: uid + 1})
	loaded.Gold++
	if err = s.Save(ctx, loaded); err == nil {
		t.Fatal("expected rollback")
	}
	current, err := s.Load(ctx, uid)
	check(t, err)
	var count int
	check(t, s.db.QueryRowContext(ctx, "SELECT COUNT(*) FROM asset_audit_logs WHERE uid=?", uid).Scan(&count))
	if count != logs+1 || current.Gold != p.Gold+1 || current.ArenaCoin != p.ArenaCoin+1 || current.BossCoin != p.BossCoin-1 || current.Version != 2 || loaded.Version != 2 {
		t.Fatal("partial transaction", count, current.Version)
	}
}

type clock struct{ time.Time }

func (c *clock) Now() time.Time { return c.Time }
func TestRedisIntegration(t *testing.T) {
	addr := os.Getenv("REDIS_ADDR")
	if addr == "" {
		t.Skip("REDIS_ADDR not set")
	}
	checkRedis(t, addr, os.Getenv("REDIS_PASSWORD"))
}
func checkRedis(t *testing.T, addr, password string) {
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	prefix := fmt.Sprintf("m7:test:%d:", time.Now().UnixNano())
	s, err := OpenRedis(ctx, addr, password, prefix)
	check(t, err)
	defer s.Close()
	defer func() {
		it := s.client.Scan(ctx, 0, prefix+"*", 100).Iterator()
		var keys []string
		for it.Next(ctx) {
			keys = append(keys, it.Val())
		}
		if it.Err() != nil {
			t.Error(it.Err())
		}
		if len(keys) > 0 {
			if err := s.client.Del(ctx, keys...).Err(); err != nil {
				t.Error(err)
			}
		}
	}()
	check(t, s.PutToken(ctx, 42, "once", 5*time.Minute))
	if ttl := s.client.TTL(ctx, prefix+"login:token:once").Val(); ttl <= 0 || ttl > 5*time.Minute {
		t.Fatal(ttl)
	}
	if ok, e := s.ConsumeToken(ctx, 41, "once"); ok || e != nil {
		t.Fatal("wrong owner", e)
	}
	var wins atomic.Int32
	var wg sync.WaitGroup
	for i := 0; i < 16; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			ok, e := s.ConsumeToken(ctx, 42, "once")
			if e != nil {
				t.Error(e)
			}
			if ok {
				wins.Add(1)
			}
		}()
	}
	wg.Wait()
	if wins.Load() != 1 {
		t.Fatal(wins.Load())
	}
	check(t, s.SetFeature(ctx, "shop", false))
	f, err := s.Features(ctx)
	check(t, err)
	if on, ok := f["shop"]; !ok || on {
		t.Fatal(f)
	}
	for _, id := range []int64{2, 10, 3} {
		p := &pb.PvpSnapshot{Player: &pb.RankEntry{Uid: id, Score: 100}, Defense: &pb.FormationSnap{}}
		check(t, s.SaveSnapshot(ctx, p))
		rank, err := s.SaveRankedSnapshot(ctx, p)
		check(t, err)
		if id == 10 && rank != 2 {
			t.Fatal(rank)
		}
	}
	check(t, s.UpdateScore(ctx, 10, 101))
	check(t, s.SaveSnapshot(ctx, &pb.PvpSnapshot{Player: &pb.RankEntry{Uid: 10, Score: 1}}))
	snap, err := s.GetSnapshot(ctx, 10)
	check(t, err)
	if snap.Player.Score != 101 {
		t.Fatal(snap)
	}
	rows, err := s.GetTopRank(ctx, 2)
	check(t, err)
	if len(rows) != 2 || rows[0].Uid != 10 || rows[1].Uid != 2 {
		t.Fatal(rows)
	}
	opponents, err := s.MatchOpponents(ctx, 2, 100, 2)
	check(t, err)
	if len(opponents) != 2 || opponents[0].Player.Uid != 3 {
		t.Fatal(opponents)
	}
	cfg, err := config.Load("../../../configs")
	check(t, err)
	now := &clock{time.Date(2026, 12, 20, 15, 59, 59, 0, time.UTC)}
	open := func() *cross.Service { b, e := cross.NewPersistent(cfg, now, s); check(t, e); return b }
	b := open()
	stale := open()
	v := b.Info(42)
	r := cross.Report{UID: 42, WeekID: v.WeekID, DayID: v.DayID, Attempt: 1, Damage: 100}
	if _, code := b.ReportDamage(r); code != errcode.OK {
		t.Fatal(code)
	}
	if _, code := stale.ReportDamage(r); code == errcode.OK {
		t.Fatal("stale cross writer")
	}
	if got := stale.Info(42); got.Damage != 100 {
		t.Fatal("failed to recover board", got)
	}
	b = open()
	if info := b.Info(42); info.Damage != 100 || info.Remaining != v.Remaining-1 {
		t.Fatal(info)
	}
	if _, code := b.ReportDamage(r); code == errcode.OK {
		t.Fatal("duplicate attempt")
	}
	now.Time = now.Add(time.Second)
	b = open()
	if info := b.Info(42); info.Damage != 0 || info.ClaimableWeekID != v.WeekID {
		t.Fatal(info)
	}
	if prize, code := open().Claim(42, v.WeekID); code != errcode.OK || prize.Rank != 1 {
		t.Fatal(code)
	}
	if _, code := open().Claim(42, v.WeekID); code != errcode.ERR_ALREADY_CLAIMED {
		t.Fatal(code)
	}
}
