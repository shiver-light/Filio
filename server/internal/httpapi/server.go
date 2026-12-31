package httpapi

import (
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net"
	"net/http"
	"path"
	"strings"
	"sync"
	"time"

	"github.com/shiver-light/folio/server/internal/config"
	"github.com/shiver-light/folio/server/internal/db"
	"github.com/shiver-light/folio/server/internal/foliopkg"
	"github.com/shiver-light/folio/server/internal/logger"
	"github.com/shiver-light/folio/server/internal/storage"
	"github.com/shiver-light/folio/server/internal/webreader"
)

type Server struct {
	cfg     config.Config
	store   *db.Store
	objects storage.ObjectStorage
	log     *slog.Logger
	limiter *rateLimiter
	mux     *http.ServeMux
}

func NewServer(cfg config.Config, store *db.Store, objects storage.ObjectStorage, log *slog.Logger) *Server {
	s := &Server{
		cfg:     cfg,
		store:   store,
		objects: objects,
		log:     log,
		limiter: newRateLimiter(cfg.RateLimit.RequestsPerMinute, cfg.RateLimit.Burst),
		mux:     http.NewServeMux(),
	}
	s.routes()
	return s
}

func (s *Server) Handler() http.Handler {
	return s.withRequestID(s.withLogging(s.withRateLimit(s.mux)))
}

func (s *Server) routes() {
	s.mux.HandleFunc("GET /healthz", s.handleHealth)
	s.mux.HandleFunc("GET /.well-known/apple-app-site-association", s.handleAppleAppSiteAssociation)
	s.mux.HandleFunc("GET /s/{shareId}", s.handleWebReader)
	s.mux.HandleFunc("POST /api/v1/installations/register", s.handleRegisterInstallation)

	s.mux.HandleFunc("POST /api/v1/publications", s.requireAuth(s.handleUploadPublication))
	s.mux.HandleFunc("GET /api/v1/publications", s.requireAuth(s.handleListPublications))
	s.mux.HandleFunc("DELETE /api/v1/publications/{id}", s.requireAuth(s.handleDeletePublication))
	s.mux.HandleFunc("POST /api/v1/publications/{id}/shares", s.requireAuth(s.handleCreateShare))

	s.mux.HandleFunc("GET /api/v1/shares", s.requireAuth(s.handleListShares))
	s.mux.HandleFunc("GET /api/v1/shares/{shareId}/status", s.handleShareStatus)
	s.mux.HandleFunc("GET /api/v1/shares/{shareId}/package", s.handleGetSharePackage)
	s.mux.HandleFunc("GET /api/v1/shares/{shareId}/content", s.handleGetShareContent)
	s.mux.HandleFunc("GET /api/v1/shares/{shareId}/assets/{assetName}", s.handleGetShareAsset)
	s.mux.HandleFunc("GET /api/v1/shares/{shareId}/download-url", s.handleGetShareDownloadURL)
	s.mux.HandleFunc("POST /api/v1/shares/{shareId}/report", s.handleReportShare)
	s.mux.HandleFunc("PATCH /api/v1/shares/{shareId}", s.requireAuth(s.handleUpdateShare))
	s.mux.HandleFunc("POST /api/v1/shares/{shareId}/revoke", s.requireAuth(s.handleRevokeShare))
}

// MARK: - Handlers

func (s *Server) handleHealth(w http.ResponseWriter, r *http.Request) {
	if err := s.store.Ping(r.Context()); err != nil {
		s.writeError(w, r, http.StatusServiceUnavailable, "db_unavailable", "database health check failed")
		return
	}
	s.writeJSON(w, http.StatusOK, map[string]string{
		"status":   "ok",
		"database": "ok",
	})
}

func (s *Server) handleRegisterInstallation(w http.ResponseWriter, r *http.Request) {
	instID := newUUIDv4()
	token := randomToken(32)
	now := time.Now().UTC()

	inst := db.Installation{
		ID:         instID,
		TokenHash:  hashSecret(token),
		CreatedAt:  now,
		LastSeenAt: now,
	}
	if err := s.store.CreateInstallation(r.Context(), inst); err != nil {
		s.writeError(w, r, http.StatusInternalServerError, "db_error", "failed to register installation")
		return
	}

	s.writeJSON(w, http.StatusCreated, map[string]any{
		"installationId":  instID,
		"managementToken": token,
		"createdAt":       now.Format(time.RFC3339),
	})
}

