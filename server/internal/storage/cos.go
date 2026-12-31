package storage

import (
	"bytes"
	"context"
	"crypto/hmac"
	"crypto/sha1"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"path"
	"sort"
	"strings"
	"time"
)

// COSConfig configures TencentCloud COS access without hardcoding credentials.
type COSConfig struct {
	Bucket     string
	Region     string
	SecretID   string
	SecretKey  string
	Prefix     string // e.g. "folio/"
	Endpoint   string // optional override (for custom domain or httptest server)
	ACL        string // optional x-cos-acl header (e.g. "private"); leave empty when CAM policy lacks PutObjectACL
	MaxRetries int
	RetryDelay time.Duration
	HTTPClient *http.Client
}

// TencentCOSStorage implements ObjectStorage and Presigner using Tencent Cloud COS XML/REST API
// with COS v5 HMAC-SHA1 request signing and strict prefix isolation.
type TencentCOSStorage struct {
	bucket     string
	region     string
	secretID   string
	secretKey  string
	prefix     string
	acl        string
	baseURL    *url.URL
	maxRetries int
	retryDelay time.Duration
	client     *http.Client
	nowFunc    func() time.Time
}

func NewTencentCOS(cfg COSConfig) (*TencentCOSStorage, error) {
	if strings.TrimSpace(cfg.Bucket) == "" {
		return nil, errors.New("COS bucket is required")
	}
	if strings.TrimSpace(cfg.Region) == "" {
		return nil, errors.New("COS region is required")
	}
	if strings.TrimSpace(cfg.SecretID) == "" || strings.TrimSpace(cfg.SecretKey) == "" {
		return nil, errors.New("COS SecretID and SecretKey are required")
	}

	rawEndpoint := strings.TrimSpace(cfg.Endpoint)
	if rawEndpoint == "" {
		rawEndpoint = fmt.Sprintf("https://%s.cos.%s.myqcloud.com", cfg.Bucket, cfg.Region)
	}
	parsed, err := url.Parse(rawEndpoint)
	if err != nil {
		return nil, fmt.Errorf("invalid COS endpoint %q: %w", rawEndpoint, err)
	}

	prefix := strings.Trim(cfg.Prefix, "/")
	if prefix == "" {
		prefix = "folio"
	}

	retries := cfg.MaxRetries
	if retries <= 0 {
		retries = 2
	}
	retryDelay := cfg.RetryDelay
	if retryDelay <= 0 {
		retryDelay = 200 * time.Millisecond
	}
	client := cfg.HTTPClient
	if client == nil {
		client = &http.Client{Timeout: 30 * time.Second}
	}

	return &TencentCOSStorage{
		bucket:     cfg.Bucket,
		region:     cfg.Region,
		secretID:   cfg.SecretID,
		secretKey:  cfg.SecretKey,
		prefix:     prefix,
		acl:        strings.TrimSpace(cfg.ACL),
		baseURL:    parsed,
		maxRetries: retries,
		retryDelay: retryDelay,
		client:     client,
		nowFunc:    func() time.Time { return time.Now().UTC() },
	}, nil
}

func (c *TencentCOSStorage) objectPath(key string) (string, error) {
	clean := path.Clean("/" + strings.TrimSpace(key))
	if strings.Contains(key, "..") || strings.Contains(key, "\\") || strings.ContainsRune(key, 0) {
		return "", fmt.Errorf("unsafe COS key: %q", key)
	}
	trimmed := strings.TrimPrefix(clean, "/")
	if trimmed == "" || trimmed == "." {
		return "", fmt.Errorf("empty COS key")
	}
	if trimmed == c.prefix || strings.HasPrefix(trimmed, c.prefix+"/") {
		return "/" + trimmed, nil
	}
	return "/" + c.prefix + "/" + trimmed, nil
}

