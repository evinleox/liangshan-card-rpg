// Package sqlredis implements the durable repositories for the standalone nodes.
package sqlredis

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"time"

	"card-game-server/internal/repo"
	"card-game-server/pkg/pb"
	_ "github.com/go-mysql-org/go-mysql/driver"
	"github.com/go-mysql-org/go-mysql/mysql"
)

type MySQL struct{ db *sql.DB }

var _ repo.PlayerRepo = (*MySQL)(nil)
var _ repo.AccountRepo = (*MySQL)(nil)

func OpenMySQL(ctx context.Context, dsn string) (*MySQL, error) {
	if dsn == "" {
		return nil, errors.New("MYSQL_DSN required")
	}
	db, err := sql.Open("mysql", dsn)
	if err != nil {
		return nil, errors.New("invalid MYSQL_DSN")
	}
	db.SetConnMaxLifetime(3 * time.Minute)
	db.SetMaxOpenConns(32)
	db.SetMaxIdleConns(8)
	if err = db.PingContext(ctx); err != nil {
		db.Close()
		return nil, errors.New("MySQL connection failed")
	}
	if err = migrateCoins(ctx, db); err != nil {
		db.Close()
		return nil, err
	}
	return &MySQL{db}, nil
}
func (s *MySQL) Close() error { return s.db.Close() }
func (s *MySQL) LookupAccount(ctx context.Context, name string) (int64, string, error) {
	var id int64
	var hash string
	err := s.db.QueryRowContext(ctx, "SELECT uid,password_hash FROM accounts WHERE account=?", name).Scan(&id, &hash)
	if errors.Is(err, sql.ErrNoRows) {
		err = repo.ErrNotFound
	}
	return id, hash, err
}
func (s *MySQL) GetOrCreate(ctx context.Context, name, hash string) (int64, error) {
	// A concurrent registration never replaces the winner's salted hash.
	_, err := s.db.ExecContext(ctx, "INSERT INTO accounts(account,password_hash) VALUES(?,?) ON DUPLICATE KEY UPDATE uid=uid", name, hash)
	if err != nil {
		return 0, err
	}
	id, saved, err := s.LookupAccount(ctx, name)
	if err != nil {
		return 0, err
	}
	if saved != hash {
		return 0, repo.ErrPassword
	}
	return id, nil
}

// Progress is kept separately from inventory and pending audits.
type progress struct {
	Tower             repo.TowerState
	EnhanceLevels     bool
	Social            repo.SocialState
	Titles            map[int32]repo.Title
	EquippedTitleID   int32
	LastBossClaimWeek int64
	Purchases         map[int32]repo.Purchase
	Cards             map[int32]repo.Subscription
	Pass              repo.PassState
	LastEquipUID      int64
}

const fields = "nickname,diamond,gold,arena_coin,boss_coin,max_stage_id,pvp_score,heroes_json,items_json,equips_json,formations_json,gacha_pity_json,progress_json"