func (s *Server) handleUploadPublication(w http.ResponseWriter, r *http.Request, inst *db.Installation) {
	maxBytes := s.cfg.Server.MaxUploadBytes
	if maxBytes <= 0 {
		maxBytes = foliopkg.MaxArchiveBytes
	}

	body := io.LimitReader(r.Body, maxBytes+1)
	raw, err := io.ReadAll(body)
	if err != nil {
		s.writeError(w, r, http.StatusBadRequest, "read_failed", "failed to read upload payload")
		return
	}
	if int64(len(raw)) > maxBytes {
		s.writeError(w, r, http.StatusRequestEntityTooLarge, "payload_too_large", "upload exceeds maximum allowed size")
		return
	}

	parsed, err := foliopkg.ParseAndValidate(raw)
	if err != nil {
		s.writeError(w, r, http.StatusBadRequest, "invalid_package", err.Error())
		return
	}

	pubID := newUUIDv4()
	now := time.Now().UTC()
	var newlyStoredKeys []string

	// SHA-256 deduplication for .folio package blob
	packageKey := fmt.Sprintf("folio/publications/%s.folio", parsed.SHA256Hex)
	if existingKey, found, err := s.store.FindPackageKeyBySHA256(r.Context(), parsed.SHA256Hex); err == nil && found {
		if ok, _ := s.objects.Exists(r.Context(), existingKey); ok {
			packageKey = existingKey
		}
	}
	if exists, _ := s.objects.Exists(r.Context(), packageKey); !exists {
		if err := s.objects.Put(r.Context(), packageKey, raw); err != nil {
			s.writeError(w, r, http.StatusInternalServerError, "storage_error", "failed to store publication package")
			return
		}
		newlyStoredKeys = append(newlyStoredKeys, packageKey)
	}

	var dbAssets []db.Asset
	for _, am := range parsed.Manifest.Assets {
		assetData := parsed.RawEntries[am.Path]
		ext := strings.ToLower(path.Ext(am.Path))
		assetKey := fmt.Sprintf("folio/assets/%s%s", am.SHA256, ext)
		if existingKey, found, err := s.store.FindAssetKeyBySHA256(r.Context(), am.SHA256); err == nil && found {
			if ok, _ := s.objects.Exists(r.Context(), existingKey); ok {
				assetKey = existingKey
			}
		}
		if exists, _ := s.objects.Exists(r.Context(), assetKey); !exists {
			if err := s.objects.Put(r.Context(), assetKey, assetData); err != nil {
				for _, k := range newlyStoredKeys {
					_ = s.objects.Delete(r.Context(), k)
				}
				s.writeError(w, r, http.StatusInternalServerError, "storage_error", "failed to store publication asset")
				return
			}
			newlyStoredKeys = append(newlyStoredKeys, assetKey)
		}
		dbAssets = append(dbAssets, db.Asset{
			ID:            newUUIDv4(),
			PublicationID: pubID,
			AssetID:       am.AssetID,
			ArchivePath:   am.Path,
			StorageKey:    assetKey,
			ContentType:   am.ContentType,
			SizeBytes:     am.SizeBytes,
			SHA256:        am.SHA256,
			CreatedAt:     now,
		})
	}

	pub := db.Publication{
		ID:               pubID,
		InstallationID:   inst.ID,
		EditionID:        parsed.Manifest.EditionID,
		Title:            parsed.Manifest.Title,
		Subtitle:         parsed.Manifest.Subtitle,
		AuthorName:       parsed.Manifest.AuthorName,
		VersionNumber:    parsed.Manifest.VersionNumber,
		ItemCount:        parsed.Manifest.ItemCount,
		PackageKey:       packageKey,
		PackageSizeBytes: parsed.SizeBytes,
		PackageSHA256:    parsed.SHA256Hex,
		CreatedAt:        now,
	}

	if err := s.store.CreatePublication(r.Context(), pub, dbAssets); err != nil {
		for _, k := range newlyStoredKeys {
			_ = s.objects.Delete(r.Context(), k)
		}
		s.writeError(w, r, http.StatusInternalServerError, "db_error", "failed to record publication")
		return
	}

	s.writeJSON(w, http.StatusCreated, pub)
}

func (s *Server) handleListPublications(w http.ResponseWriter, r *http.Request, inst *db.Installation) {
	pubs, err := s.store.ListPublicationsByInstallation(r.Context(), inst.ID)
	if err != nil {
		s.writeError(w, r, http.StatusInternalServerError, "db_error", "failed to list publications")
		return
	}
	if pubs == nil {
		pubs = []db.Publication{}
	}
	s.writeJSON(w, http.StatusOK, map[string]any{
		"publications": pubs,
	})
}

