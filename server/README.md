# Folio Server (Phase 6.1)

Standalone Go HTTP API server for `.folio` finalized poetry collection exchange and revocable share links.

## Local Run

```bash
cd server
cp config.example.yaml config.yaml
go run ./cmd/folio-server -config ./config.yaml
```

## Docker Compose

```bash
cd server
docker compose up --build -d
```

## Environment Overrides

- `FOLIO_CONFIG_PATH`: Path to YAML config file
- `FOLIO_SERVER_ADDR`: Listen address (default `:8080`)
- `FOLIO_BASE_URL`: Public base URL used in generated share links
- `FOLIO_DB_DSN`: SQLite DSN (default `./data/folio.db`)
- `FOLIO_STORAGE_LOCAL_ROOT`: Local object storage directory (default `./data/objects`)
- `FOLIO_RATE_LIMIT_RPM`, `FOLIO_RATE_LIMIT_BURST`: Per-IP rate limiting
- `FOLIO_LOG_LEVEL`, `FOLIO_LOG_FORMAT`: `slog` configuration (`json` / `text`)

## Security & Privacy Guarantees

- Local drafts are never uploaded; only finalized `.folio` packages explicitly shared by the user are stored.
- Poem bodies, private dedications, passcodes, and bearer tokens are never written to server logs.
- Every `.folio` upload is validated against path traversal, symlinks, zip bombs, oversized entries, schema version, and SHA-256 checksums.
- Installation management tokens are hashed (`SHA-256`) at rest and strictly isolated across installations.
- Revoking a share immediately returns `410 Gone` for `/package` and `/content` reads.