func (s *MySQL) Load(ctx context.Context, id int64) (*repo.PlayerState, error) {
	p := &repo.PlayerState{UID: id}
	var raw [6][]byte
	var extra progress
	err := s.db.QueryRowContext(ctx, "SELECT "+fields+",version FROM players WHERE uid=?", id).Scan(&p.Nickname, &p.Diamond, &p.Gold, &p.ArenaCoin, &p.BossCoin, &p.MaxStageID, &p.Score, &raw[0], &raw[1], &raw[2], &raw[3], &raw[4], &raw[5], &p.Version)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, repo.ErrNotFound
	}
	if err != nil {
		return nil, err
	}
	for i, dst := range []any{&p.Heroes, &p.Items, &p.Equips, &p.Formations, &p.Pity, &extra} {
		if err = json.Unmarshal(raw[i], dst); err != nil {
			return nil, err
		}
	}
	p.Tower = extra.Tower
	// Before M11 all unenhanced gear was serialized with the placeholder level 1.
	if !extra.EnhanceLevels {
		for _, e := range p.Equips {
			if e.GetLevel() == 1 {
				e.Level = 0
			}
		}
	}
	p.SocialState = extra.Social
	p.Titles, p.EquippedTitleID, p.LastBossClaimWeek = extra.Titles, extra.EquippedTitleID, extra.LastBossClaimWeek
	p.Purchases, p.Cards, p.Pass, p.LastEquipUID = extra.Purchases, extra.Cards, extra.Pass, extra.LastEquipUID
	return p, nil
}
func (s *MySQL) Save(ctx context.Context, p *repo.PlayerState) error {
	args := []any{p.Nickname, p.Diamond, p.Gold, p.ArenaCoin, p.BossCoin, p.MaxStageID, p.Score}
	extra := progress{p.Tower, true, p.SocialState, p.Titles, p.EquippedTitleID, p.LastBossClaimWeek, p.Purchases, p.Cards, p.Pass, p.LastEquipUID}
	for _, v := range []any{p.Heroes, p.Items, p.Equips, p.Formations, p.Pity, extra} {
		b, err := json.Marshal(v)
		if err != nil {
			return err
		}
		args = append(args, string(b))
	}
	args = append(args, p.UID)
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if p.Version == 0 {
		_, err = tx.ExecContext(ctx, "INSERT INTO players("+fields+",uid) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?)", args...)
		var dup *mysql.MyError
		if errors.As(err, &dup) && dup.Code == mysql.ER_DUP_ENTRY {
			return repo.ErrVersionConflict
		}
	} else {
		var result sql.Result
		result, err = tx.ExecContext(ctx, "UPDATE players SET nickname=?,diamond=?,gold=?,arena_coin=?,boss_coin=?,max_stage_id=?,pvp_score=?,heroes_json=?,items_json=?,equips_json=?,formations_json=?,gacha_pity_json=?,progress_json=?,version=version+1 WHERE uid=? AND version=?", append(args, p.Version)...)
		if err == nil {
			n, e := result.RowsAffected()
			if e != nil {
				return e
			}
			if n != 1 {
				return repo.ErrVersionConflict
			}
		}
	}
	if err != nil {
		return err
	}
	for _, a := range p.Pending {
		if a.UID != p.UID {
			return errors.New("audit owner mismatch")
		}
		b, e := json.Marshal(a)
		if e != nil {
			return e
		}
		if _, e = tx.ExecContext(ctx, "INSERT INTO asset_audit_logs(uid,reason,detail_json) VALUES(?,?,?)", p.UID, a.Reason, string(b)); e != nil {
			return e
		}
	}
	if err = tx.Commit(); err != nil {
		return err
	}
	p.Version++
	return nil
}

// Rank the same committed records as player saves, including the caller outside the top N.
func (s *MySQL) TowerRank(ctx context.Context, uid int64, limit int) ([]*pb.RankEntry, int32, error) {
	rows, err := s.db.QueryContext(ctx, `WITH clears AS (
 SELECT uid,nickname,CAST(progress_json->>'$.Tower.MaxFloor' AS UNSIGNED) AS height,
 CAST(progress_json->>'$.Tower.ReachedAt' AS SIGNED) AS reached FROM players
 ), board AS (
 SELECT uid,nickname,height,ROW_NUMBER() OVER(ORDER BY height DESC,reached,uid) AS place_no FROM clears WHERE height>0
 ) SELECT uid,nickname,height,place_no FROM board WHERE place_no<=? OR uid=? ORDER BY place_no`, limit, uid)
	if err != nil {
		return nil, 0, err
	}
	defer rows.Close()
	var entries []*pb.RankEntry
	var mine int32
	for rows.Next() {
		e := new(pb.RankEntry)
		if err := rows.Scan(&e.Uid, &e.Nickname, &e.Score, &e.Rank); err != nil {
			return nil, 0, err
		}
		if e.Uid == uid {
			mine = e.Rank
		}
		if int(e.Rank) <= limit {
			entries = append(entries, e)
		}
	}
	return entries, mine, rows.Err()
}
