package foliopkg

import (
	"archive/zip"
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"path"
	"strings"
	"time"
)

const (
	FormatIdentifier     = "folio-package"
	CurrentSchemaVersion = 1
	MaxArchiveBytes      = 32 * 1024 * 1024
	MaxUncompressedBytes = 64 * 1024 * 1024
	MaxSingleEntryBytes  = 16 * 1024 * 1024
	MaxEntryCount        = 512
)

var (
	ErrInvalidPackage     = errors.New("invalid folio package")
	ErrUnsafePath         = errors.New("unsafe path in folio package")
	ErrUnsupportedVersion = errors.New("unsupported folio package schema version")
	ErrChecksumMismatch   = errors.New("checksum mismatch in folio package")
	ErrSizeLimitExceeded  = errors.New("folio package size limit exceeded")
)

type EntryChecksum struct {
	Path        string `json:"path"`
	SHA256      string `json:"sha256"`
	SizeBytes   int    `json:"sizeBytes"`
	ContentType string `json:"contentType"`
}

type AssetChecksum struct {
	AssetID     string `json:"assetId"`
	Path        string `json:"path"`
	SHA256      string `json:"sha256"`
	SizeBytes   int    `json:"sizeBytes"`
	ContentType string `json:"contentType"`
}

type Manifest struct {
	Format        string          `json:"format"`
	SchemaVersion int             `json:"schemaVersion"`
	PackageID     string          `json:"packageId"`
	EditionID     string          `json:"editionId"`
	VersionNumber string          `json:"versionNumber"`
	FinalizedAt   string          `json:"finalizedAt"`
	PackagedAt    string          `json:"packagedAt"`
	Title         string          `json:"title"`
	Subtitle      string          `json:"subtitle"`
	AuthorName    string          `json:"authorName"`
	Summary       string          `json:"summary"`
	ItemCount     int             `json:"itemCount"`
	HasDedication bool            `json:"hasDedication"`
	Entries       []EntryChecksum `json:"entries"`
	Assets        []AssetChecksum `json:"assets"`
}

type Dedication struct {
	SchemaVersion     int    `json:"schemaVersion"`
	GiftID            string `json:"giftId"`
	GiftCode          string `json:"giftCode"`
	RecipientName     string `json:"recipientName"`
	DedicationMessage string `json:"dedicationMessage"`
	GiftDate          string `json:"giftDate"`
	ShowGiftCode      bool   `json:"showGiftCode"`
}

type ParsedPackage struct {
	Manifest   Manifest
	RawEntries map[string][]byte
	SHA256Hex  string
	SizeBytes  int
}