func (s *Server) handleDeletePublication(w http.ResponseWriter, r *http.Request, inst *db.Installation) {
	pubID := r.PathValue("id")
	pub, assets, err := s.store.DeletePublication(r.Context(), pubID, inst.ID)
	if err != nil {
		switch {
		case errors.Is(err, db.ErrNotFound):
			s.writeError(w, r, http.StatusNotFound, "not_found", "publication not found")
		case errors.Is(err, db.ErrForbidden):
			s.writeError(w, r, http.StatusForbidden, "forbidden", "you do not own this publication")
		default:
			s.writeError(w, r, http.StatusInternalServerError, "db_error", "failed to delete publication")
		}
		return
	}

	if refs, err := s.store.CountPackageKeyReferences(r.Context(), pub.PackageKey); err == nil && refs == 0 {
		_ = s.objects.Delete(r.Context(), pub.PackageKey)
	}
	for _, a := range assets {
		if refs, err := s.store.CountAssetKeyReferences(r.Context(), a.StorageKey); err == nil && refs == 0 {
			_ = s.objects.Delete(r.Context(), a.StorageKey)
		}
	}
	w.WriteHeader(http.StatusNoContent)
}

type createShareRequest struct {
	AccessLevel       string `json:"accessLevel"`
	Passcode          string `json:"passcode"`
	RecipientName     string `json:"recipientName"`
	DedicationMessage string `json:"dedicationMessage"`
	GiftCode          string `json:"giftCode"`
	ShowGiftCode      bool   `json:"showGiftCode"`
	ExpiresInDays     int    `json:"expiresInDays"`
	AllowDownload     *bool  `json:"allowDownload"`
}

func (s *Server) handleCreateShare(w http.ResponseWriter, r *http.Request, inst *db.Installation) {
	pubID := r.PathValue("id")
	pub, err := s.store.GetPublication(r.Context(), pubID)
	if err != nil {
		if errors.Is(err, db.ErrNotFound) {
			s.writeError(w, r, http.StatusNotFound, "not_found", "publication not found")
			return
		}
		s.writeError(w, r, http.StatusInternalServerError, "db_error", "failed to load publication")
		return
	}
	if pub.InstallationID != inst.ID {
		s.writeError(w, r, http.StatusForbidden, "forbidden", "you do not own this publication")
		return
	}

	var req createShareRequest
	if err := json.NewDecoder(io.LimitReader(r.Body, 64*1024)).Decode(&req); err != nil {
		s.writeError(w, r, http.StatusBadRequest, "invalid_json", "invalid request body")
		return
	}

	level := normalizeAccessLevel(req.AccessLevel)
	if level == "" {
		s.writeError(w, r, http.StatusBadRequest, "invalid_access_level", "accessLevel must be public, passcode, or private")
		return
	}

	shareID := randomToken(18)
	passcodeHash := ""
	if level == "passcode" {
		if strings.TrimSpace(req.Passcode) == "" {
			s.writeError(w, r, http.StatusBadRequest, "passcode_required", "passcode is required when accessLevel is passcode")
			return
		}
		passcodeHash = hashPasscode(shareID, req.Passcode)
	}

	now := time.Now().UTC()
	var expiresAt *time.Time
	if req.ExpiresInDays > 0 {
		t := now.Add(time.Duration(req.ExpiresInDays) * 24 * time.Hour)
		expiresAt = &t
	}
	allowDownload := true
	if req.AllowDownload != nil {
		allowDownload = *req.AllowDownload
	}

	policy := db.AccessPolicy{
		ID:           newUUIDv4(),
		AccessLevel:  level,
		PasscodeHash: passcodeHash,
		UpdatedAt:    now,
	}
	hasDedication := req.RecipientName != "" || req.DedicationMessage != "" || req.GiftCode != ""
	share := db.Share{
		ShareID:           shareID,
		PublicationID:     pub.ID,
		InstallationID:    inst.ID,
		AccessPolicyID:    policy.ID,
		AccessLevel:       level,
		PasscodeHash:      passcodeHash,
		RecipientName:     req.RecipientName,
		DedicationMessage: req.DedicationMessage,
		GiftCode:          req.GiftCode,
		ShowGiftCode:      req.ShowGiftCode,
		HasDedication:     hasDedication,
		AllowDownload:     allowDownload,
		IsRevoked:         false,
		ExpiresAt:         expiresAt,
		CreatedAt:         now,
	}

	if err := s.store.CreateShare(r.Context(), share, policy); err != nil {
		s.writeError(w, r, http.StatusInternalServerError, "db_error", "failed to create share")
		return
	}

	s.writeJSON(w, http.StatusCreated, s.toShareRecord(share))
}

