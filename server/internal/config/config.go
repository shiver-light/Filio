package config

import (
	"fmt"
	"os"
	"strconv"
	"time"

	"gopkg.in/yaml.v3"
)

type Config struct {
	Server    ServerConfig    `yaml:"server"`
	Database  DatabaseConfig  `yaml:"database"`
	Storage   StorageConfig   `yaml:"storage"`
	RateLimit RateLimitConfig `yaml:"rate_limit"`
	Logging   LoggingConfig   `yaml:"logging"`
}

type ServerConfig struct {
	Addr                string `yaml:"addr"`
	BaseURL             string `yaml:"base_url"`
	ReaderBaseURL       string `yaml:"reader_base_url"`
	ReadTimeoutSeconds  int    `yaml:"read_timeout_seconds"`
	WriteTimeoutSeconds int    `yaml:"write_timeout_seconds"`
	MaxUploadBytes      int64  `yaml:"max_upload_bytes"`
}

func (s ServerConfig) ReadTimeout() time.Duration {
	return time.Duration(s.ReadTimeoutSeconds) * time.Second
}

func (s ServerConfig) WriteTimeout() time.Duration {
	return time.Duration(s.WriteTimeoutSeconds) * time.Second
}

type DatabaseConfig struct {
	Driver string `yaml:"driver"`
	DSN    string `yaml:"dsn"`
}

type StorageConfig struct {
	Driver                 string    `yaml:"driver"`
	LocalRoot              string    `yaml:"local_root"`
	COS                    COSConfig `yaml:"cos"`
	PresignTTLSeconds      int       `yaml:"presign_ttl_seconds"`
	CleanupIntervalSeconds int       `yaml:"cleanup_interval_seconds"`
}

type COSConfig struct {
	Bucket    string `yaml:"bucket"`
	Region    string `yaml:"region"`
	Prefix    string `yaml:"prefix"`
	Endpoint  string `yaml:"endpoint"`
	SecretID  string `yaml:"-"`
	SecretKey string `yaml:"-"`
}

func (s StorageConfig) PresignTTL() time.Duration {
	if s.PresignTTLSeconds <= 0 {
		return 10 * time.Minute
	}
	return time.Duration(s.PresignTTLSeconds) * time.Second
}

func (s StorageConfig) CleanupInterval() time.Duration {
	if s.CleanupIntervalSeconds <= 0 {
		return 1 * time.Hour
	}
	return time.Duration(s.CleanupIntervalSeconds) * time.Second
}

type RateLimitConfig struct {
	RequestsPerMinute int `yaml:"requests_per_minute"`
	Burst             int `yaml:"burst"`
}

type LoggingConfig struct {
	Level  string `yaml:"level"`
	Format string `yaml:"format"`
}

func Default() Config {
	return Config{
		Server: ServerConfig{
			Addr:                ":8080",
			BaseURL:             "http://localhost:8080",
			ReaderBaseURL:       "http://localhost:3000",
			ReadTimeoutSeconds:  15,
			WriteTimeoutSeconds: 30,
			MaxUploadBytes:      32 * 1024 * 1024,
		},
		Database: DatabaseConfig{
			Driver: "sqlite",
			DSN:    "./data/folio.db",
		},
		Storage: StorageConfig{
			Driver:    "local",
			LocalRoot: "./data/objects",
			COS: COSConfig{
				Prefix: "folio",
			},
			PresignTTLSeconds:      600,
			CleanupIntervalSeconds: 3600,
		},
		RateLimit: RateLimitConfig{
			RequestsPerMinute: 120,
			Burst:             30,
		},
		Logging: LoggingConfig{
			Level:  "info",
			Format: "json",
		},
	}
}

func Load(path string) (Config, error) {
	cfg := Default()
	if path != "" {
		raw, err := os.ReadFile(path)
		if err != nil {
			return cfg, fmt.Errorf("read config %q: %w", path, err)
		}
		if err := yaml.Unmarshal(raw, &cfg); err != nil {
			return cfg, fmt.Errorf("parse yaml config %q: %w", path, err)
		}
	}
	applyEnv(&cfg)
	return cfg, nil
}

func applyEnv(cfg *Config) {
	if v := os.Getenv("FOLIO_SERVER_ADDR"); v != "" {
		cfg.Server.Addr = v
	}
	if v := os.Getenv("FOLIO_BASE_URL"); v != "" {
		cfg.Server.BaseURL = v
	}
	if v := os.Getenv("FOLIO_READER_BASE_URL"); v != "" {
		cfg.Server.ReaderBaseURL = v
	}
	if v := os.Getenv("FOLIO_MAX_UPLOAD_BYTES"); v != "" {
		if n, err := strconv.ParseInt(v, 10, 64); err == nil && n > 0 {
			cfg.Server.MaxUploadBytes = n
		}
	}
	if v := os.Getenv("FOLIO_DB_DRIVER"); v != "" {
		cfg.Database.Driver = v
	}
	if v := os.Getenv("FOLIO_DB_DSN"); v != "" {
		cfg.Database.DSN = v
	}
	if v := os.Getenv("FOLIO_STORAGE_DRIVER"); v != "" {
		cfg.Storage.Driver = v
	}
	if v := os.Getenv("FOLIO_STORAGE_LOCAL_ROOT"); v != "" {
		cfg.Storage.LocalRoot = v
	}
	if v := os.Getenv("FOLIO_COS_BUCKET"); v != "" {
		cfg.Storage.COS.Bucket = v
	}
	if v := os.Getenv("FOLIO_COS_REGION"); v != "" {
		cfg.Storage.COS.Region = v
	}
	if v := os.Getenv("FOLIO_COS_PREFIX"); v != "" {
		cfg.Storage.COS.Prefix = v
	}
	if v := os.Getenv("FOLIO_COS_ENDPOINT"); v != "" {
		cfg.Storage.COS.Endpoint = v
	}
	if v := os.Getenv("FOLIO_COS_SECRET_ID"); v != "" {
		cfg.Storage.COS.SecretID = v
	}
	if v := os.Getenv("FOLIO_COS_SECRET_KEY"); v != "" {
		cfg.Storage.COS.SecretKey = v
	}
	if v := os.Getenv("FOLIO_PRESIGN_TTL_SECONDS"); v != "" {
		if n, err := strconv.Atoi(v); err == nil && n > 0 {
			cfg.Storage.PresignTTLSeconds = n
		}
	}
	if v := os.Getenv("FOLIO_CLEANUP_INTERVAL_SECONDS"); v != "" {
		if n, err := strconv.Atoi(v); err == nil && n > 0 {
			cfg.Storage.CleanupIntervalSeconds = n
		}
	}
	if v := os.Getenv("FOLIO_RATE_LIMIT_RPM"); v != "" {
		if n, err := strconv.Atoi(v); err == nil && n > 0 {
			cfg.RateLimit.RequestsPerMinute = n
		}
	}
	if v := os.Getenv("FOLIO_RATE_LIMIT_BURST"); v != "" {
		if n, err := strconv.Atoi(v); err == nil && n > 0 {
			cfg.RateLimit.Burst = n
		}
	}
	if v := os.Getenv("FOLIO_LOG_LEVEL"); v != "" {
		cfg.Logging.Level = v
	}
	if v := os.Getenv("FOLIO_LOG_FORMAT"); v != "" {
		cfg.Logging.Format = v
	}
}