// ParseAndValidate strictly verifies a .folio ZIP container:
// - archive size & entry count limits
// - no path traversal, absolute paths, symlinks, or disallowed files
// - zip-bomb protection (per-entry and total uncompressed limits)
// - format == "folio-package" and schemaVersion == 1
// - SHA-256 verification for content.json, cover.json, layout.json, optional dedication.json, and all assets/*
func ParseAndValidate(raw []byte) (*ParsedPackage, error) {
	if len(raw) == 0 {
		return nil, fmt.Errorf("%w: empty payload", ErrInvalidPackage)
	}
	if len(raw) > MaxArchiveBytes {
		return nil, fmt.Errorf("%w: archive exceeds %d bytes", ErrSizeLimitExceeded, MaxArchiveBytes)
	}

	zr, err := zip.NewReader(bytes.NewReader(raw), int64(len(raw)))
	if err != nil {
		return nil, fmt.Errorf("%w: %v", ErrInvalidPackage, err)
	}
	if len(zr.File) > MaxEntryCount {
		return nil, fmt.Errorf("%w: entry count %d exceeds %d", ErrSizeLimitExceeded, len(zr.File), MaxEntryCount)
	}

	entries := make(map[string][]byte, len(zr.File))
	var totalUncompressed int64

	for _, f := range zr.File {
		if f.FileInfo().IsDir() || strings.HasSuffix(f.Name, "/") {
			continue
		}
		// Reject symlinks or special mode bits
		if f.Mode()&0o170000 != 0 && !f.Mode().IsRegular() {
			return nil, fmt.Errorf("%w: non-regular file %q", ErrUnsafePath, f.Name)
		}
		if !isAllowedArchivePath(f.Name) {
			return nil, fmt.Errorf("%w: disallowed path %q", ErrUnsafePath, f.Name)
		}
		if _, dup := entries[f.Name]; dup {
			return nil, fmt.Errorf("%w: duplicate entry %q", ErrInvalidPackage, f.Name)
		}

		rc, err := f.Open()
		if err != nil {
			return nil, fmt.Errorf("%w: open %q: %v", ErrInvalidPackage, f.Name, err)
		}
		limited := io.LimitReader(rc, MaxSingleEntryBytes+1)
		data, readErr := io.ReadAll(limited)
		closeErr := rc.Close()
		if readErr != nil {
			return nil, fmt.Errorf("%w: read %q: %v", ErrInvalidPackage, f.Name, readErr)
		}
		if closeErr != nil {
			return nil, fmt.Errorf("%w: close %q: %v", ErrInvalidPackage, f.Name, closeErr)
		}
		if len(data) > MaxSingleEntryBytes {
			return nil, fmt.Errorf("%w: entry %q exceeds %d bytes", ErrSizeLimitExceeded, f.Name, MaxSingleEntryBytes)
		}
		totalUncompressed += int64(len(data))
		if totalUncompressed > MaxUncompressedBytes {
			return nil, fmt.Errorf("%w: total uncompressed size exceeds %d bytes", ErrSizeLimitExceeded, MaxUncompressedBytes)
		}
		entries[f.Name] = data
	}

	manifestBytes, ok := entries["manifest.json"]
	if !ok {
		return nil, fmt.Errorf("%w: missing manifest.json", ErrInvalidPackage)
	}

	var manifest Manifest
	if err := json.Unmarshal(manifestBytes, &manifest); err != nil {
		return nil, fmt.Errorf("%w: invalid manifest.json: %v", ErrInvalidPackage, err)
	}
	if manifest.Format != FormatIdentifier {
		return nil, fmt.Errorf("%w: unexpected format %q", ErrInvalidPackage, manifest.Format)
	}
	if manifest.SchemaVersion != CurrentSchemaVersion {
		return nil, fmt.Errorf("%w: %d", ErrUnsupportedVersion, manifest.SchemaVersion)
	}
	if manifest.EditionID == "" {
		return nil, fmt.Errorf("%w: empty editionId", ErrInvalidPackage)
	}

	verifiedEntries := make(map[string]bool)
	for _, em := range manifest.Entries {
		if !isAllowedArchivePath(em.Path) {
			return nil, fmt.Errorf("%w: %q", ErrUnsafePath, em.Path)
		}
		data, exists := entries[em.Path]
		if !exists {
			return nil, fmt.Errorf("%w: missing declared entry %q", ErrInvalidPackage, em.Path)
		}
		if len(data) != em.SizeBytes || sha256Hex(data) != em.SHA256 {
			return nil, fmt.Errorf("%w: %q", ErrChecksumMismatch, em.Path)
		}
		verifiedEntries[em.Path] = true
	}

	for _, req := range []string{"content.json", "cover.json", "layout.json"} {
		if !verifiedEntries[req] {
			return nil, fmt.Errorf("%w: missing or unverified %s", ErrInvalidPackage, req)
		}
		if !json.Valid(entries[req]) {
			return nil, fmt.Errorf("%w: invalid JSON in %s", ErrInvalidPackage, req)
		}
	}

	if manifest.HasDedication || entries["dedication.json"] != nil {
		if !verifiedEntries["dedication.json"] {
			return nil, fmt.Errorf("%w: missing or unverified dedication.json", ErrInvalidPackage)
		}
		if !json.Valid(entries["dedication.json"]) {
			return nil, fmt.Errorf("%w: invalid JSON in dedication.json", ErrInvalidPackage)
		}
	}

	for _, am := range manifest.Assets {
		if !isAllowedAssetPath(am.Path) {
			return nil, fmt.Errorf("%w: %q", ErrUnsafePath, am.Path)
		}
		data, exists := entries[am.Path]
		if !exists {
			return nil, fmt.Errorf("%w: missing declared asset %q", ErrInvalidPackage, am.Path)
		}
		if len(data) != am.SizeBytes || sha256Hex(data) != am.SHA256 {
			return nil, fmt.Errorf("%w: %q", ErrChecksumMismatch, am.Path)
		}
	}

	return &ParsedPackage{
		Manifest:   manifest,
		RawEntries: entries,
		SHA256Hex:  sha256Hex(raw),
		SizeBytes:  len(raw),
	}, nil
}

