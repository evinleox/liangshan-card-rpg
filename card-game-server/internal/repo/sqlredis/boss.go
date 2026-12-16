package sqlredis

import (
	"context"
	"encoding/json"
	"errors"
	"strconv"
	"time"

	"card-game-server/internal/cross"
	"card-game-server/internal/repo"
	"github.com/redis/go-redis/v9"
)

var _ cross.CrossBossRepo = (*Redis)(nil)

// The score ZSET and daily ticket snapshots share a revision with the awards.
func (s *Redis) LoadBoss() (cross.Board, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	k := s.prefix + "cross:boss:"
	pipe := s.client.TxPipeline()
	meta := pipe.HGetAll(ctx, k+"meta")
	scores := pipe.ZRangeWithScores(ctx, k+"rank", 0, -1)
	daily := pipe.HGetAll(ctx, k+"daily")
	awards := pipe.HGetAll(ctx, k+"awards")
	var b cross.Board
	if _, err := pipe.Exec(ctx); err != nil {
		return b, err
	}
	if len(meta.Val()) == 0 {
		return b, nil
	}
	var err error
	b.Week, err = strconv.ParseInt(meta.Val()["week"], 10, 64)
	if err != nil {
		return b, err
	}
	b.Revision, err = strconv.ParseInt(meta.Val()["revision"], 10, 64)
	if err != nil {
		return b, err
	}
	b.Scores = map[int64]cross.BossScore{}
	b.Previous = map[int64]cross.BossAward{}
	for _, z := range scores.Val() {
		key := z.Member.(string)
		id, e := strconv.ParseInt(key, 10, 64)
		if e != nil {
			return b, e
		}
		var row cross.BossScore
		if e = json.Unmarshal([]byte(daily.Val()[key]), &row); e != nil {
			return b, e
		}
		if row.Damage != int64(z.Score) {
			return b, errors.New("inconsistent boss rank")
		}
		b.Scores[id] = row
	}
	for key, v := range awards.Val() {
		id, e := strconv.ParseInt(key, 10, 64)
		if e != nil {
			return b, e
		}
		var a cross.BossAward
		if e = json.Unmarshal([]byte(v), &a); e != nil {
			return b, e
		}
		b.Previous[id] = a
	}
	return b, nil
}
func (s *Redis) SaveBoss(revision int64, c cross.Change) error {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	k := s.prefix + "cross:boss:"
	return s.client.Watch(ctx, func(tx *redis.Tx) error {
		v, err := tx.HGet(ctx, k+"meta", "revision").Int64()
		if err != nil && !errors.Is(err, redis.Nil) {
			return err
		}
		if revision != v {
			return repo.ErrVersionConflict
		}
		_, err = tx.TxPipelined(ctx, func(pipe redis.Pipeliner) error {
			pipe.HSet(ctx, k+"meta", "week", c.Week, "revision", v+1)
			put := func(key string, id int64, val any) error {
				raw, e := json.Marshal(val)
				if e != nil {
					return e
				}
				pipe.HSet(ctx, k+key, strconv.FormatInt(id, 10), raw)
				return nil
			}
			switch {
			case c.UID == 0:
				pipe.Del(ctx, k+"rank", k+"daily", k+"awards")
				for id, a := range c.Settlement {
					if e := put("awards", id, a); e != nil {
						return e
					}
				}
				return nil
			case c.Score != nil:
				pipe.ZAdd(ctx, k+"rank", redis.Z{Member: c.UID, Score: float64(c.Score.Damage)})
				return put("daily", c.UID, c.Score)
			case c.Award != nil:
				return put("awards", c.UID, c.Award)
			default:
				return errors.New("invalid boss mutation")
			}
		})
		return err
	}, k+"meta")
}