func (s *Server) handleShareStatus(w http.ResponseWriter, r *http.Request) {
	shareID := r.PathValue("shareId")
	sh, err := s.store.GetShare(r.Context(), shareID)
	if err != nil {
		if errors.Is(err, db.ErrNotFound) {
			s.writeError(w, r, http.StatusNotFound, "not_found", "share not found")
			return
		}
		s.writeError(w, r, http.StatusInternalServerError, "db_error", "failed to query share")
		return
	}

	pub, err := s.store.GetPublication(r.Context(), sh.PublicationID)
	if err != nil {
		s.writeError(w, r, http.StatusNotFound, "not_found", "publication not found")
		return
	}

	isExpired := sh.ExpiresAt != nil && time.Now().UTC().After(*sh.ExpiresAt)
	var expiresAtStr any
	if sh.ExpiresAt != nil {
		expiresAtStr = sh.ExpiresAt.Format(time.RFC3339)
	}
	base := strings.TrimRight(s.cfg.Server.BaseURL, "/")
	s.writeJSON(w, http.StatusOK, map[string]any{
		"shareId":          sh.ShareID,
		"title":            pub.Title,
		"authorName":       pub.AuthorName,
		"versionNumber":    pub.VersionNumber,
		"accessLevel":      sh.AccessLevel,
		"requiresPasscode": sh.AccessLevel == "passcode",
		"allowDownload":    sh.AllowDownload,
		"isRevoked":        sh.IsRevoked,
		"isExpired":        isExpired,
		"expiresAt":        expiresAtStr,
		"webReaderUrl":     fmt.Sprintf("%s/s/%s", base, sh.ShareID),
		"createdAt":        sh.CreatedAt.Format(time.RFC3339),
	})
}

func (s *Server) resolveReadableSharePackage(w http.ResponseWriter, r *http.Request) (*db.Share, []byte, bool) {
	shareID := r.PathValue("shareId")
	sh, err := s.store.GetShare(r.Context(), shareID)
	if err != nil {
		if errors.Is(err, db.ErrNotFound) {
			s.writeError(w, r, http.StatusNotFound, "not_found", "share not found")
			return nil, nil, false
		}
		s.writeError(w, r, http.StatusInternalServerError, "db_error", "failed to query share")
		return nil, nil, false
	}

	if sh.IsRevoked {
		s.writeError(w, r, http.StatusGone, "share_revoked", "this share has been revoked")
		return nil, nil, false
	}
	if sh.ExpiresAt != nil && time.Now().UTC().After(*sh.ExpiresAt) {
		s.writeError(w, r, http.StatusGone, "share_expired", "this share has expired")
		return nil, nil, false
	}

	switch sh.AccessLevel {
	case "private":
		s.writeError(w, r, http.StatusForbidden, "forbidden", "this share is private")
		return nil, nil, false
	case "passcode":
		if sh.LockedUntil != nil && time.Now().UTC().Before(*sh.LockedUntil) {
			s.writeError(w, r, http.StatusTooManyRequests, "passcode_locked", "too many incorrect passcode attempts; try again later")
			return nil, nil, false
		}
		passcode := r.Header.Get("X-Share-Passcode")
		if passcode == "" {
			passcode = r.URL.Query().Get("passcode")
		}
		if passcode == "" {
			s.writeError(w, r, http.StatusUnauthorized, "passcode_required", "X-Share-Passcode header is required")
			return nil, nil, false
		}
		candidate := hashPasscode(sh.ShareID, passcode)
		if subtle.ConstantTimeCompare([]byte(candidate), []byte(sh.PasscodeHash)) != 1 {
			_, _, _ = s.store.RecordFailedPasscodeAttempt(r.Context(), sh.ShareID)
			s.writeError(w, r, http.StatusForbidden, "invalid_passcode", "invalid share passcode")
			return nil, nil, false
		}
		if sh.FailedPasscodeAttempts > 0 {
			_ = s.store.ResetPasscodeAttempts(r.Context(), sh.ShareID)
		}
	}

	pub, err := s.store.GetPublication(r.Context(), sh.PublicationID)
	if err != nil {
		s.writeError(w, r, http.StatusNotFound, "not_found", "publication not found")
		return nil, nil, false
	}

	pkgBytes, err := s.objects.Get(r.Context(), pub.PackageKey)
	if err != nil {
		s.writeError(w, r, http.StatusInternalServerError, "storage_error", "failed to load package")
		return nil, nil, false
	}

	if sh.HasDedication {
		ded := foliopkg.Dedication{
			SchemaVersion:     foliopkg.CurrentSchemaVersion,
			GiftID:            newUUIDv4(),
			GiftCode:          sh.GiftCode,
			RecipientName:     sh.RecipientName,
			DedicationMessage: sh.DedicationMessage,
			GiftDate:          sh.CreatedAt.UTC().Format(time.RFC3339),
			ShowGiftCode:      sh.ShowGiftCode,
		}
		pkgBytes, err = foliopkg.RebuildWithDedication(pkgBytes, ded)
		if err != nil {
			s.writeError(w, r, http.StatusInternalServerError, "package_error", "failed to build share dedication package")
			return nil, nil, false
		}
	}

	return sh, pkgBytes, true
}

