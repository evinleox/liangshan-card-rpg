package node

import (
	"context"
	"net/http"

	"card-game-server/internal/cross"
	"card-game-server/internal/repo"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
)

type arena interface {
	repo.ArenaRepo
	repo.RankedSnapshots
}
type match struct {
	UID, Score int64
	Limit      int
}
type reportResult struct {
	Status cross.Status
	Code   errcode.Code
}
type ranking struct {
	Week int64
	Rows []cross.Entry
}
type claim struct{ UID, Week int64 }
type claimResult struct {
	Prize cross.Prize
	Code  errcode.Code
}

func bindCross(m *http.ServeMux, a arena, b *cross.Service) {
	bind(m, "save", func(ctx context.Context, p *pb.PvpSnapshot) (empty, error) { return empty{}, a.SaveSnapshot(ctx, p) })
	bind(m, "commit", a.SaveRankedSnapshot)
	bind(m, "snapshot", a.GetSnapshot)
	bind(m, "score", func(ctx context.Context, q match) (empty, error) { return empty{}, a.UpdateScore(ctx, q.UID, q.Score) })
	bind(m, "top", a.GetTopRank)
	bind(m, "match", func(ctx context.Context, q match) ([]*pb.PvpSnapshot, error) {
		return a.MatchOpponents(ctx, q.UID, q.Score, q.Limit)
	})
	bind(m, "info", func(_ context.Context, id int64) (cross.Status, error) { return b.Info(id), nil })
	bind(m, "damage", func(_ context.Context, r cross.Report) (reportResult, error) {
		v, code := b.ReportDamage(r)
		return reportResult{v, code}, nil
	})
	bind(m, "rank", func(_ context.Context, n int32) (ranking, error) {
		week, rows := b.Rank(n)
		return ranking{week, rows}, nil
	})
	bind(m, "preview-prize", func(_ context.Context, q claim) (claimResult, error) {
		v, code := b.PreviewPrize(q.UID, q.Week)
		return claimResult{v, code}, nil
	})
	bind(m, "claim", func(_ context.Context, q claim) (claimResult, error) {
		v, code := b.Claim(q.UID, q.Week)
		return claimResult{v, code}, nil
	})
}

func (p peer) SaveSnapshot(ctx context.Context, v *pb.PvpSnapshot) error {
	return p.call(ctx, "save", v, &empty{})
}
func (p peer) SaveRankedSnapshot(ctx context.Context, v *pb.PvpSnapshot) (int32, error) {
	var n int32
	err := p.call(ctx, "commit", v, &n)
	return n, err
}
func (p peer) GetSnapshot(ctx context.Context, id int64) (*pb.PvpSnapshot, error) {
	v := new(pb.PvpSnapshot)
	if err := p.call(ctx, "snapshot", id, v); err != nil {
		return nil, err
	}
	return v, nil
}
func (p peer) UpdateScore(ctx context.Context, id, score int64) error {
	return p.call(ctx, "score", match{id, score, 0}, &empty{})
}
func (p peer) GetTopRank(ctx context.Context, n int) ([]*pb.RankEntry, error) {
	var rows []*pb.RankEntry
	err := p.call(ctx, "top", n, &rows)
	return rows, err
}
func (p peer) MatchOpponents(ctx context.Context, id, score int64, n int) ([]*pb.PvpSnapshot, error) {
	var rows []*pb.PvpSnapshot
	err := p.call(ctx, "match", match{id, score, n}, &rows)
	return rows, err
}
func (p peer) Info(id int64) cross.Status {
	var v cross.Status
	if p.call(context.Background(), "info", id, &v) != nil {
		return cross.Status{}
	}
	return v
}
func (p peer) ReportDamage(r cross.Report) (cross.Status, errcode.Code) {
	var v reportResult
	if p.call(context.Background(), "damage", r, &v) != nil {
		return cross.Status{}, errcode.ERR_SERVER_BUSY
	}
	return v.Status, v.Code
}
func (p peer) Rank(n int32) (int64, []cross.Entry) {
	var v ranking
	if p.call(context.Background(), "rank", n, &v) != nil {
		return 0, nil
	}
	return v.Week, v.Rows
}
func (p peer) PreviewPrize(id, week int64) (cross.Prize, errcode.Code) {
	return p.prize("preview-prize", id, week)
}
func (p peer) Claim(id, week int64) (cross.Prize, errcode.Code) {
	return p.prize("claim", id, week)
}
func (p peer) prize(path string, id, week int64) (cross.Prize, errcode.Code) {
	var v claimResult
	if p.call(context.Background(), path, claim{id, week}, &v) != nil {
		return cross.Prize{}, errcode.ERR_SERVER_BUSY
	}
	return v.Prize, v.Code
}
