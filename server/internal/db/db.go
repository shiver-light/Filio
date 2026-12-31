package db

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"time"

	_ "modernc.org/sqlite"
)

var (
	ErrNotFound     = errors.New("record not found")
	ErrUnauthorized = errors.New("unauthorized")
	ErrForbidden    = errors.New("forbidden")
)

type Installation struct {
	ID         string
	TokenHash  string
	CreatedAt  time.Time
	LastSeenAt time.Time
}

type Publication struct {
	ID               string    `json:"id"`
	InstallationID   string    `json:"-"`
	EditionID        string    `json:"editionId"`
	Title            string    `json:"title"`
	Subtitle         string    `json:"subtitle"`
	AuthorName       string    `json:"authorName"`
	VersionNumber    string    `json:"versionNumber"`
	ItemCount        int       `json:"itemCount"`
	PackageKey       string    `json:"-"`
	PackageSizeBytes int       `json:"packageSizeBytes"`
	PackageSHA256    string    `json:"packageSha256"`
	CreatedAt        time.Time `json:"createdAt"`
}

type Asset struct {
	ID            string
	PublicationID string
	AssetID       string
	ArchivePath   string
	StorageKey    string
	ContentType   string
	SizeBytes     int
	SHA256        string
	CreatedAt     time.Time
}

type AccessPolicy struct {
	ID           string
	AccessLevel  string // public | passcode | private
	PasscodeHash string
	UpdatedAt    time.Time
}

type Share struct {
	ShareID                string
	PublicationID          string
	InstallationID         string
	AccessPolicyID         string
	AccessLevel            string
	PasscodeHash           string
	RecipientName          string
	DedicationMessage      string
	GiftCode               string
	ShowGiftCode           bool
	HasDedication          bool
	AllowDownload          bool
	IsRevoked              bool
	FailedPasscodeAttempts int
	LockedUntil            *time.Time
	ExpiresAt              *time.Time
	CreatedAt              time.Time
	RevokedAt              *time.Time
}

type ShareWithPublication struct {
	Share
	PublicationTitle   string
	PublicationAuthor  string
	PublicationVersion string
}

type Store struct {
	conn *sql.DB
}

func OpenSQLite(ctx context.Context, dsn string) (*Store, error) {
	if dsn != ":memory:" {
		dir := filepath.Dir(dsn)
		if dir != "" && dir != "." {
			if err := os.MkdirAll(dir, 0o750); err != nil {
				return nil, fmt.Errorf("create db dir: %w", err)
			}
		}
	}

	conn, err := sql.Open("sqlite", dsn)
	if err != nil {
		return nil, fmt.Errorf("open sqlite: %w", err)
	}
	conn.SetMaxOpenConns(1)

	for _, pragma := range []string{
		"PRAGMA foreign_keys = ON;",
		"PRAGMA journal_mode = WAL;",
		"PRAGMA busy_timeout = 5000;",
	} {
		if _, err := conn.ExecContext(ctx, pragma); err != nil {
			_ = conn.Close()
			return nil, fmt.Errorf("apply pragma %q: %w", pragma, err)
		}
	}

	if err := Migrate(ctx, conn, DialectSQLite); err != nil {
		_ = conn.Close()
		return nil, err
	}
	return &Store{conn: conn}, nil
}

func (s *Store) Close() error {
	return s.conn.Close()
}

func (s *Store) Ping(ctx context.Context) error {
	return s.conn.PingContext(ctx)
}

func (s *Store) CreateInstallation(ctx context.Context, inst Installation) error {
	_, err := s.conn.ExecContext(
		ctx,
		`INSERT INTO installations (id, token_hash, created_at, last_seen_at) VALUES (?, ?, ?, ?)`,
		inst.ID,
		inst.TokenHash,
		inst.CreatedAt.UTC().Format(time.RFC3339),
		inst.LastSeenAt.UTC().Format(time.RFC3339),
	)
	return err
}

func (s *Store) FindInstallationByTokenHash(ctx context.Context, tokenHash string) (*Installation, error) {
	row := s.conn.QueryRowContext(
		ctx,
		`SELECT id, token_hash, created_at, last_seen_at FROM installations WHERE token_hash = ?`,
		tokenHash,
	)
	var inst Installation
	var createdStr, seenStr string
	if err := row.Scan(&inst.ID, &inst.TokenHash, &createdStr, &seenStr); err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrNotFound
		}
		return nil, err
	}
	inst.CreatedAt, _ = time.Parse(time.RFC3339, createdStr)
	inst.LastSeenAt, _ = time.Parse(time.RFC3339, seenStr)
	return &inst, nil
}