func (s *Server) handleGetSharePackage(w http.ResponseWriter, r *http.Request) {
	sh, pkgBytes, ok := s.resolveReadableSharePackage(w, r)
	if !ok {
		return
	}
	if !sh.AllowDownload {
		s.writeError(w, r, http.StatusForbidden, "download_disabled", "downloading is disabled for this share")
		return
	}
	w.Header().Set("Content-Type", "application/vnd.folio+zip")
	w.Header().Set("Content-Disposition", fmt.Sprintf("attachment; filename=%q", sh.ShareID+".folio"))
	w.Header().Set("Cache-Control", "no-store")
	w.WriteHeader(http.StatusOK)
	_, _ = w.Write(pkgBytes)
}

func (s *Server) handleGetShareContent(w http.ResponseWriter, r *http.Request) {
	sh, pkgBytes, ok := s.resolveReadableSharePackage(w, r)
	if !ok {
		return
	}
	parsed, err := foliopkg.ParseAndValidate(pkgBytes)
	if err != nil {
		s.writeError(w, r, http.StatusInternalServerError, "package_error", "corrupted package")
		return
	}

	payload := map[string]any{
		"shareId":  sh.ShareID,
		"manifest": parsed.Manifest,
		"content":  json.RawMessage(parsed.RawEntries["content.json"]),
		"cover":    json.RawMessage(parsed.RawEntries["cover.json"]),
		"layout":   json.RawMessage(parsed.RawEntries["layout.json"]),
	}
	if ded, exists := parsed.RawEntries["dedication.json"]; exists {
		payload["dedication"] = json.RawMessage(ded)
	}
	w.Header().Set("Cache-Control", "no-store")
	s.writeJSON(w, http.StatusOK, payload)
}

func (s *Server) handleGetShareDownloadURL(w http.ResponseWriter, r *http.Request) {
	sh, pkgBytes, ok := s.resolveReadableSharePackage(w, r)
	if !ok {
		return
	}
	if !sh.AllowDownload {
		s.writeError(w, r, http.StatusForbidden, "download_disabled", "downloading is disabled for this share")
		return
	}

	if presigner, ok := s.objects.(storage.Presigner); ok {
		pub, err := s.store.GetPublication(r.Context(), sh.PublicationID)
		if err == nil {
			targetKey := pub.PackageKey
			if sh.HasDedication {
				targetKey = fmt.Sprintf("folio/temporary/share-%s.folio", sh.ShareID)
				if err := s.objects.Put(r.Context(), targetKey, pkgBytes); err != nil {
					s.writeError(w, r, http.StatusInternalServerError, "storage_error", "failed to stage temporary share package")
					return
				}
			}
			signedURL, expiresAt, err := presigner.PresignGetURL(r.Context(), targetKey, s.cfg.Storage.PresignTTL())
			if err == nil {
				w.Header().Set("Cache-Control", "no-store")
				s.writeJSON(w, http.StatusOK, map[string]any{
					"shareId":     sh.ShareID,
					"mode":        "presigned",
					"downloadUrl": signedURL,
					"expiresAt":   expiresAt.Format(time.RFC3339),
				})
				return
			}
		}
	}

	base := strings.TrimRight(s.cfg.Server.BaseURL, "/")
	w.Header().Set("Cache-Control", "no-store")
	s.writeJSON(w, http.StatusOK, map[string]any{
		"shareId":     sh.ShareID,
		"mode":        "proxy",
		"downloadUrl": fmt.Sprintf("%s/api/v1/shares/%s/package", base, sh.ShareID),
	})
}

type updateShareRequest struct {
	AccessLevel   string `json:"accessLevel"`
	Passcode      string `json:"passcode"`
	ExpiresInDays *int   `json:"expiresInDays"` // 0 = permanent, >0 = days from now
	AllowDownload *bool  `json:"allowDownload"`
}

