package sqlredis

import (
	"card-game-server/internal/repo"
	"card-game-server/pkg/pb"
	"context"
	"errors"
	"github.com/redis/go-redis/v9"
	"google.golang.org/protobuf/proto"
	"strconv"
	"time"
)

func (s *Redis) mailKey(id int64) string { return s.prefix + "mail:to:" + strconv.FormatInt(id, 10) }
func (s *Redis) Deliver(ctx context.Context, id int64, m *pb.MailItem) (int64, error) {
	n, err := s.client.Incr(ctx, s.prefix+"mail:sequence").Result()
	if err != nil {
		return 0, err
	}
	v := proto.Clone(m).(*pb.MailItem)
	v.MailId = n + 1
	raw, err := proto.Marshal(v)
	if err != nil {
		return 0, err
	}
	k := s.mailKey(id)
	_, err = s.client.TxPipelined(ctx, func(p redis.Pipeliner) error {
		p.ZRemRangeByScore(ctx, k, "-inf", strconv.FormatInt(v.CreatedAt, 10))
		p.ZAdd(ctx, k, redis.Z{Member: raw, Score: float64(v.ExpireAt)})
		p.Expire(ctx, k, repo.RetentionSeconds*time.Second)
		return nil
	})
	return v.MailId, err
}
func (s *Redis) Inbox(ctx context.Context, id, now int64) ([]*pb.MailItem, error) {
	var out []*pb.MailItem
	for _, target := range []int64{0, id} {
		vs, err := s.client.ZRangeByScore(ctx, s.mailKey(target), &redis.ZRangeBy{Min: "(" + strconv.FormatInt(now, 10), Max: "+inf"}).Result()
		if err != nil {
			return nil, err
		}
		for _, raw := range vs {
			v := new(pb.MailItem)
			if err := proto.Unmarshal([]byte(raw), v); err != nil {
				return nil, err
			}
			out = append(out, v)
		}
	}
	return out, nil
}

var archive = redis.NewScript(`
redis.call('SET',KEYS[2],ARGV[1],'EX',ARGV[2])
redis.call('RPUSH',KEYS[1],KEYS[2])
while redis.call('LLEN',KEYS[1])>tonumber(ARGV[3]) do
 redis.call('DEL',redis.call('LPOP',KEYS[1]))
end
redis.call('EXPIRE',KEYS[1],ARGV[2])
return 1`)

func (s *Redis) SaveReplay(ctx context.Context, v *pb.ReplayGetResp, _ int64) error {
	raw, err := proto.MarshalOptions{Deterministic: true}.Marshal(v)
	if err != nil {
		return err
	}
	return archive.Run(ctx, s.client, []string{s.prefix + "replays", s.prefix + "replay:" + v.ReplayId}, raw, repo.RetentionSeconds, repo.ReplayLimit).Err()
}
func (s *Redis) Replay(ctx context.Context, id string, _ int64) (*pb.ReplayGetResp, error) {
	b, err := s.client.Get(ctx, s.prefix+"replay:"+id).Bytes()
	if errors.Is(err, redis.Nil) {
		return nil, repo.ErrNotFound
	}
	if err != nil {
		return nil, err
	}
	v := new(pb.ReplayGetResp)
	if err = proto.Unmarshal(b, v); err != nil {
		return nil, err
	}
	return v, nil
}
