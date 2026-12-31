package db

import (
	"context"
	"database/sql"
	"fmt"
)

type Dialect string

const (
	DialectSQLite   Dialect = "sqlite"
	DialectPostgres Dialect = "postgres"
)

var sqliteMigrations = []string{
	`CREATE TABLE IF NOT EXISTS installations (
		id TEXT PRIMARY KEY,
		token_hash TEXT NOT NULL UNIQUE,
		created_at TEXT NOT NULL,
		last_seen_at TEXT NOT NULL
	);`,
	`CREATE TABLE IF NOT EXISTS publications (
		id TEXT PRIMARY KEY,
		installation_id TEXT NOT NULL,
		edition_id TEXT NOT NULL,
		title TEXT NOT NULL,
		subtitle TEXT NOT NULL,
		author_name TEXT NOT NULL,
		version_number TEXT NOT NULL,
		item_count INTEGER NOT NULL,
		package_key TEXT NOT NULL,
		package_size_bytes INTEGER NOT NULL,
		package_sha256 TEXT NOT NULL,
		created_at TEXT NOT NULL,
		FOREIGN KEY (installation_id) REFERENCES installations(id) ON DELETE CASCADE
	);`,
	`CREATE INDEX IF NOT EXISTS idx_publications_installation ON publications(installation_id, created_at DESC);`,
	`CREATE TABLE IF NOT EXISTS assets (
		id TEXT PRIMARY KEY,
		publication_id TEXT NOT NULL,
		asset_id TEXT NOT NULL,
		archive_path TEXT NOT NULL,
		storage_key TEXT NOT NULL,
		content_type TEXT NOT NULL,
		size_bytes INTEGER NOT NULL,
		sha256 TEXT NOT NULL,
		created_at TEXT NOT NULL,
		FOREIGN KEY (publication_id) REFERENCES publications(id) ON DELETE CASCADE
	);`,
	`CREATE INDEX IF NOT EXISTS idx_assets_publication ON assets(publication_id);`,
	`CREATE TABLE IF NOT EXISTS access_policies (
		id TEXT PRIMARY KEY,
		access_level TEXT NOT NULL,
		passcode_hash TEXT NOT NULL DEFAULT '',
		updated_at TEXT NOT NULL
	);`,
	`CREATE TABLE IF NOT EXISTS shares (
		share_id TEXT PRIMARY KEY,
		publication_id TEXT NOT NULL,
		installation_id TEXT NOT NULL,
		access_policy_id TEXT NOT NULL,
		recipient_name TEXT NOT NULL DEFAULT '',
		dedication_message TEXT NOT NULL DEFAULT '',
		gift_code TEXT NOT NULL DEFAULT '',
		show_gift_code INTEGER NOT NULL DEFAULT 0,
		has_dedication INTEGER NOT NULL DEFAULT 0,
		is_revoked INTEGER NOT NULL DEFAULT 0,
		created_at TEXT NOT NULL,
		revoked_at TEXT,
		FOREIGN KEY (publication_id) REFERENCES publications(id) ON DELETE CASCADE,
		FOREIGN KEY (installation_id) REFERENCES installations(id) ON DELETE CASCADE,
		FOREIGN KEY (access_policy_id) REFERENCES access_policies(id) ON DELETE RESTRICT
	);`,
	`CREATE INDEX IF NOT EXISTS idx_shares_publication ON shares(publication_id);`,
	`CREATE TABLE IF NOT EXISTS share_reports (
		id TEXT PRIMARY KEY,
		share_id TEXT NOT NULL,
		reason TEXT NOT NULL,
		created_at TEXT NOT NULL
	);`,
}

var sqliteAlterStatements = []string{
	`ALTER TABLE shares ADD COLUMN expires_at TEXT;`,
	`ALTER TABLE shares ADD COLUMN allow_download INTEGER NOT NULL DEFAULT 1;`,
	`ALTER TABLE shares ADD COLUMN failed_passcode_attempts INTEGER NOT NULL DEFAULT 0;`,
	`ALTER TABLE shares ADD COLUMN locked_until TEXT;`,
}

// Migrate applies schema migrations for the configured SQL dialect.
func Migrate(ctx context.Context, conn *sql.DB, dialect Dialect) error {
	if dialect == DialectPostgres {
		return fmt.Errorf("postgres migrations are reserved for a future phase; use sqlite in Phase 6.1")
	}
	for i, stmt := range sqliteMigrations {
		if _, err := conn.ExecContext(ctx, stmt); err != nil {
			return fmt.Errorf("migration step %d failed: %w", i, err)
		}
	}
	for _, stmt := range sqliteAlterStatements {
		// Ignore "duplicate column name" when upgrading existing databases idempotently.
		_, _ = conn.ExecContext(ctx, stmt)
	}
	return nil
}