func (s *Server) handleUpdateShare(w http.ResponseWriter, r *http.Request, inst *db.Installation) {
	shareID := r.PathValue("shareId")
	var req updateShareRequest
	if err := json.NewDecoder(io.LimitReader(r.Body, 16*1024)).Decode(&req); err != nil {
		s.writeError(w, r, http.StatusBadRequest, "invalid_json", "invalid request body")
		return
	}
	level := normalizeAccessLevel(req.AccessLevel)
	if level == "" {
		s.writeError(w, r, http.StatusBadRequest, "invalid_access_level", "accessLevel must be public, passcode, or private")
		return
	}
	passcodeHash := ""
	if level == "passcode" {
		if strings.TrimSpace(req.Passcode) == "" {
			s.writeError(w, r, http.StatusBadRequest, "passcode_required", "passcode is required when accessLevel is passcode")
			return
		}
		passcodeHash = hashPasscode(shareID, req.Passcode)
	}

	var expiresAt *time.Time
	updateExpiry := false
	if req.ExpiresInDays != nil {
		updateExpiry = true
		if *req.ExpiresInDays > 0 {
			t := time.Now().UTC().Add(time.Duration(*req.ExpiresInDays) * 24 * time.Hour)
			expiresAt = &t
		}
	}

	updated, err := s.store.UpdateShareSettings(r.Context(), shareID, inst.ID, level, passcodeHash, expiresAt, updateExpiry, req.AllowDownload)
	if err != nil {
		switch {
		case errors.Is(err, db.ErrNotFound):
			s.writeError(w, r, http.StatusNotFound, "not_found", "share not found")
		case errors.Is(err, db.ErrForbidden):
			s.writeError(w, r, http.StatusForbidden, "forbidden", "you do not own this share")
		default:
			s.writeError(w, r, http.StatusInternalServerError, "db_error", "failed to update share")
		}
		return
	}
	s.writeJSON(w, http.StatusOK, s.toShareRecord(*updated))
}

func (s *Server) handleListShares(w http.ResponseWriter, r *http.Request, inst *db.Installation) {
	items, err := s.store.ListSharesByInstallation(r.Context(), inst.ID)
	if err != nil {
		s.writeError(w, r, http.StatusInternalServerError, "db_error", "failed to list shares")
		return
	}
	records := make([]map[string]any, 0, len(items))
	for _, it := range items {
		rec := s.toShareRecord(it.Share)
		rec["publicationTitle"] = it.PublicationTitle
		rec["publicationAuthor"] = it.PublicationAuthor
		rec["publicationVersion"] = it.PublicationVersion
		records = append(records, rec)
	}
	s.writeJSON(w, http.StatusOK, map[string]any{"shares": records})
}

func (s *Server) handleGetShareAsset(w http.ResponseWriter, r *http.Request) {
	_, pkgBytes, ok := s.resolveReadableSharePackage(w, r)
	if !ok {
		return
	}
	assetName := r.PathValue("assetName")
	if assetName == "" || strings.Contains(assetName, "..") || strings.Contains(assetName, "/") {
		s.writeError(w, r, http.StatusBadRequest, "invalid_asset", "invalid asset path")
		return
	}
	parsed, err := foliopkg.ParseAndValidate(pkgBytes)
	if err != nil {
		s.writeError(w, r, http.StatusInternalServerError, "package_error", "corrupted package")
		return
	}
	assetPath := "assets/" + assetName
	raw, exists := parsed.RawEntries[assetPath]
	if !exists {
		s.writeError(w, r, http.StatusNotFound, "not_found", "asset not found")
		return
	}
	ct := "application/octet-stream"
	switch strings.ToLower(path.Ext(assetName)) {
	case ".png":
		ct = "image/png"
	case ".jpg", ".jpeg":
		ct = "image/jpeg"
	case ".webp":
		ct = "image/webp"
	}
	w.Header().Set("Content-Type", ct)
	w.Header().Set("Cache-Control", "no-store")
	w.WriteHeader(http.StatusOK)
	_, _ = w.Write(raw)
}

func (s *Server) handleReportShare(w http.ResponseWriter, r *http.Request) {
	shareID := r.PathValue("shareId")
	if _, err := s.store.GetShare(r.Context(), shareID); err != nil {
		s.writeError(w, r, http.StatusNotFound, "not_found", "share not found")
		return
	}
	var req struct {
		Reason string `json:"reason"`
	}
	if err := json.NewDecoder(io.LimitReader(r.Body, 4096)).Decode(&req); err != nil || strings.TrimSpace(req.Reason) == "" {
		s.writeError(w, r, http.StatusBadRequest, "invalid_reason", "reason is required")
		return
	}
	if err := s.store.CreateShareReport(r.Context(), newUUIDv4(), shareID, strings.TrimSpace(req.Reason)); err != nil {
		s.writeError(w, r, http.StatusInternalServerError, "db_error", "failed to submit report")
		return
	}
	s.writeJSON(w, http.StatusCreated, map[string]string{"status": "recorded"})
}