func (s *Store) CreatePublication(ctx context.Context, pub Publication, assets []Asset) error {
	tx, err := s.conn.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()

	_, err = tx.ExecContext(
		ctx,
		`INSERT INTO publications (
			id, installation_id, edition_id, title, subtitle, author_name,
			version_number, item_count, package_key, package_size_bytes, package_sha256, created_at
		) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		pub.ID,
		pub.InstallationID,
		pub.EditionID,
		pub.Title,
		pub.Subtitle,
		pub.AuthorName,
		pub.VersionNumber,
		pub.ItemCount,
		pub.PackageKey,
		pub.PackageSizeBytes,
		pub.PackageSHA256,
		pub.CreatedAt.UTC().Format(time.RFC3339),
	)
	if err != nil {
		return err
	}

	for _, a := range assets {
		_, err = tx.ExecContext(
			ctx,
			`INSERT INTO assets (
				id, publication_id, asset_id, archive_path, storage_key, content_type, size_bytes, sha256, created_at
			) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
			a.ID,
			a.PublicationID,
			a.AssetID,
			a.ArchivePath,
			a.StorageKey,
			a.ContentType,
			a.SizeBytes,
			a.SHA256,
			a.CreatedAt.UTC().Format(time.RFC3339),
		)
		if err != nil {
			return err
		}
	}

	return tx.Commit()
}

func (s *Store) ListPublicationsByInstallation(ctx context.Context, installationID string) ([]Publication, error) {
	rows, err := s.conn.QueryContext(
		ctx,
		`SELECT id, installation_id, edition_id, title, subtitle, author_name,
		        version_number, item_count, package_key, package_size_bytes, package_sha256, created_at
		   FROM publications
		  WHERE installation_id = ?
		  ORDER BY created_at DESC`,
		installationID,
	)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	var result []Publication
	for rows.Next() {
		var p Publication
		var createdStr string
		if err := rows.Scan(
			&p.ID, &p.InstallationID, &p.EditionID, &p.Title, &p.Subtitle, &p.AuthorName,
			&p.VersionNumber, &p.ItemCount, &p.PackageKey, &p.PackageSizeBytes, &p.PackageSHA256, &createdStr,
		); err != nil {
			return nil, err
		}
		p.CreatedAt, _ = time.Parse(time.RFC3339, createdStr)
		result = append(result, p)
	}
	return result, rows.Err()
}

func (s *Store) GetPublication(ctx context.Context, id string) (*Publication, error) {
	row := s.conn.QueryRowContext(
		ctx,
		`SELECT id, installation_id, edition_id, title, subtitle, author_name,
		        version_number, item_count, package_key, package_size_bytes, package_sha256, created_at
		   FROM publications
		  WHERE id = ?`,
		id,
	)
	var p Publication
	var createdStr string
	if err := row.Scan(
		&p.ID, &p.InstallationID, &p.EditionID, &p.Title, &p.Subtitle, &p.AuthorName,
		&p.VersionNumber, &p.ItemCount, &p.PackageKey, &p.PackageSizeBytes, &p.PackageSHA256, &createdStr,
	); err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrNotFound
		}
		return nil, err
	}
	p.CreatedAt, _ = time.Parse(time.RFC3339, createdStr)
	return &p, nil
}

func (s *Store) ListAssetsByPublication(ctx context.Context, publicationID string) ([]Asset, error) {
	rows, err := s.conn.QueryContext(
		ctx,
		`SELECT id, publication_id, asset_id, archive_path, storage_key, content_type, size_bytes, sha256, created_at
		   FROM assets WHERE publication_id = ?`,
		publicationID,
	)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	var assets []Asset
	for rows.Next() {
		var a Asset
		var createdStr string
		if err := rows.Scan(
			&a.ID, &a.PublicationID, &a.AssetID, &a.ArchivePath, &a.StorageKey,
			&a.ContentType, &a.SizeBytes, &a.SHA256, &createdStr,
		); err != nil {
			return nil, err
		}
		a.CreatedAt, _ = time.Parse(time.RFC3339, createdStr)
		assets = append(assets, a)
	}
	return assets, rows.Err()
}

