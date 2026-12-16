package memory

import (
	"context"
	"sync"
	"testing"

	"card-game-server/internal/repo"
	"card-game-server/pkg/pb"
)

func TestIsolationAndRank(t *testing.T) {
	ctx := context.Background()
	db := New()
	first, err := db.GetOrCreate(ctx, "player", "hash")
	again, _ := db.GetOrCreate(ctx, "player", "hash")
	if err != nil || first != again {
		t.Fatal(first, again, err)
	}
	if _, err := db.GetOrCreate(ctx, "player", "other"); err != repo.ErrPassword {
		t.Fatal(err)
	}
	for id := int64(1); id <= 4; id++ {
		p := &pb.PvpSnapshot{Player: &pb.RankEntry{Uid: id, Score: id * 10}}
		if err := db.SaveSnapshot(ctx, p); err != nil {
			t.Fatal(err)
		}
		p.Player.Score = -100
	}
	if err := db.UpdateScore(ctx, 1, 40); err != nil {
		t.Fatal(err)
	}
	top, err := db.GetTopRank(ctx, 2)
	if err != nil || len(top) != 2 || top[0].Uid != 1 || top[1].Uid != 4 || top[1].Rank != 2 {
		t.Fatal(top, err)
	}
	opp, err := db.MatchOpponents(ctx, 4, 40, 2)
	if err != nil || len(opp) != 2 || opp[0].Player.Uid != 1 || opp[1].Player.Uid != 3 {
		t.Fatal(opp, err)
	}
	opp[0].Player.Score = 0
	snap, err := db.GetSnapshot(ctx, 1)
	if err != nil || snap.Player.Score != 40 {
		t.Fatal(snap, err)
	}
}
func TestConcurrentRankCommit(t *testing.T) {
	db := New()
	var wg sync.WaitGroup
	for i := int64(1); i <= 20; i++ {
		wg.Add(1)
		go func(uid int64) {
			defer wg.Done()
			_, err := db.SaveRankedSnapshot(context.Background(), &pb.PvpSnapshot{Player: &pb.RankEntry{Uid: uid, Score: uid}})
			if err != nil {
				t.Error(err)
			}
		}(i)
	}
	wg.Wait()
	v := &pb.PvpSnapshot{Player: &pb.RankEntry{Uid: 21, Score: 10}}
	rank, err := db.SaveRankedSnapshot(context.Background(), v)
	if err != nil || rank != 12 {
		t.Fatal(rank, err)
	}
	rows, _ := db.GetTopRank(context.Background(), 21)
	if rows[rank-1].Uid != 21 {
		t.Fatal(rows)
	}
}