func (s *Server) handleAppleAppSiteAssociation(w http.ResponseWriter, _ *http.Request) {
	s.writeJSON(w, http.StatusOK, map[string]any{
		"applinks": map[string]any{
			"apps": []string{},
			"details": []map[string]any{
				{
					"appIDs": []string{"P5XP9MKCP2.com.folio.poetry.app"},
					"components": []map[string]any{
						{"/": "/s/*", "comment": "Folio shared poetry collection links"},
					},
				},
			},
		},
	})
}

func (s *Server) handleWebReader(w http.ResponseWriter, r *http.Request) {
	shareID := r.PathValue("shareId")
	base := strings.TrimRight(s.cfg.Server.BaseURL, "/")
	boot := webreader.BootstrapData{
		ShareID: shareID,
		APIBase: base,
	}

	sh, err := s.store.GetShare(r.Context(), shareID)
	if err != nil {
		boot.NotFound = true
		webreader.Render(w, http.StatusNotFound, boot)
		return
	}

	pub, err := s.store.GetPublication(r.Context(), sh.PublicationID)
	if err == nil {
		boot.Title = pub.Title
		boot.AuthorName = pub.AuthorName
		boot.VersionNumber = pub.VersionNumber
	}
	boot.RequiresPasscode = sh.AccessLevel == "passcode"
	boot.AllowDownload = sh.AllowDownload
	boot.IsRevoked = sh.IsRevoked
	boot.IsExpired = sh.ExpiresAt != nil && time.Now().UTC().After(*sh.ExpiresAt)

	status := http.StatusOK
	if boot.IsRevoked || boot.IsExpired {
		status = http.StatusGone
	}
	webreader.Render(w, status, boot)
}

func (s *Server) handleRevokeShare(w http.ResponseWriter, r *http.Request, inst *db.Installation) {
	shareID := r.PathValue("shareId")
	if err := s.store.RevokeShare(r.Context(), shareID, inst.ID); err != nil {
		switch {
		case errors.Is(err, db.ErrNotFound):
			s.writeError(w, r, http.StatusNotFound, "not_found", "share not found")
		case errors.Is(err, db.ErrForbidden):
			s.writeError(w, r, http.StatusForbidden, "forbidden", "you do not own this share")
		default:
			s.writeError(w, r, http.StatusInternalServerError, "db_error", "failed to revoke share")
		}
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

// MARK: - Middleware & Helpers

type authedHandler func(http.ResponseWriter, *http.Request, *db.Installation)

func (s *Server) requireAuth(next authedHandler) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		auth := r.Header.Get("Authorization")
		if !strings.HasPrefix(auth, "Bearer ") {
			s.writeError(w, r, http.StatusUnauthorized, "unauthorized", "missing bearer token")
			return
		}
		token := strings.TrimSpace(strings.TrimPrefix(auth, "Bearer "))
		if token == "" {
			s.writeError(w, r, http.StatusUnauthorized, "unauthorized", "empty bearer token")
			return
		}
		inst, err := s.store.FindInstallationByTokenHash(r.Context(), hashSecret(token))
		if err != nil {
			s.writeError(w, r, http.StatusUnauthorized, "unauthorized", "invalid installation token")
			return
		}
		next(w, r, inst)
	}
}

func (s *Server) withRequestID(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		reqID := r.Header.Get("X-Request-Id")
		if reqID == "" {
			reqID = randomToken(12)
		}
		w.Header().Set("X-Request-Id", reqID)
		ctx := logger.WithRequestID(r.Context(), reqID)
		next.ServeHTTP(w, r.WithContext(ctx))
	})
}

type statusRecorder struct {
	http.ResponseWriter
	status int
}

func (sr *statusRecorder) WriteHeader(code int) {
	sr.status = code
	sr.ResponseWriter.WriteHeader(code)
}

func (s *Server) withLogging(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		start := time.Now()
		rec := &statusRecorder{ResponseWriter: w, status: http.StatusOK}
		next.ServeHTTP(rec, r)
		// Privacy rule: never log poem bodies, passcodes, tokens, or dedication text.
		s.log.Info("http_request",
			"request_id", logger.RequestIDFromContext(r.Context()),
			"method", r.Method,
			"path", r.URL.Path,
			"status", rec.status,
			"duration_ms", time.Since(start).Milliseconds(),
		)
	})
}

