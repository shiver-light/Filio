package storage

import (
	"context"
	"errors"
	"time"
)

var (
	ErrNotFound            = errors.New("object not found")
	ErrPresignNotSupported = errors.New("presigned URLs are not supported by local storage")
)

// ObjectStorage abstracts binary persistence for .folio packages and extracted assets.
type ObjectStorage interface {
	Put(ctx context.Context, key string, data []byte) error
	Get(ctx context.Context, key string) ([]byte, error)
	Delete(ctx context.Context, key string) error
	Exists(ctx context.Context, key string) (bool, error)
}

// Presigner is implemented by cloud object storage backends (e.g. TencentCOSStorage)
// to issue short-lived signed download URLs without exposing long-term credentials.
type Presigner interface {
	PresignGetURL(ctx context.Context, key string, ttl time.Duration) (string, time.Time, error)
}
