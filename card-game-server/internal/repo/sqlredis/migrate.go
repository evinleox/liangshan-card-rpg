package sqlredis

import (
	"context"
	"database/sql"
	"errors"
	"fmt"

	"github.com/go-mysql-org/go-mysql/mysql"
)

// Existing volumes do not rerun the Docker init script. Only ALTER missing
// columns, so subsequent starts work with ordinary application privileges.
func migrateCoins(ctx context.Context, db *sql.DB) error {
	for _, column := range []string{"arena_coin", "boss_coin"} {
		var n int
		err := db.QueryRowContext(ctx, "SELECT COUNT(*) FROM information_schema.columns WHERE table_schema=DATABASE() AND table_name='players' AND column_name=?", column).Scan(&n)
		if err != nil {
			return err
		}
		if n != 0 {
			continue
		}
		_, err = db.ExecContext(ctx, "ALTER TABLE players ADD COLUMN "+column+" BIGINT NOT NULL DEFAULT 0")
		// Login and Game can race on the first start of an upgraded database.
		var duplicate *mysql.MyError
		if err != nil && !(errors.As(err, &duplicate) && duplicate.Code == mysql.ER_DUP_FIELDNAME) {
			return fmt.Errorf("migrate players.%s: %w", column, err)
		}
	}
	return nil
}
