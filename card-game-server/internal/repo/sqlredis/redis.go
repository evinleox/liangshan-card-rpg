package sqlredis

import (
	"context"
	"errors"
	"strconv"
	"time"

	"github.com/redis/go-redis/v9"
)

type Redis struct {
	client *redis.Client
	prefix string
}

func OpenRedis(ctx context.Context, addr, password, prefix string) (*Redis, error) {
	if addr == "" {
		return nil, errors.New("REDIS_ADDR required")
	}
	r := redis.NewClient(&redis.Options{Addr: addr, Password: password, ContextTimeoutEnabled: true, MaxRetries: -1})
	if err := r.Ping(ctx).Err(); err != nil {
		r.Close()
		return nil, errors.New("Redis connection failed")
	}
	return &Redis{r, prefix}, nil
}
func (s *Redis) Close() error { return s.client.Close() }
func (s *Redis) PutToken(ctx context.Context, uid int64, token string, ttl time.Duration) error {
	if ttl <= 0 || token == "" || uid <= 0 {
		return errors.New("invalid ticket")
	}
	return s.client.Set(ctx, s.prefix+"login:token:"+token, uid, ttl).Err()
}

var consume = redis.NewScript(`
if redis.call('GET',KEYS[1]) == ARGV[1] then return redis.call('DEL',KEYS[1]) end
return 0`)

func (s *Redis) ConsumeToken(ctx context.Context, uid int64, token string) (bool, error) {
	n, err := consume.Run(ctx, s.client, []string{s.prefix + "login:token:" + token}, uid).Int()
	return n == 1, err
}
func (s *Redis) SetFeature(ctx context.Context, name string, enabled bool) error {
	return s.client.HSet(ctx, s.prefix+"game:features", name, enabled).Err()
}
func (s *Redis) Features(ctx context.Context) (map[string]bool, error) {
	values, err := s.client.HGetAll(ctx, s.prefix+"game:features").Result()
	if err != nil {
		return nil, err
	}
	out := map[string]bool{}
	for k, v := range values {
		enabled, err := strconv.ParseBool(v)
		if err != nil {
			return nil, err
		}
		out[k] = enabled
	}
	return out, nil
}