func (c *TencentCOSStorage) Put(ctx context.Context, key string, data []byte) error {
	objPath, err := c.objectPath(key)
	if err != nil {
		return err
	}
	sum := sha256.Sum256(data)
	expectedHex := hex.EncodeToString(sum[:])

	var lastErr error
	for attempt := 0; attempt <= c.maxRetries; attempt++ {
		if attempt > 0 {
			select {
			case <-ctx.Done():
				return ctx.Err()
			case <-time.After(c.retryDelay * time.Duration(attempt)):
			}
		}

		headers := map[string]string{
			"x-cos-meta-sha256": expectedHex,
			"content-type":      "application/octet-stream",
		}
		if c.acl != "" {
			headers["x-cos-acl"] = c.acl
		}
		req, err := c.newSignedRequest(ctx, http.MethodPut, objPath, bytes.NewReader(data), headers)
		if err != nil {
			return err
		}
		req.ContentLength = int64(len(data))

		resp, err := c.client.Do(req)
		if err != nil {
			lastErr = err
			continue
		}
		errBody, _ := io.ReadAll(io.LimitReader(resp.Body, 512))
		_ = resp.Body.Close()

		if resp.StatusCode >= 200 && resp.StatusCode < 300 {
			return nil
		}
		lastErr = fmt.Errorf("COS PUT %s failed with status %d: %s", objPath, resp.StatusCode, strings.TrimSpace(string(errBody)))
		if resp.StatusCode < 500 && resp.StatusCode != http.StatusTooManyRequests {
			return lastErr
		}
	}
	return lastErr
}

func (c *TencentCOSStorage) Get(ctx context.Context, key string) ([]byte, error) {
	objPath, err := c.objectPath(key)
	if err != nil {
		return nil, err
	}

	req, err := c.newSignedRequest(ctx, http.MethodGet, objPath, nil, nil)
	if err != nil {
		return nil, err
	}
	resp, err := c.client.Do(req)
	if err != nil {
		return nil, err
	}
	defer func() { _ = resp.Body.Close() }()

	if resp.StatusCode == http.StatusNotFound {
		return nil, ErrNotFound
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return nil, fmt.Errorf("COS GET %s failed with status %d", objPath, resp.StatusCode)
	}
	data, err := io.ReadAll(resp.Body)
	if err != nil {
		return nil, err
	}
	if expectedSHA := strings.TrimSpace(resp.Header.Get("x-cos-meta-sha256")); expectedSHA != "" {
		sum := sha256.Sum256(data)
		if hex.EncodeToString(sum[:]) != strings.ToLower(expectedSHA) {
			return nil, fmt.Errorf("COS integrity mismatch for %s", objPath)
		}
	}
	return data, nil
}

func (c *TencentCOSStorage) Delete(ctx context.Context, key string) error {
	objPath, err := c.objectPath(key)
	if err != nil {
		return err
	}

	req, err := c.newSignedRequest(ctx, http.MethodDelete, objPath, nil, nil)
	if err != nil {
		return err
	}
	resp, err := c.client.Do(req)
	if err != nil {
		return err
	}
	defer func() { _ = resp.Body.Close() }()

	if resp.StatusCode == http.StatusNotFound || (resp.StatusCode >= 200 && resp.StatusCode < 300) {
		return nil
	}
	return fmt.Errorf("COS DELETE %s failed with status %d", objPath, resp.StatusCode)
}

func (c *TencentCOSStorage) Exists(ctx context.Context, key string) (bool, error) {
	objPath, err := c.objectPath(key)
	if err != nil {
		return false, err
	}

	req, err := c.newSignedRequest(ctx, http.MethodHead, objPath, nil, nil)
	if err != nil {
		return false, err
	}
	resp, err := c.client.Do(req)
	if err != nil {
		return false, err
	}
	_ = resp.Body.Close()

	if resp.StatusCode == http.StatusNotFound {
		return false, nil
	}
	if resp.StatusCode >= 200 && resp.StatusCode < 300 {
		return true, nil
	}
	return false, fmt.Errorf("COS HEAD %s failed with status %d", objPath, resp.StatusCode)
}

