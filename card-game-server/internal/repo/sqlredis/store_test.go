package sqlredis

import (
	"card-game-server/internal/game/attr"
	"card-game-server/pkg/config"
	"card-game-server/pkg/pb"
	"context"
	"database/sql/driver"
	"encoding/json"
	"errors"
	"strings"
	"testing"

	"card-game-server/internal/repo"
	"github.com/DATA-DOG/go-sqlmock"
	"github.com/alicebob/miniredis/v2"
)

func TestRedisOffline(t *testing.T) {
	s := miniredis.RunT(t)
	checkRedis(t, s.Addr(), "")
}

func TestSaveTransaction(t *testing.T) {
	db, mock, err := sqlmock.New()
	check(t, err)
	defer db.Close()
	s := &MySQL{db}
	ctx := context.Background()
	p := &repo.PlayerState{UID: 42, Version: 2, Gold: 5}
	p.Record("test", "gold", 5, 5)
	update := "UPDATE players SET .*version=version\\+1 WHERE uid=\\? AND version=\\?"
	mock.ExpectBegin()
	mock.ExpectExec(update).WillReturnResult(sqlmock.NewResult(0, 0))
	mock.ExpectRollback()
	if err = s.Save(ctx, p); !errors.Is(err, repo.ErrVersionConflict) || p.Version != 2 {
		t.Fatal(err, p.Version)
	}

	failure := errors.New("audit unavailable")
	mock.ExpectBegin()
	mock.ExpectExec(update).WillReturnResult(sqlmock.NewResult(0, 1))
	mock.ExpectExec("INSERT INTO asset_audit_logs").WillReturnError(failure)
	mock.ExpectRollback()
	if err = s.Save(ctx, p); !errors.Is(err, failure) || p.Version != 2 || len(p.Pending) != 1 {
		t.Fatal(err, p.Version)
	}

	mock.ExpectBegin()
	mock.ExpectExec(update).WillReturnResult(sqlmock.NewResult(0, 1))
	mock.ExpectExec("INSERT INTO asset_audit_logs").WillReturnResult(sqlmock.NewResult(1, 1))
	mock.ExpectCommit()
	check(t, s.Save(ctx, p))
	if p.Version != 3 {
		t.Fatal(p.Version)
	}
	check(t, mock.ExpectationsWereMet())
}

// Capture exactly what database/sql sends and return the columns in SELECT order.
type capture struct{ v *driver.Value }

func (c capture) Match(v driver.Value) bool { *c.v = v; return true }
func TestPlayerRoundTripOffline(t *testing.T) {
	cfg, err := config.Load("../../../configs")
	check(t, err)
	p := attr.NewPlayer(42, cfg)
	p.Tower = repo.TowerState{MaxFloor: 10, ReachedAt: 1234567890123456789, SweepDay: 100, Swept: true}
	p.Equips[1].Level = 1
	p.ArenaCoin, p.BossCoin = 1<<40, 1<<41
	p.Daily = repo.DailyState{Day: "2026-12-20", Activity: 20, Progress: map[int32]int32{1: 1}, Claimed: map[int32]bool{1: true}, Chests: map[int32]bool{20: true}}
	p.Mail = map[int64]repo.MailFlags{2: {Read: true, Claimed: true, Expires: 1234567}}
	p.Welcome = &pb.MailItem{MailId: 1, Title: "welcome", Attachments: []*pb.Reward{{Kind: "gold", Count: 1}}}
	p.Titles = map[int32]repo.Title{1: {Name: "测试", ExpireAt: 12345}}
	p.Pass = repo.PassState{Premium: true, Paid: map[int32]bool{2: true}}
	p.Cards[1] = repo.Subscription{Expires: 123}
	p.Pity[1] = 7
	p.Pending = nil
	db, mock, err := sqlmock.New()
	check(t, err)
	defer db.Close()
	s := &MySQL{db}
	ctx := context.Background()
	columns := strings.Split(fields+",version", ",")
	raw := make([]driver.Value, len(columns))
	matchers := make([]driver.Value, len(columns))
	for i := range matchers {
		matchers[i] = capture{&raw[i]}
	}
	mock.ExpectBegin()
	mock.ExpectExec("INSERT INTO players").WithArgs(matchers...).WillReturnResult(sqlmock.NewResult(1, 1))
	mock.ExpectCommit()
	check(t, s.Save(ctx, p))
	if raw[len(raw)-1] != p.UID {
		t.Fatal("missing uid")
	}
	raw[len(raw)-1] = int64(1)
	mock.ExpectQuery("SELECT .* FROM players").WithArgs(p.UID).WillReturnRows(sqlmock.NewRows(columns).AddRow(raw...))
	got, err := s.Load(ctx, p.UID)
	check(t, err)
	want, err := json.Marshal(p)
	check(t, err)
	actual, err := json.Marshal(got)
	check(t, err)
	if string(want) != string(actual) {
		t.Fatal("player persistence mismatch")
	}
	// A pre-M11 progress blob has no enhancement marker or tower state.
	raw[len(raw)-2] = []byte("{}")
	mock.ExpectQuery("SELECT .* FROM players").WithArgs(p.UID).WillReturnRows(sqlmock.NewRows(columns).AddRow(raw...))
	legacy, err := s.Load(ctx, p.UID)
	check(t, err)
	if legacy.Equips[1].Level != 0 || legacy.Tower.MaxFloor != 0 {
		t.Fatal("legacy progress", legacy.Tower)
	}
	check(t, mock.ExpectationsWereMet())
}
func TestMigrateCoins(t *testing.T) {
	db, mock, err := sqlmock.New()
	check(t, err)
	defer db.Close()
	for _, existing := range []int{0, 1} {
		for _, name := range []string{"arena_coin", "boss_coin"} {
			mock.ExpectQuery("SELECT COUNT.*information_schema.columns").WithArgs(name).WillReturnRows(sqlmock.NewRows([]string{"n"}).AddRow(existing))
			if existing == 0 {
				mock.ExpectExec("ALTER TABLE players ADD COLUMN " + name + " BIGINT NOT NULL DEFAULT 0").WillReturnResult(sqlmock.NewResult(0, 0))
			}
		}
		check(t, migrateCoins(context.Background(), db))
	}
	check(t, mock.ExpectationsWereMet())
}
func TestTowerRankOutsideLimit(t *testing.T) {
	db, mock, err := sqlmock.New()
	check(t, err)
	defer db.Close()
	mock.ExpectQuery("WITH clears").WithArgs(1, 42).WillReturnRows(sqlmock.NewRows([]string{"uid", "nickname", "height", "place_no"}).AddRow(9, "first", 15, 1).AddRow(42, "me", 5, 4))
	entries, mine, err := (&MySQL{db}).TowerRank(context.Background(), 42, 1)
	check(t, err)
	if len(entries) != 1 || entries[0].Score != 15 || mine != 4 {
		t.Fatal(entries, mine)
	}
	check(t, mock.ExpectationsWereMet())
}
