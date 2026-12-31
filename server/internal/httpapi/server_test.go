package httpapi_test

import (
	"archive/zip"
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/shiver-light/folio/server/internal/config"
	"github.com/shiver-light/folio/server/internal/db"
	"github.com/shiver-light/folio/server/internal/foliopkg"
	"github.com/shiver-light/folio/server/internal/httpapi"
	"github.com/shiver-light/folio/server/internal/logger"
	"github.com/shiver-light/folio/server/internal/storage"
)

func setupTestServer(t *testing.T, rpm, burst int) (http.Handler, *bytes.Buffer) {
	t.Helper()
	ctx := context.Background()
	store, err := db.OpenSQLite(ctx, ":memory:")
	if err != nil {
		t.Fatalf("open sqlite: %v", err)
	}
	t.Cleanup(func() { _ = store.Close() })

	objects, err := storage.NewLocal(t.TempDir())
	if err != nil {
		t.Fatalf("open local storage: %v", err)
	}

	var logBuf bytes.Buffer
	log := logger.New("debug", "json", &logBuf)

	cfg := config.Default()
	cfg.RateLimit.RequestsPerMinute = rpm
	cfg.RateLimit.Burst = burst

	srv := httpapi.NewServer(cfg, store, objects, log)
	return srv.Handler(), &logBuf
}

func buildTestFolioPackage(t *testing.T, schemaVersion int, tamperChecksum bool, includeTraversal bool) []byte {
	t.Helper()
	poemBody := "  窗外的雪\n\n    落得很轻\nEnd of stanza"
	coverImg := []byte{0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x01}

	contentJSON, _ := json.Marshal(map[string]any{
		"schemaVersion": schemaVersion,
		"editionId":     "11111111-2222-3333-4444-555555555555",
		"items": []map[string]any{
			{
				"id":             "22222222-2222-3333-4444-555555555555",
				"sortOrder":      0,
				"nodeType":       "poem",
				"title":          "雪夜",
				"body":           poemBody,
				"epigraph":       "",
				"authorLocation": "北京",
			},
		},
	})
	coverJSON, _ := json.Marshal(map[string]any{
		"schemaVersion":       schemaVersion,
		"style":               map[string]any{"template": "minimalPaper"},
		"coverImageAssetPath": "assets/cover-image.png",
	})
	layoutJSON, _ := json.Marshal(map[string]any{
		"schemaVersion": schemaVersion,
		"style":         map[string]any{"bookTrimSize": "a5"},
	})

	sumHex := func(b []byte) string {
		s := sha256.Sum256(b)
		return hex.EncodeToString(s[:])
	}

	contentHash := sumHex(contentJSON)
	if tamperChecksum {
		contentHash = strings.Repeat("0", 64)
	}

	manifest := foliopkg.Manifest{
		Format:        foliopkg.FormatIdentifier,
		SchemaVersion: schemaVersion,
		PackageID:     "33333333-2222-3333-4444-555555555555",
		EditionID:     "11111111-2222-3333-4444-555555555555",
		VersionNumber: "v1.0",
		FinalizedAt:   time.Now().UTC().Format(time.RFC3339),
		PackagedAt:    time.Now().UTC().Format(time.RFC3339),
		Title:         "冬日书简",
		Subtitle:      "2026 诗选",
		AuthorName:    "林深",
		Summary:       "测试诗集",
		ItemCount:     1,
		HasDedication: false,
		Entries: []foliopkg.EntryChecksum{
			{Path: "content.json", SHA256: contentHash, SizeBytes: len(contentJSON), ContentType: "application/json"},
			{Path: "cover.json", SHA256: sumHex(coverJSON), SizeBytes: len(coverJSON), ContentType: "application/json"},
			{Path: "layout.json", SHA256: sumHex(layoutJSON), SizeBytes: len(layoutJSON), ContentType: "application/json"},
		},
		Assets: []foliopkg.AssetChecksum{
			{AssetID: "cover-image", Path: "assets/cover-image.png", SHA256: sumHex(coverImg), SizeBytes: len(coverImg), ContentType: "image/png"},
		},
	}
	manifestJSON, _ := json.Marshal(manifest)

	var buf bytes.Buffer
	zw := zip.NewWriter(&buf)
	writeFile := func(name string, data []byte) {
		w, err := zw.Create(name)
		if err != nil {
			t.Fatalf("create zip entry %s: %v", name, err)
		}
		_, _ = w.Write(data)
	}
	writeFile("manifest.json", manifestJSON)
	writeFile("content.json", contentJSON)
	writeFile("cover.json", coverJSON)
	writeFile("layout.json", layoutJSON)
	writeFile("assets/cover-image.png", coverImg)
	if includeTraversal {
		writeFile("../etc/passwd", []byte("root:x:0:0"))
	}
	_ = zw.Close()
	return buf.Bytes()
}

