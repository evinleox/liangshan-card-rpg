package sqlredis

import (
	"card-game-server/internal/repo"
	"card-game-server/pkg/pb"
	"context"
	"errors"
	"github.com/alicebob/miniredis/v2"
	"strconv"
	"testing"
	"time"
)

func TestRedisSocial(t *testing.T) {
	ctx := context.Background()
	server := miniredis.RunT(t)
	db, err := OpenRedis(ctx, server.Addr(), "", "social:")
	check(t, err)
	defer db.Close()
	for _, uid := range []int64{0, 42, 7} {
		id, e := db.Deliver(ctx, uid, &pb.MailItem{Title: "礼", CreatedAt: 100, ExpireAt: 100 + repo.RetentionSeconds})
		check(t, e)
		if id <= 1 {
			t.Fatal(id)
		}
	}
	items, err := db.Inbox(ctx, 42, 100)
	check(t, err)
	if len(items) != 2 {
		t.Fatal(items)
	}
	for i := 0; i <= 200; i++ {
		check(t, db.SaveReplay(ctx, &pb.ReplayGetResp{ReplayId: strconv.Itoa(i), Report: &pb.BattleReport{Seed: int64(i)}}, 100))
	}
	if _, e := db.Replay(ctx, "0", 100); !errors.Is(e, repo.ErrNotFound) {
		t.Fatal(e)
	}
	if v, e := db.Replay(ctx, "1", 100); e != nil || v.Report.Seed != 1 {
		t.Fatal(v, e)
	}
	server.FastForward(7 * 24 * time.Hour)
	if _, e := db.Replay(ctx, "200", 100); !errors.Is(e, repo.ErrNotFound) {
		t.Fatal(e)
	}
	items, err = db.Inbox(ctx, 42, 100)
	check(t, err)
	if len(items) != 0 {
		t.Fatal(items)
	}
}
