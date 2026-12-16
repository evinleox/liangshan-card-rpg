package sqlredis

import (
	"context"
	"errors"
	"sort"
	"strconv"

	"card-game-server/internal/repo"
	"card-game-server/pkg/pb"
	"github.com/redis/go-redis/v9"
	"google.golang.org/protobuf/proto"
)

var _ repo.ArenaRepo = (*Redis)(nil)
var _ repo.RankedSnapshots = (*Redis)(nil)

func (s *Redis) rankKey() string { return s.prefix + "cross:pvp:rank" }
func (s *Redis) snapKey(uid int64) string {
	return s.prefix + "cross:pvp:snap:" + strconv.FormatInt(uid, 10)
}

// A defense update must not reset an independently committed score.
// For tied scores compare decimal UID strings by length first (no Lua float conversion).
var publish = redis.NewScript(`
redis.call('SET',KEYS[2],ARGV[3])
if ARGV[4]=='0' then
 redis.call('ZADD',KEYS[1],'NX',ARGV[2],ARGV[1])
 return 0
end
redis.call('ZADD',KEYS[1],ARGV[2],ARGV[1])
local rank=1+redis.call('ZCOUNT',KEYS[1],'('..ARGV[2],'+inf')
for _,id in ipairs(redis.call('ZRANGEBYSCORE',KEYS[1],ARGV[2],ARGV[2])) do
 if #id<#ARGV[1] or (#id==#ARGV[1] and id<ARGV[1]) then rank=rank+1 end
end
return rank`)

func (s *Redis) publish(ctx context.Context, p *pb.PvpSnapshot, ranked bool) (int32, error) {
	if p.GetPlayer().GetUid() <= 0 {
		return 0, errors.New("invalid defense")
	}
	b, err := proto.Marshal(p)
	if err != nil {
		return 0, err
	}
	id := p.Player.Uid
	n, err := publish.Run(ctx, s.client, []string{s.rankKey(), s.snapKey(id)}, id, p.Player.Score, b, ranked).Int()
	return int32(n), err
}
func (s *Redis) SaveSnapshot(ctx context.Context, p *pb.PvpSnapshot) error {
	_, err := s.publish(ctx, p, false)
	return err
}
func (s *Redis) SaveRankedSnapshot(ctx context.Context, p *pb.PvpSnapshot) (int32, error) {
	return s.publish(ctx, p, true)
}
func (s *Redis) UpdateScore(ctx context.Context, id, score int64) error {
	return s.client.ZAdd(ctx, s.rankKey(), redis.Z{Score: float64(score), Member: id}).Err()
}
func (s *Redis) GetSnapshot(ctx context.Context, id int64) (*pb.PvpSnapshot, error) {
	pipe := s.client.TxPipeline()
	b := pipe.Get(ctx, s.snapKey(id))
	score := pipe.ZScore(ctx, s.rankKey(), strconv.FormatInt(id, 10))
	if _, err := pipe.Exec(ctx); err != nil {
		if errors.Is(err, redis.Nil) {
			return nil, repo.ErrNotFound
		}
		return nil, err
	}
	p := new(pb.PvpSnapshot)
	if err := proto.Unmarshal([]byte(b.Val()), p); err != nil {
		return nil, err
	}
	if p.GetPlayer().GetUid() != id {
		return nil, errors.New("invalid snapshot")
	}
	p.Player.Score = int64(score.Val())
	return p, nil
}

// Include the full boundary tie group before applying the numeric UID tie-break.
var candidates = redis.NewScript(`
local k,n=KEYS[1],tonumber(ARGV[1])
local lo,hi='-inf','+inf'
local lower=redis.call('ZREVRANGEBYSCORE',k,ARGV[2],'-inf','WITHSCORES','LIMIT',0,n)
if #lower==n*2 then lo=lower[#lower] end
if ARGV[2]~='+inf' then
 local upper=redis.call('ZRANGEBYSCORE',k,'('..ARGV[2],'+inf','WITHSCORES','LIMIT',0,n)
 if #upper==n*2 then hi=upper[#upper] end
end
return redis.call('ZRANGEBYSCORE',k,lo,hi,'WITHSCORES')`)

func (s *Redis) list(ctx context.Context, self, score int64, n int) ([]*pb.PvpSnapshot, error) {
	if n <= 0 {
		return nil, nil
	}
	pivot := "+inf"
	if self != 0 {
		pivot = strconv.FormatInt(score, 10)
	}
	pairs, err := candidates.Run(ctx, s.client, []string{s.rankKey()}, n+1, pivot).StringSlice()
	if err != nil {
		return nil, err
	}
	type row struct{ id, score int64 }
	var rows []row
	for i := 0; i < len(pairs); i += 2 {
		id, e := strconv.ParseInt(pairs[i], 10, 64)
		if e != nil {
			return nil, e
		}
		v, e := strconv.ParseInt(pairs[i+1], 10, 64)
		if e != nil {
			return nil, e
		}
		if id != self {
			rows = append(rows, row{id, v})
		}
	}
	distance := func(v int64) int64 {
		if self == 0 {
			return -v
		}
		return max(v-score, score-v)
	}
	sort.Slice(rows, func(i, j int) bool {
		a, b := distance(rows[i].score), distance(rows[j].score)
		if a == b {
			return rows[i].id < rows[j].id
		}
		return a < b
	})
	var out []*pb.PvpSnapshot
	for len(rows) > 0 && len(out) < n {
		batch := rows[:min(n-len(out), len(rows))]
		keys := make([]string, len(batch))
		for i, r := range batch {
			keys[i] = s.snapKey(r.id)
		}
		vals, err := s.client.MGet(ctx, keys...).Result()
		if err != nil {
			return nil, err
		}
		for i, r := range batch {
			p := &pb.PvpSnapshot{Player: &pb.RankEntry{Uid: r.id}}
			if vals[i] != nil {
				if err = proto.Unmarshal([]byte(vals[i].(string)), p); err != nil {
					return nil, err
				}
				if p.GetPlayer().GetUid() != r.id {
					return nil, errors.New("invalid arena snapshot")
				}
			} else if self != 0 {
				continue
			}
			p.Player.Score = r.score
			out = append(out, p)
		}
		rows = rows[len(batch):]
	}
	return out, nil
}
func (s *Redis) GetTopRank(ctx context.Context, n int) ([]*pb.RankEntry, error) {
	rows, err := s.list(ctx, 0, 0, n)
	if err != nil {
		return nil, err
	}
	out := make([]*pb.RankEntry, len(rows))
	for i, p := range rows {
		out[i] = p.Player
		out[i].Rank = int32(i + 1)
	}
	return out, nil
}
func (s *Redis) MatchOpponents(ctx context.Context, id, score int64, n int) ([]*pb.PvpSnapshot, error) {
	return s.list(ctx, id, score, n)
}