func registerInstallation(t *testing.T, h http.Handler) (string, string) {
	t.Helper()
	req := httptest.NewRequest(http.MethodPost, "/api/v1/installations/register", bytes.NewReader([]byte("{}")))
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	if rec.Code != http.StatusCreated {
		t.Fatalf("register status = %d, body = %s", rec.Code, rec.Body.String())
	}
	var out struct {
		InstallationID  string `json:"installationId"`
		ManagementToken string `json:"managementToken"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &out); err != nil {
		t.Fatalf("decode register: %v", err)
	}
	if out.InstallationID == "" || out.ManagementToken == "" {
		t.Fatalf("empty credentials returned")
	}
	return out.InstallationID, out.ManagementToken
}

func TestEndToEndUploadMultipleSharesRevocationIsolationAndPrivacyLogs(t *testing.T) {
	h, logBuf := setupTestServer(t, 600, 100)

	// Health check
	hReq := httptest.NewRequest(http.MethodGet, "/healthz", nil)
	hRec := httptest.NewRecorder()
	h.ServeHTTP(hRec, hReq)
	if hRec.Code != http.StatusOK {
		t.Fatalf("healthz = %d", hRec.Code)
	}

	_, tokenA := registerInstallation(t, h)
	_, tokenB := registerInstallation(t, h)

	pkgBytes := buildTestFolioPackage(t, 1, false, false)

	// Upload publication as Installation A
	upReq := httptest.NewRequest(http.MethodPost, "/api/v1/publications", bytes.NewReader(pkgBytes))
	upReq.Header.Set("Authorization", "Bearer "+tokenA)
	upRec := httptest.NewRecorder()
	h.ServeHTTP(upRec, upReq)
	if upRec.Code != http.StatusCreated {
		t.Fatalf("upload status = %d, body = %s", upRec.Code, upRec.Body.String())
	}
	var pub db.Publication
	if err := json.Unmarshal(upRec.Body.Bytes(), &pub); err != nil {
		t.Fatalf("decode pub: %v", err)
	}

	// Installation B cannot see A's publications or delete A's publication
	listBReq := httptest.NewRequest(http.MethodGet, "/api/v1/publications", nil)
	listBReq.Header.Set("Authorization", "Bearer "+tokenB)
	listBRec := httptest.NewRecorder()
	h.ServeHTTP(listBRec, listBReq)
	if strings.Contains(listBRec.Body.String(), pub.ID) {
		t.Fatalf("installation B should not see installation A's publication")
	}

	delBReq := httptest.NewRequest(http.MethodDelete, "/api/v1/publications/"+pub.ID, nil)
	delBReq.Header.Set("Authorization", "Bearer "+tokenB)
	delBRec := httptest.NewRecorder()
	h.ServeHTTP(delBRec, delBReq)
	if delBRec.Code != http.StatusForbidden {
		t.Fatalf("expected 403 deleting other installation's pub, got %d", delBRec.Code)
	}

	// Create two independent shares on the same publication
	createShare := func(payload string) string {
		req := httptest.NewRequest(http.MethodPost, "/api/v1/publications/"+pub.ID+"/shares", strings.NewReader(payload))
		req.Header.Set("Authorization", "Bearer "+tokenA)
		req.Header.Set("Content-Type", "application/json")
		rec := httptest.NewRecorder()
		h.ServeHTTP(rec, req)
		if rec.Code != http.StatusCreated {
			t.Fatalf("create share status = %d, body = %s", rec.Code, rec.Body.String())
		}
		var out struct {
			ShareID string `json:"shareId"`
		}
		_ = json.Unmarshal(rec.Body.Bytes(), &out)
		return out.ShareID
	}

	sharePublic := createShare(`{"accessLevel":"public","recipientName":"致远","dedicationMessage":"SECRET_DEDICATION_ALPHA"}`)
	sharePass := createShare(`{"accessLevel":"passcode","passcode":"1234","recipientName":"清风","dedicationMessage":"SECRET_DEDICATION_BETA"}`)

	// Read public share package & verify dedication + poem indentation + asset preserved
	pkgReq := httptest.NewRequest(http.MethodGet, "/api/v1/shares/"+sharePublic+"/package", nil)
	pkgRec := httptest.NewRecorder()
	h.ServeHTTP(pkgRec, pkgReq)
	if pkgRec.Code != http.StatusOK {
		t.Fatalf("public share package = %d, body = %s", pkgRec.Code, pkgRec.Body.String())
	}
	parsed, err := foliopkg.ParseAndValidate(pkgRec.Body.Bytes())
	if err != nil {
		t.Fatalf("downloaded .folio failed validation: %v", err)
	}
	if !parsed.Manifest.HasDedication || !strings.Contains(string(parsed.RawEntries["dedication.json"]), "SECRET_DEDICATION_ALPHA") {
		t.Fatalf("expected dedication.json in public share package")
	}
	if !strings.Contains(string(parsed.RawEntries["content.json"]), `  窗外的雪\n\n    落得很轻`) {
		t.Fatalf("poem whitespace/indentation was not preserved: %s", string(parsed.RawEntries["content.json"]))
	}

	// Passcode share enforcement
	noPassReq := httptest.NewRequest(http.MethodGet, "/api/v1/shares/"+sharePass+"/package", nil)
	noPassRec := httptest.NewRecorder()
	h.ServeHTTP(noPassRec, noPassReq)
	if noPassRec.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 without passcode, got %d", noPassRec.Code)
	}

	badPassReq := httptest.NewRequest(http.MethodGet, "/api/v1/shares/"+sharePass+"/package", nil)
	badPassReq.Header.Set("X-Share-Passcode", "wrong")
	badPassRec := httptest.NewRecorder()
	h.ServeHTTP(badPassRec, badPassReq)
	if badPassRec.Code != http.StatusForbidden {
		t.Fatalf("expected 403 with wrong passcode, got %d", badPassRec.Code)
	}

	okPassReq := httptest.NewRequest(http.MethodGet, "/api/v1/shares/"+sharePass+"/content", nil)
	okPassReq.Header.Set("X-Share-Passcode", "1234")
	okPassRec := httptest.NewRecorder()
	h.ServeHTTP(okPassRec, okPassReq)
	if okPassRec.Code != http.StatusOK || !strings.Contains(okPassRec.Body.String(), "SECRET_DEDICATION_BETA") {
		t.Fatalf("expected 200 with dedication beta, got %d: %s", okPassRec.Code, okPassRec.Body.String())
	}

	// Installation B cannot revoke A's share
	revBReq := httptest.NewRequest(http.MethodPost, "/api/v1/shares/"+sharePublic+"/revoke", nil)
	revBReq.Header.Set("Authorization", "Bearer "+tokenB)
	revBRec := httptest.NewRecorder()
	h.ServeHTTP(revBRec, revBReq)
	if revBRec.Code != http.StatusForbidden {
		t.Fatalf("expected 403 revoking other's share, got %d", revBRec.Code)
	}

	// Installation A revokes sharePublic -> immediate 410 Gone
	revAReq := httptest.NewRequest(http.MethodPost, "/api/v1/shares/"+sharePublic+"/revoke", nil)
	revAReq.Header.Set("Authorization", "Bearer "+tokenA)
	revARec := httptest.NewRecorder()
	h.ServeHTTP(revARec, revAReq)
	if revARec.Code != http.StatusNoContent {
		t.Fatalf("expected 204 on revoke, got %d", revARec.Code)
	}

	afterRevReq := httptest.NewRequest(http.MethodGet, "/api/v1/shares/"+sharePublic+"/package", nil)
	afterRevRec := httptest.NewRecorder()
	h.ServeHTTP(afterRevRec, afterRevReq)
	if afterRevRec.Code != http.StatusGone {
		t.Fatalf("expected 410 Gone after revoke, got %d", afterRevRec.Code)
	}

	// Verify privacy: poem bodies and private dedications were never logged
	logs := logBuf.String()
	if strings.Contains(logs, "窗外的雪") || strings.Contains(logs, "SECRET_DEDICATION_ALPHA") || strings.Contains(logs, "SECRET_DEDICATION_BETA") {
		t.Fatalf("sensitive poem body or dedication leaked into server logs: %s", logs)
	}
}

func TestSecurityPackageRejectionsAndRateLimiting(t *testing.T) {
	h, _ := setupTestServer(t, 60, 10)
	_, token := registerInstallation(t, h)

	cases := []struct {
		name string
		data []byte
	}{
		{"path_traversal", buildTestFolioPackage(t, 1, false, true)},
		{"tampered_checksum", buildTestFolioPackage(t, 1, true, false)},
		{"unsupported_schema", buildTestFolioPackage(t, 99, false, false)},
		{"corrupt_zip", []byte("not-a-zip")},
	}

	for _, tc := range cases {
		req := httptest.NewRequest(http.MethodPost, "/api/v1/publications", bytes.NewReader(tc.data))
		req.Header.Set("Authorization", "Bearer "+token)
		req.RemoteAddr = "10.0.0.1:1234"
		rec := httptest.NewRecorder()
		h.ServeHTTP(rec, req)
		if rec.Code != http.StatusBadRequest {
			t.Fatalf("%s: expected 400 Bad Request, got %d (%s)", tc.name, rec.Code, rec.Body.String())
		}
	}

	// Rate limit check from a fresh IP with burst=10
	var hit429 bool
	for i := 0; i < 15; i++ {
		req := httptest.NewRequest(http.MethodGet, "/api/v1/publications", nil)
		req.Header.Set("Authorization", "Bearer "+token)
		req.RemoteAddr = "192.168.1.99:5555"
		rec := httptest.NewRecorder()
		h.ServeHTTP(rec, req)
		if rec.Code == http.StatusTooManyRequests {
			hit429 = true
			break
		}
	}
	if !hit429 {
		t.Fatalf("expected rate limiter to return 429 Too Many Requests after burst")
	}
}

func TestDeduplicationReferenceCheckedDeleteAndPresignedDownloadURL(t *testing.T) {
	ctx := context.Background()
	store, err := db.OpenSQLite(ctx, ":memory:")
	if err != nil {
		t.Fatalf("open sqlite: %v", err)
	}
	defer func() { _ = store.Close() }()

	// Mock COS backend using httptest.Server
	cosObjects := make(map[string][]byte)
	cosSrv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.Method {
		case http.MethodPut:
			var buf bytes.Buffer
			_, _ = buf.ReadFrom(r.Body)
			cosObjects[r.URL.Path] = buf.Bytes()
			w.WriteHeader(http.StatusOK)
		case http.MethodGet:
			data, ok := cosObjects[r.URL.Path]
			if !ok {
				w.WriteHeader(http.StatusNotFound)
				return
			}
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write(data)
		case http.MethodHead:
			if _, ok := cosObjects[r.URL.Path]; !ok {
				w.WriteHeader(http.StatusNotFound)
				return
			}
			w.WriteHeader(http.StatusOK)
		case http.MethodDelete:
			delete(cosObjects, r.URL.Path)
			w.WriteHeader(http.StatusNoContent)
		}
	}))
	defer cosSrv.Close()

	cos, err := storage.NewTencentCOS(storage.COSConfig{
		Bucket:    "folio-test",
		Region:    "ap-shanghai",
		SecretID:  "AKID_TEST",
		SecretKey: "SECRET_TEST",
		Prefix:    "folio",
		Endpoint:  cosSrv.URL,
	})
	if err != nil {
		t.Fatalf("NewTencentCOS: %v", err)
	}

	cfg := config.Default()
	cfg.RateLimit.RequestsPerMinute = 600
	cfg.RateLimit.Burst = 100
	log := logger.New("info", "json", &bytes.Buffer{})
	h := httpapi.NewServer(cfg, store, cos, log).Handler()

	_, token := registerInstallation(t, h)
	pkgBytes := buildTestFolioPackage(t, 1, false, false)

	upload := func() db.Publication {
		req := httptest.NewRequest(http.MethodPost, "/api/v1/publications", bytes.NewReader(pkgBytes))
		req.Header.Set("Authorization", "Bearer "+token)
		rec := httptest.NewRecorder()
		h.ServeHTTP(rec, req)
		if rec.Code != http.StatusCreated {
			t.Fatalf("upload status = %d: %s", rec.Code, rec.Body.String())
		}
		var pub db.Publication
		_ = json.Unmarshal(rec.Body.Bytes(), &pub)
		return pub
	}

	pub1 := upload()
	pub2 := upload()

	// Deduplication: 1 package + 1 cover asset = 2 objects in COS (not 4)
	if len(cosObjects) != 2 {
		t.Fatalf("expected 2 deduplicated objects in COS, got %d", len(cosObjects))
	}

	// Create a share on pub2 and verify presigned download-url
	shReq := httptest.NewRequest(http.MethodPost, "/api/v1/publications/"+pub2.ID+"/shares", strings.NewReader(`{"accessLevel":"public"}`))
	shReq.Header.Set("Authorization", "Bearer "+token)
	shReq.Header.Set("Content-Type", "application/json")
	shRec := httptest.NewRecorder()
	h.ServeHTTP(shRec, shReq)
	var shOut struct {
		ShareID string `json:"shareId"`
	}
	_ = json.Unmarshal(shRec.Body.Bytes(), &shOut)

	dlReq := httptest.NewRequest(http.MethodGet, "/api/v1/shares/"+shOut.ShareID+"/download-url", nil)
	dlRec := httptest.NewRecorder()
	h.ServeHTTP(dlRec, dlReq)
	if dlRec.Code != http.StatusOK || !strings.Contains(dlRec.Body.String(), `"mode":"presigned"`) {
		t.Fatalf("expected presigned download-url, got %d: %s", dlRec.Code, dlRec.Body.String())
	}

	// Revoke share -> download-url immediately returns 410 Gone
	revReq := httptest.NewRequest(http.MethodPost, "/api/v1/shares/"+shOut.ShareID+"/revoke", nil)
	revReq.Header.Set("Authorization", "Bearer "+token)
	revRec := httptest.NewRecorder()
	h.ServeHTTP(revRec, revReq)
	if revRec.Code != http.StatusNoContent {
		t.Fatalf("revoke = %d", revRec.Code)
	}
	dlAfterReq := httptest.NewRequest(http.MethodGet, "/api/v1/shares/"+shOut.ShareID+"/download-url", nil)
	dlAfterRec := httptest.NewRecorder()
	h.ServeHTTP(dlAfterRec, dlAfterReq)
	if dlAfterRec.Code != http.StatusGone {
		t.Fatalf("expected 410 Gone on download-url after revoke, got %d", dlAfterRec.Code)
	}

	// Delete pub1 -> shared blobs MUST remain because pub2 still references them
	del1 := httptest.NewRequest(http.MethodDelete, "/api/v1/publications/"+pub1.ID, nil)
	del1.Header.Set("Authorization", "Bearer "+token)
	del1Rec := httptest.NewRecorder()
	h.ServeHTTP(del1Rec, del1)
	if del1Rec.Code != http.StatusNoContent {
		t.Fatalf("delete pub1 = %d", del1Rec.Code)
	}
	if len(cosObjects) != 2 {
		t.Fatalf("shared COS objects were prematurely deleted! remaining=%d", len(cosObjects))
	}

	// Delete pub2 -> no remaining references, blobs are cleaned up
	del2 := httptest.NewRequest(http.MethodDelete, "/api/v1/publications/"+pub2.ID, nil)
	del2.Header.Set("Authorization", "Bearer "+token)
	del2Rec := httptest.NewRecorder()
	h.ServeHTTP(del2Rec, del2)
	if del2Rec.Code != http.StatusNoContent {
		t.Fatalf("delete pub2 = %d", del2Rec.Code)
	}
	if len(cosObjects) != 0 {
		t.Fatalf("expected 0 COS objects after last reference deleted, got %d", len(cosObjects))
	}
}

func TestWebReaderDownloadDisabledExpiryLockoutAndListing(t *testing.T) {
	h, _ := setupTestServer(t, 600, 100)
	_, token := registerInstallation(t, h)
	pkgBytes := buildTestFolioPackage(t, 1, false, false)

	upReq := httptest.NewRequest(http.MethodPost, "/api/v1/publications", bytes.NewReader(pkgBytes))
	upReq.Header.Set("Authorization", "Bearer "+token)
	upRec := httptest.NewRecorder()
	h.ServeHTTP(upRec, upReq)
	var pub db.Publication
	_ = json.Unmarshal(upRec.Body.Bytes(), &pub)

	// Create passcode share with allowDownload=false and 7-day expiry
	shReq := httptest.NewRequest(
		http.MethodPost,
		"/api/v1/publications/"+pub.ID+"/shares",
		strings.NewReader(`{"accessLevel":"passcode","passcode":"9999","recipientName":"友人","dedicationMessage":"PRIVATE_DEDICATION_TEXT","expiresInDays":7,"allowDownload":false}`),
	)
	shReq.Header.Set("Authorization", "Bearer "+token)
	shReq.Header.Set("Content-Type", "application/json")
	shRec := httptest.NewRecorder()
	h.ServeHTTP(shRec, shReq)
	if shRec.Code != http.StatusCreated {
		t.Fatalf("create share = %d: %s", shRec.Code, shRec.Body.String())
	}
	var sh struct {
		ShareID      string `json:"shareId"`
		WebReaderURL string `json:"webReaderUrl"`
	}
	_ = json.Unmarshal(shRec.Body.Bytes(), &sh)
	if !strings.HasSuffix(sh.WebReaderURL, "/s/"+sh.ShareID) {
		t.Fatalf("unexpected webReaderUrl: %s", sh.WebReaderURL)
	}

	// Web Reader HTML should render with noindex and NOT leak private dedication in OG tags
	webReq := httptest.NewRequest(http.MethodGet, "/s/"+sh.ShareID, nil)
	webRec := httptest.NewRecorder()
	h.ServeHTTP(webRec, webReq)
	if webRec.Code != http.StatusOK || !strings.Contains(webRec.Body.String(), "冬日书简") {
		t.Fatalf("web reader = %d", webRec.Code)
	}
	if strings.Contains(webRec.Body.String(), "PRIVATE_DEDICATION_TEXT") {
		t.Fatalf("private dedication leaked into initial HTML bootstrap")
	}

	// Missing share returns 404 Web Reader page
	notFoundReq := httptest.NewRequest(http.MethodGet, "/s/nonexistent-id", nil)
	notFoundRec := httptest.NewRecorder()
	h.ServeHTTP(notFoundRec, notFoundReq)
	if notFoundRec.Code != http.StatusNotFound {
		t.Fatalf("expected 404 for unknown share, got %d", notFoundRec.Code)
	}

	// List shares for installation
	listReq := httptest.NewRequest(http.MethodGet, "/api/v1/shares", nil)
	listReq.Header.Set("Authorization", "Bearer "+token)
	listRec := httptest.NewRecorder()
	h.ServeHTTP(listRec, listReq)
	if listRec.Code != http.StatusOK || !strings.Contains(listRec.Body.String(), sh.ShareID) {
		t.Fatalf("list shares = %d: %s", listRec.Code, listRec.Body.String())
	}

	// Authorized asset proxy works with valid passcode; download-disabled blocks /package
	assetReq := httptest.NewRequest(http.MethodGet, "/api/v1/shares/"+sh.ShareID+"/assets/cover-image.png", nil)
	assetReq.Header.Set("X-Share-Passcode", "9999")
	assetRec := httptest.NewRecorder()
	h.ServeHTTP(assetRec, assetReq)
	if assetRec.Code != http.StatusOK {
		t.Fatalf("authorized asset = %d", assetRec.Code)
	}

	dlDisabledReq := httptest.NewRequest(http.MethodGet, "/api/v1/shares/"+sh.ShareID+"/package", nil)
	dlDisabledReq.Header.Set("X-Share-Passcode", "9999")
	dlDisabledRec := httptest.NewRecorder()
	h.ServeHTTP(dlDisabledRec, dlDisabledReq)
	if dlDisabledRec.Code != http.StatusForbidden {
		t.Fatalf("expected 403 when allowDownload=false, got %d", dlDisabledRec.Code)
	}

	// Passcode brute-force lockout after 5 wrong attempts
	for i := 0; i < 5; i++ {
		badReq := httptest.NewRequest(http.MethodGet, "/api/v1/shares/"+sh.ShareID+"/content", nil)
		badReq.Header.Set("X-Share-Passcode", "0000")
		badRec := httptest.NewRecorder()
		h.ServeHTTP(badRec, badReq)
		if badRec.Code != http.StatusForbidden {
			t.Fatalf("attempt %d: expected 403, got %d", i+1, badRec.Code)
		}
	}
	lockedReq := httptest.NewRequest(http.MethodGet, "/api/v1/shares/"+sh.ShareID+"/content", nil)
	lockedReq.Header.Set("X-Share-Passcode", "9999")
	lockedRec := httptest.NewRecorder()
	h.ServeHTTP(lockedRec, lockedReq)
	if lockedRec.Code != http.StatusTooManyRequests {
		t.Fatalf("expected 429 passcode_locked even with right passcode during lockout, got %d", lockedRec.Code)
	}

	// Report share & Universal Links AASA
	repReq := httptest.NewRequest(http.MethodPost, "/api/v1/shares/"+sh.ShareID+"/report", strings.NewReader(`{"reason":"test report"}`))
	repRec := httptest.NewRecorder()
	h.ServeHTTP(repRec, repReq)
	if repRec.Code != http.StatusCreated {
		t.Fatalf("report = %d", repRec.Code)
	}
	aasaReq := httptest.NewRequest(http.MethodGet, "/.well-known/apple-app-site-association", nil)
	aasaRec := httptest.NewRecorder()
	h.ServeHTTP(aasaRec, aasaReq)
	if aasaRec.Code != http.StatusOK || !strings.Contains(aasaRec.Body.String(), "/s/*") {
		t.Fatalf("AASA = %d: %s", aasaRec.Code, aasaRec.Body.String())
	}
}