func (s *Store) DeletePublication(ctx context.Context, id, installationID string) (*Publication, []Asset, error) {
	pub, err := s.GetPublication(ctx, id)
	if err != nil {
		return nil, nil, err
	}
	if pub.InstallationID != installationID {
		return nil, nil, ErrForbidden
	}
	assets, err := s.ListAssetsByPublication(ctx, id)
	if err != nil {
		return nil, nil, err
	}
	res, err := s.conn.ExecContext(ctx, `DELETE FROM publications WHERE id = ? AND installation_id = ?`, id, installationID)
	if err != nil {
		return nil, nil, err
	}
	if n, _ := res.RowsAffected(); n == 0 {
		return nil, nil, ErrNotFound
	}
	return pub, assets, nil
}

func (s *Store) FindPackageKeyBySHA256(ctx context.Context, sha256Hex string) (string, bool, error) {
	row := s.conn.QueryRowContext(
		ctx,
		`SELECT package_key FROM publications WHERE package_sha256 = ? LIMIT 1`,
		sha256Hex,
	)
	var key string
	if err := row.Scan(&key); err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return "", false, nil
		}
		return "", false, err
	}
	return key, true, nil
}

func (s *Store) FindAssetKeyBySHA256(ctx context.Context, sha256Hex string) (string, bool, error) {
	row := s.conn.QueryRowContext(
		ctx,
		`SELECT storage_key FROM assets WHERE sha256 = ? LIMIT 1`,
		sha256Hex,
	)
	var key string
	if err := row.Scan(&key); err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return "", false, nil
		}
		return "", false, err
	}
	return key, true, nil
}

func (s *Store) CountPackageKeyReferences(ctx context.Context, packageKey string) (int, error) {
	var count int
	err := s.conn.QueryRowContext(ctx, `SELECT COUNT(*) FROM publications WHERE package_key = ?`, packageKey).Scan(&count)
	return count, err
}

func (s *Store) CountAssetKeyReferences(ctx context.Context, storageKey string) (int, error) {
	var count int
	err := s.conn.QueryRowContext(ctx, `SELECT COUNT(*) FROM assets WHERE storage_key = ?`, storageKey).Scan(&count)
	return count, err
}

