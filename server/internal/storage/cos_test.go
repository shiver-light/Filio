package storage_test

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/shiver-light/folio/server/internal/storage"
)

func TestTencentCOSStoragePutGetExistsDeleteRetryAndPresign(t *testing.T) {
	var mu sync.Mutex
	objects := make(map[string][]byte)
	shaMeta := make(map[string]string)
	putAttempts := 0
	var lastAuth string

	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		mu.Lock()
		defer mu.Unlock()

		// Validate signature query param on presigned URL or Authorization header on API calls
		if r.URL.Query().Get("sign") == "" {
			auth := r.Header.Get("Authorization")
			if !strings.Contains(auth, "q-sign-algorithm=sha1") || !strings.Contains(auth, "q-signature=") {
				w.WriteHeader(http.StatusUnauthorized)
				return
			}
			lastAuth = auth
		}

		// Enforce folio/ prefix isolation
		if !strings.HasPrefix(r.URL.Path, "/folio/") {
			w.WriteHeader(http.StatusForbidden)
			return
		}

		switch r.Method {
		case http.MethodPut:
			putAttempts++
			if putAttempts == 1 {
				// Simulate transient COS 503 to verify retry logic
				w.WriteHeader(http.StatusServiceUnavailable)
				return
			}
			if r.Header.Get("x-cos-acl") != "private" {
				w.WriteHeader(http.StatusBadRequest)
				return
			}
			body, _ := io.ReadAll(r.Body)
			objects[r.URL.Path] = body
			shaMeta[r.URL.Path] = r.Header.Get("x-cos-meta-sha256")
			w.WriteHeader(http.StatusOK)
		case http.MethodGet:
			data, ok := objects[r.URL.Path]
			if !ok {
				w.WriteHeader(http.StatusNotFound)
				return
			}
			if meta, has := shaMeta[r.URL.Path]; has {
				w.Header().Set("x-cos-meta-sha256", meta)
			}
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write(data)
		case http.MethodHead:
			if _, ok := objects[r.URL.Path]; !ok {
				w.WriteHeader(http.StatusNotFound)
				return
			}
			w.WriteHeader(http.StatusOK)
		case http.MethodDelete:
			delete(objects, r.URL.Path)
			delete(shaMeta, r.URL.Path)
			w.WriteHeader(http.StatusNoContent)
		}
	}))
	defer srv.Close()

	cos, err := storage.NewTencentCOS(storage.COSConfig{
		Bucket:     "folio-test-1250000000",
		Region:     "ap-shanghai",
		SecretID:   "AKID_TEST_ID",
		SecretKey:  "TEST_SECRET_KEY",
		Prefix:     "folio",
		Endpoint:   srv.URL,
		ACL:        "private",
		MaxRetries: 2,
		RetryDelay: 5 * time.Millisecond,
	})
	if err != nil {
		t.Fatalf("NewTencentCOS: %v", err)
	}

	ctx := context.Background()
	payload := []byte("folio-binary-payload")
	key := "publications/abc123.folio"

	// Put (succeeds after 1st 503 retry)
	if err := cos.Put(ctx, key, payload); err != nil {
		t.Fatalf("Put failed: %v", err)
	}
	if putAttempts != 2 {
		t.Fatalf("expected 2 PUT attempts (1 retry), got %d", putAttempts)
	}
	if !strings.Contains(lastAuth, "q-ak=AKID_TEST_ID") {
		t.Fatalf("missing q-ak in Authorization: %s", lastAuth)
	}

	// Exists & Get
	exists, err := cos.Exists(ctx, key)
	if err != nil || !exists {
		t.Fatalf("expected Exists=true, got %v, err=%v", exists, err)
	}
	got, err := cos.Get(ctx, key)
	if err != nil || string(got) != string(payload) {
		t.Fatalf("Get mismatch: %q, err=%v", string(got), err)
	}

	// Verify SHA-256 tamper detection on Get
	mu.Lock()
	sum := sha256.Sum256([]byte("other"))
	shaMeta["/folio/publications/abc123.folio"] = hex.EncodeToString(sum[:])
	mu.Unlock()
	if _, err := cos.Get(ctx, key); err == nil {
		t.Fatalf("expected integrity mismatch error when x-cos-meta-sha256 differs")
	}

	// Presigned URL generation & fetch without exposing SecretKey
	signedURL, expiresAt, err := cos.PresignGetURL(ctx, key, 5*time.Minute)
	if err != nil {
		t.Fatalf("PresignGetURL: %v", err)
	}
	if expiresAt.Before(time.Now().UTC()) {
		t.Fatalf("expected future expiry")
	}
	if strings.Contains(signedURL, "TEST_SECRET_KEY") {
		t.Fatalf("SecretKey leaked in presigned URL")
	}
	resp, err := http.Get(signedURL)
	if err != nil {
		t.Fatalf("GET presigned URL: %v", err)
	}
	_ = resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("presigned GET status = %d", resp.StatusCode)
	}

	// Path traversal rejection
	if err := cos.Put(ctx, "../escape.txt", payload); err == nil {
		t.Fatalf("expected error on path traversal key")
	}

	// Delete
	if err := cos.Delete(ctx, key); err != nil {
		t.Fatalf("Delete: %v", err)
	}
	exists, err = cos.Exists(ctx, key)
	if err != nil || exists {
		t.Fatalf("expected Exists=false after Delete, got %v, err=%v", exists, err)
	}
}

func TestLiveTencentCOSIfConfigured(t *testing.T) {
	bucket := os.Getenv("FOLIO_COS_BUCKET")
	region := os.Getenv("FOLIO_COS_REGION")
	secretID := os.Getenv("FOLIO_COS_SECRET_ID")
	secretKey := os.Getenv("FOLIO_COS_SECRET_KEY")
	if bucket == "" || region == "" || secretID == "" || secretKey == "" {
		t.Skip("FOLIO_COS_* env vars not set; skipping live COS test")
	}

	cos, err := storage.NewTencentCOS(storage.COSConfig{
		Bucket:    bucket,
		Region:    region,
		Prefix:    "folio",
		SecretID:  secretID,
		SecretKey: secretKey,
	})
	if err != nil {
		t.Fatalf("NewTencentCOS: %v", err)
	}

	ctx := context.Background()
	key := "temporary/phase62-live-probe.txt"
	payload := []byte("folio-phase-6.2-live-cos-probe")

	if err := cos.Put(ctx, key, payload); err != nil {
		t.Fatalf("live COS Put: %v", err)
	}
	t.Cleanup(func() { _ = cos.Delete(context.Background(), key) })

	got, err := cos.Get(ctx, key)
	if err != nil || string(got) != string(payload) {
		t.Fatalf("live COS Get: err=%v, got=%q", err, string(got))
	}

	signedURL, _, err := cos.PresignGetURL(ctx, key, 2*time.Minute)
	if err != nil {
		t.Fatalf("live COS PresignGetURL: %v", err)
	}
	resp, err := http.Get(signedURL)
	if err != nil {
		t.Fatalf("live COS presigned GET: %v", err)
	}
	body, _ := io.ReadAll(resp.Body)
	_ = resp.Body.Close()
	if resp.StatusCode != http.StatusOK || string(body) != string(payload) {
		t.Fatalf("live COS presigned GET status=%d body=%q", resp.StatusCode, string(body))
	}
}