func (s *Server) withRateLimit(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/healthz" {
			next.ServeHTTP(w, r)
			return
		}
		ip, _, err := net.SplitHostPort(r.RemoteAddr)
		if err != nil || ip == "" {
			ip = r.RemoteAddr
		}
		if !s.limiter.Allow(ip) {
			s.writeError(w, r, http.StatusTooManyRequests, "rate_limited", "too many requests")
			return
		}
		next.ServeHTTP(w, r)
	})
}

func (s *Server) writeJSON(w http.ResponseWriter, status int, payload any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(payload)
}

func (s *Server) writeError(w http.ResponseWriter, r *http.Request, status int, code, message string) {
	s.writeJSON(w, status, map[string]any{
		"code":      code,
		"message":   message,
		"requestId": logger.RequestIDFromContext(r.Context()),
	})
}

func (s *Server) toShareRecord(sh db.Share) map[string]any {
	base := strings.TrimRight(s.cfg.Server.BaseURL, "/")
	var revokedAt, expiresAt any
	if sh.RevokedAt != nil {
		revokedAt = sh.RevokedAt.Format(time.RFC3339)
	}
	if sh.ExpiresAt != nil {
		expiresAt = sh.ExpiresAt.Format(time.RFC3339)
	}
	isExpired := sh.ExpiresAt != nil && time.Now().UTC().After(*sh.ExpiresAt)
	return map[string]any{
		"shareId":          sh.ShareID,
		"publicationId":    sh.PublicationID,
		"accessLevel":      sh.AccessLevel,
		"requiresPasscode": sh.AccessLevel == "passcode",
		"recipientName":    sh.RecipientName,
		"hasDedication":    sh.HasDedication,
		"allowDownload":    sh.AllowDownload,
		"isRevoked":        sh.IsRevoked,
		"isExpired":        isExpired,
		"expiresAt":        expiresAt,
		"shareUrl":         fmt.Sprintf("%s/api/v1/shares/%s/package", base, sh.ShareID),
		"webReaderUrl":     fmt.Sprintf("%s/s/%s", base, sh.ShareID),
		"createdAt":        sh.CreatedAt.Format(time.RFC3339),
		"revokedAt":        revokedAt,
	}
}

func normalizeAccessLevel(raw string) string {
	switch strings.ToLower(strings.TrimSpace(raw)) {
	case "public":
		return "public"
	case "passcode":
		return "passcode"
	case "private":
		return "private"
	default:
		return ""
	}
}

func hashSecret(raw string) string {
	sum := sha256.Sum256([]byte(raw))
	return hex.EncodeToString(sum[:])
}

func hashPasscode(shareID, passcode string) string {
	sum := sha256.Sum256([]byte(shareID + ":" + passcode))
	return hex.EncodeToString(sum[:])
}

func randomToken(numBytes int) string {
	b := make([]byte, numBytes)
	_, _ = rand.Read(b)
	return base64.RawURLEncoding.EncodeToString(b)
}

func newUUIDv4() string {
	var b [16]byte
	_, _ = rand.Read(b[:])
	b[6] = (b[6] & 0x0f) | 0x40
	b[8] = (b[8] & 0x3f) | 0x80
	return fmt.Sprintf("%08x-%04x-%04x-%04x-%012x",
		b[0:4], b[4:6], b[6:8], b[8:10], b[10:16])
}

// MARK: - Token Bucket Rate Limiter

type bucket struct {
	tokens     float64
	lastRefill time.Time
}

type rateLimiter struct {
	mu          sync.Mutex
	ratePerSec  float64
	burst       float64
	buckets     map[string]*bucket
}

func newRateLimiter(requestsPerMinute, burst int) *rateLimiter {
	if requestsPerMinute <= 0 {
		requestsPerMinute = 120
	}
	if burst <= 0 {
		burst = 30
	}
	return &rateLimiter{
		ratePerSec: float64(requestsPerMinute) / 60.0,
		burst:      float64(burst),
		buckets:    make(map[string]*bucket),
	}
}

func (rl *rateLimiter) Allow(key string) bool {
	rl.mu.Lock()
	defer rl.mu.Unlock()

	now := time.Now()
	b, exists := rl.buckets[key]
	if !exists {
		rl.buckets[key] = &bucket{
			tokens:     rl.burst - 1,
			lastRefill: now,
		}
		return true
	}

	elapsed := now.Sub(b.lastRefill).Seconds()
	b.tokens = min(rl.burst, b.tokens+elapsed*rl.ratePerSec)
	b.lastRefill = now
	if b.tokens < 1.0 {
		return false
	}
	b.tokens -= 1.0
	return true
}