func (s *Store) ListAllReferencedStorageKeys(ctx context.Context) (map[string]bool, error) {
	keys := make(map[string]bool)
	rows, err := s.conn.QueryContext(ctx, `SELECT DISTINCT package_key FROM publications UNION SELECT DISTINCT storage_key FROM assets`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	for rows.Next() {
		var k string
		if err := rows.Scan(&k); err != nil {
			return nil, err
		}
		keys[k] = true
	}
	return keys, rows.Err()
}

func (s *Store) CreateShare(ctx context.Context, share Share, policy AccessPolicy) error {
	tx, err := s.conn.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()

	_, err = tx.ExecContext(
		ctx,
		`INSERT INTO access_policies (id, access_level, passcode_hash, updated_at) VALUES (?, ?, ?, ?)`,
		policy.ID, policy.AccessLevel, policy.PasscodeHash, policy.UpdatedAt.UTC().Format(time.RFC3339),
	)
	if err != nil {
		return err
	}

	var expiresStr sql.NullString
	if share.ExpiresAt != nil {
		expiresStr = sql.NullString{String: share.ExpiresAt.UTC().Format(time.RFC3339), Valid: true}
	}

	_, err = tx.ExecContext(
		ctx,
		`INSERT INTO shares (
			share_id, publication_id, installation_id, access_policy_id,
			recipient_name, dedication_message, gift_code, show_gift_code,
			has_dedication, allow_download, is_revoked, expires_at, created_at
		) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		share.ShareID,
		share.PublicationID,
		share.InstallationID,
		policy.ID,
		share.RecipientName,
		share.DedicationMessage,
		share.GiftCode,
		boolToInt(share.ShowGiftCode),
		boolToInt(share.HasDedication),
		boolToInt(share.AllowDownload),
		boolToInt(share.IsRevoked),
		expiresStr,
		share.CreatedAt.UTC().Format(time.RFC3339),
	)
	if err != nil {
		return err
	}
	return tx.Commit()
}

func scanShare(row interface {
	Scan(dest ...any) error
}) (*Share, error) {
	var sh Share
	var showGift, hasDed, allowDl, isRevoked int
	var createdStr string
	var revokedStr, expiresStr, lockedStr sql.NullString
	if err := row.Scan(
		&sh.ShareID, &sh.PublicationID, &sh.InstallationID, &sh.AccessPolicyID,
		&sh.AccessLevel, &sh.PasscodeHash,
		&sh.RecipientName, &sh.DedicationMessage, &sh.GiftCode, &showGift,
		&hasDed, &allowDl, &isRevoked, &sh.FailedPasscodeAttempts, &lockedStr, &expiresStr, &createdStr, &revokedStr,
	); err != nil {
		return nil, err
	}
	sh.ShowGiftCode = showGift == 1
	sh.HasDedication = hasDed == 1
	sh.AllowDownload = allowDl == 1
	sh.IsRevoked = isRevoked == 1
	sh.CreatedAt, _ = time.Parse(time.RFC3339, createdStr)
	if revokedStr.Valid && revokedStr.String != "" {
		t, _ := time.Parse(time.RFC3339, revokedStr.String)
		sh.RevokedAt = &t
	}
	if expiresStr.Valid && expiresStr.String != "" {
		t, _ := time.Parse(time.RFC3339, expiresStr.String)
		sh.ExpiresAt = &t
	}
	if lockedStr.Valid && lockedStr.String != "" {
		t, _ := time.Parse(time.RFC3339, lockedStr.String)
		sh.LockedUntil = &t
	}
	return &sh, nil
}

func (s *Store) GetShare(ctx context.Context, shareID string) (*Share, error) {
	row := s.conn.QueryRowContext(
		ctx,
		`SELECT s.share_id, s.publication_id, s.installation_id, s.access_policy_id,
		        ap.access_level, ap.passcode_hash,
		        s.recipient_name, s.dedication_message, s.gift_code, s.show_gift_code,
		        s.has_dedication, s.allow_download, s.is_revoked, s.failed_passcode_attempts,
		        s.locked_until, s.expires_at, s.created_at, s.revoked_at
		   FROM shares s
		   JOIN access_policies ap ON ap.id = s.access_policy_id
		  WHERE s.share_id = ?`,
		shareID,
	)
	sh, err := scanShare(row)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrNotFound
		}
		return nil, err
	}
	return sh, nil
}

func (s *Store) ListSharesByInstallation(ctx context.Context, installationID string) ([]ShareWithPublication, error) {
	rows, err := s.conn.QueryContext(
		ctx,
		`SELECT s.share_id, s.publication_id, s.installation_id, s.access_policy_id,
		        ap.access_level, ap.passcode_hash,
		        s.recipient_name, s.dedication_message, s.gift_code, s.show_gift_code,
		        s.has_dedication, s.allow_download, s.is_revoked, s.failed_passcode_attempts,
		        s.locked_until, s.expires_at, s.created_at, s.revoked_at,
		        p.title, p.author_name, p.version_number
		   FROM shares s
		   JOIN access_policies ap ON ap.id = s.access_policy_id
		   JOIN publications p ON p.id = s.publication_id
		  WHERE s.installation_id = ?
		  ORDER BY s.created_at DESC`,
		installationID,
	)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	var list []ShareWithPublication
	for rows.Next() {
		var item ShareWithPublication
		var showGift, hasDed, allowDl, isRevoked int
		var createdStr string
		var revokedStr, expiresStr, lockedStr sql.NullString
		if err := rows.Scan(
			&item.ShareID, &item.PublicationID, &item.InstallationID, &item.AccessPolicyID,
			&item.AccessLevel, &item.PasscodeHash,
			&item.RecipientName, &item.DedicationMessage, &item.GiftCode, &showGift,
			&hasDed, &allowDl, &isRevoked, &item.FailedPasscodeAttempts, &lockedStr, &expiresStr, &createdStr, &revokedStr,
			&item.PublicationTitle, &item.PublicationAuthor, &item.PublicationVersion,
		); err != nil {
			return nil, err
		}
		item.ShowGiftCode = showGift == 1
		item.HasDedication = hasDed == 1
		item.AllowDownload = allowDl == 1
		item.IsRevoked = isRevoked == 1
		item.CreatedAt, _ = time.Parse(time.RFC3339, createdStr)
		if revokedStr.Valid && revokedStr.String != "" {
			t, _ := time.Parse(time.RFC3339, revokedStr.String)
			item.RevokedAt = &t
		}
		if expiresStr.Valid && expiresStr.String != "" {
			t, _ := time.Parse(time.RFC3339, expiresStr.String)
			item.ExpiresAt = &t
		}
		if lockedStr.Valid && lockedStr.String != "" {
			t, _ := time.Parse(time.RFC3339, lockedStr.String)
			item.LockedUntil = &t
		}
		list = append(list, item)
	}
	return list, rows.Err()
}

func (s *Store) UpdateShareSettings(
	ctx context.Context,
	shareID, installationID, accessLevel, passcodeHash string,
	expiresAt *time.Time,
	updateExpiry bool,
	allowDownload *bool,
) (*Share, error) {
	sh, err := s.GetShare(ctx, shareID)
	if err != nil {
		return nil, err
	}
	if sh.InstallationID != installationID {
		return nil, ErrForbidden
	}

	tx, err := s.conn.BeginTx(ctx, nil)
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback() }()

	_, err = tx.ExecContext(
		ctx,
		`UPDATE access_policies SET access_level = ?, passcode_hash = ?, updated_at = ? WHERE id = ?`,
		accessLevel, passcodeHash, time.Now().UTC().Format(time.RFC3339), sh.AccessPolicyID,
	)
	if err != nil {
		return nil, err
	}

	if updateExpiry {
		var exp sql.NullString
		if expiresAt != nil {
			exp = sql.NullString{String: expiresAt.UTC().Format(time.RFC3339), Valid: true}
		}
		if _, err := tx.ExecContext(ctx, `UPDATE shares SET expires_at = ? WHERE share_id = ?`, exp, shareID); err != nil {
			return nil, err
		}
	}
	if allowDownload != nil {
		if _, err := tx.ExecContext(ctx, `UPDATE shares SET allow_download = ? WHERE share_id = ?`, boolToInt(*allowDownload), shareID); err != nil {
			return nil, err
		}
	}
	// Reset passcode lockout when owner updates access policy
	_, _ = tx.ExecContext(ctx, `UPDATE shares SET failed_passcode_attempts = 0, locked_until = NULL WHERE share_id = ?`, shareID)

	if err := tx.Commit(); err != nil {
		return nil, err
	}
	return s.GetShare(ctx, shareID)
}

func (s *Store) RecordFailedPasscodeAttempt(ctx context.Context, shareID string) (int, *time.Time, error) {
	sh, err := s.GetShare(ctx, shareID)
	if err != nil {
		return 0, nil, err
	}
	attempts := sh.FailedPasscodeAttempts + 1
	var lockedUntil *time.Time
	var lockedStr sql.NullString
	if attempts >= 5 {
		t := time.Now().UTC().Add(15 * time.Minute)
		lockedUntil = &t
		lockedStr = sql.NullString{String: t.Format(time.RFC3339), Valid: true}
	}
	_, err = s.conn.ExecContext(
		ctx,
		`UPDATE shares SET failed_passcode_attempts = ?, locked_until = ? WHERE share_id = ?`,
		attempts, lockedStr, shareID,
	)
	return attempts, lockedUntil, err
}

func (s *Store) ResetPasscodeAttempts(ctx context.Context, shareID string) error {
	_, err := s.conn.ExecContext(
		ctx,
		`UPDATE shares SET failed_passcode_attempts = 0, locked_until = NULL WHERE share_id = ?`,
		shareID,
	)
	return err
}

func (s *Store) CreateShareReport(ctx context.Context, id, shareID, reason string) error {
	_, err := s.conn.ExecContext(
		ctx,
		`INSERT INTO share_reports (id, share_id, reason, created_at) VALUES (?, ?, ?, ?)`,
		id, shareID, reason, time.Now().UTC().Format(time.RFC3339),
	)
	return err
}

func (s *Store) RevokeShare(ctx context.Context, shareID, installationID string) error {
	sh, err := s.GetShare(ctx, shareID)
	if err != nil {
		return err
	}
	if sh.InstallationID != installationID {
		return ErrForbidden
	}
	now := time.Now().UTC().Format(time.RFC3339)
	_, err = s.conn.ExecContext(
		ctx,
		`UPDATE shares SET is_revoked = 1, revoked_at = ? WHERE share_id = ? AND installation_id = ?`,
		now, shareID, installationID,
	)
	return err
}

func boolToInt(b bool) int {
	if b {
		return 1
	}
	return 0
}