// PresignGetURL generates a short-lived signed GET URL for private COS objects without
// exposing SecretID/SecretKey to clients.
func (c *TencentCOSStorage) PresignGetURL(_ context.Context, key string, ttl time.Duration) (string, time.Time, error) {
	objPath, err := c.objectPath(key)
	if err != nil {
		return "", time.Time{}, err
	}
	if ttl <= 0 {
		ttl = 10 * time.Minute
	}

	now := c.nowFunc()
	expiresAt := now.Add(ttl)
	signTime := fmt.Sprintf("%d;%d", now.Unix(), expiresAt.Unix())

	headers := map[string]string{
		"host": c.baseURL.Host,
	}
	auth := c.buildAuthorization(http.MethodGet, objPath, nil, headers, signTime)

	u := *c.baseURL
	u.Path = strings.TrimRight(c.baseURL.Path, "/") + objPath
	q := u.Query()
	q.Set("sign", auth)
	u.RawQuery = q.Encode()
	return u.String(), expiresAt, nil
}

// MARK: - COS v5 Signature

func (c *TencentCOSStorage) newSignedRequest(
	ctx context.Context,
	method string,
	objPath string,
	body io.Reader,
	extraHeaders map[string]string,
) (*http.Request, error) {
	u := *c.baseURL
	u.Path = strings.TrimRight(c.baseURL.Path, "/") + objPath

	req, err := http.NewRequestWithContext(ctx, method, u.String(), body)
	if err != nil {
		return nil, err
	}

	headersToSign := map[string]string{
		"host": c.baseURL.Host,
	}
	for k, v := range extraHeaders {
		lk := strings.ToLower(k)
		req.Header.Set(k, v)
		headersToSign[lk] = v
	}

	now := c.nowFunc()
	signTime := fmt.Sprintf("%d;%d", now.Unix()-60, now.Unix()+600)
	auth := c.buildAuthorization(method, objPath, u.Query(), headersToSign, signTime)
	req.Header.Set("Authorization", auth)
	return req, nil
}

func (c *TencentCOSStorage) buildAuthorization(
	method string,
	objPath string,
	query url.Values,
	headers map[string]string,
	signTime string,
) string {
	signKey := hmacSHA1Hex(c.secretKey, signTime)

	headerList, canonicalHeaders := canonicalizeMap(headers)
	paramList, canonicalParams := canonicalizeValues(query)

	httpString := strings.ToLower(method) + "\n" +
		objPath + "\n" +
		canonicalParams + "\n" +
		canonicalHeaders + "\n"

	sha1HTTP := sha1Hex(httpString)
	stringToSign := "sha1\n" + signTime + "\n" + sha1HTTP + "\n"
	signature := hmacSHA1Hex(signKey, stringToSign)

	return fmt.Sprintf(
		"q-sign-algorithm=sha1&q-ak=%s&q-sign-time=%s&q-key-time=%s&q-header-list=%s&q-url-param-list=%s&q-signature=%s",
		url.QueryEscape(c.secretID),
		signTime,
		signTime,
		headerList,
		paramList,
		signature,
	)
}

func canonicalizeMap(m map[string]string) (string, string) {
	if len(m) == 0 {
		return "", ""
	}
	keys := make([]string, 0, len(m))
	lower := make(map[string]string, len(m))
	for k, v := range m {
		lk := strings.ToLower(strings.TrimSpace(k))
		keys = append(keys, lk)
		lower[lk] = strings.TrimSpace(v)
	}
	sort.Strings(keys)
	parts := make([]string, 0, len(keys))
	for _, k := range keys {
		parts = append(parts, url.QueryEscape(k)+"="+url.QueryEscape(lower[k]))
	}
	return strings.Join(keys, ";"), strings.Join(parts, "&")
}

func canonicalizeValues(q url.Values) (string, string) {
	if len(q) == 0 {
		return "", ""
	}
	m := make(map[string]string, len(q))
	for k, vals := range q {
		if len(vals) > 0 {
			m[k] = vals[0]
		} else {
			m[k] = ""
		}
	}
	return canonicalizeMap(m)
}

func hmacSHA1Hex(key, msg string) string {
	mac := hmac.New(sha1.New, []byte(key))
	_, _ = mac.Write([]byte(msg))
	return hex.EncodeToString(mac.Sum(nil))
}

func sha1Hex(s string) string {
	sum := sha1.Sum([]byte(s))
	return hex.EncodeToString(sum[:])
}