// RebuildWithDedication clones an existing validated .folio package and writes/replaces dedication.json,
// updating manifest.json checksums so each Gift share remains a self-consistent verifiable .folio archive.
func RebuildWithDedication(raw []byte, ded Dedication) ([]byte, error) {
	parsed, err := ParseAndValidate(raw)
	if err != nil {
		return nil, err
	}

	ded.SchemaVersion = CurrentSchemaVersion
	if ded.GiftDate == "" {
		ded.GiftDate = time.Now().UTC().Format(time.RFC3339)
	}
	dedBytes, err := json.Marshal(ded)
	if err != nil {
		return nil, err
	}

	entries := make(map[string][]byte, len(parsed.RawEntries)+1)
	for k, v := range parsed.RawEntries {
		if k == "manifest.json" || k == "dedication.json" {
			continue
		}
		entries[k] = v
	}
	entries["dedication.json"] = dedBytes

	manifest := parsed.Manifest
	manifest.HasDedication = true
	filtered := make([]EntryChecksum, 0, len(manifest.Entries)+1)
	for _, e := range manifest.Entries {
		if e.Path != "dedication.json" {
			filtered = append(filtered, e)
		}
	}
	filtered = append(filtered, EntryChecksum{
		Path:        "dedication.json",
		SHA256:      sha256Hex(dedBytes),
		SizeBytes:   len(dedBytes),
		ContentType: "application/json",
	})
	manifest.Entries = filtered

	manifestBytes, err := json.Marshal(manifest)
	if err != nil {
		return nil, err
	}

	var buf bytes.Buffer
	zw := zip.NewWriter(&buf)

	writeEntry := func(name string, data []byte) error {
		fh := &zip.FileHeader{
			Name:   name,
			Method: zip.Store,
		}
		w, err := zw.CreateHeader(fh)
		if err != nil {
			return err
		}
		_, err = w.Write(data)
		return err
	}

	if err := writeEntry("manifest.json", manifestBytes); err != nil {
		return nil, err
	}
	for name, data := range entries {
		if err := writeEntry(name, data); err != nil {
			return nil, err
		}
	}
	if err := zw.Close(); err != nil {
		return nil, err
	}
	return buf.Bytes(), nil
}

func isAllowedArchivePath(p string) bool {
	if p == "" || strings.HasPrefix(p, "/") || strings.Contains(p, "..") || strings.Contains(p, "\\") || strings.ContainsRune(p, 0) {
		return false
	}
	switch p {
	case "manifest.json", "content.json", "cover.json", "layout.json", "dedication.json":
		return true
	default:
		return isAllowedAssetPath(p)
	}
}

func isAllowedAssetPath(p string) bool {
	if !strings.HasPrefix(p, "assets/") || strings.Contains(p, "..") || strings.Contains(p, "\\") || strings.ContainsRune(p, 0) {
		return false
	}
	rest := strings.TrimPrefix(p, "assets/")
	if rest == "" || strings.Contains(rest, "/") {
		return false
	}
	ext := strings.ToLower(path.Ext(rest))
	return ext == ".png" || ext == ".jpg" || ext == ".jpeg" || ext == ".webp"
}

func sha256Hex(data []byte) string {
	sum := sha256.Sum256(data)
	return hex.EncodeToString(sum[:])
}
