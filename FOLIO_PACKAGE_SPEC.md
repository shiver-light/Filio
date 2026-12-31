# Folio Book Package (`.folio`) Specification

**Version:** `1.0` (`schemaVersion: 1`)  
**Container Format:** Standard ZIP archive (`.folio`)  
**Encoding:** UTF-8 JSON with ISO-8601 (`YYYY-MM-DDTHH:MM:SSZ`) timestamps  

---

## 1. Design Goals

1. **Self-Contained Snapshot:** A `.folio` package represents an immutable finalized `Edition` (and optionally a `GiftEdition` dedication). It never references local SwiftData IDs or mutable `Poem` drafts.
2. **Lossless Literary Formatting:** All newlines (`\n`), blank lines, leading/trailing spaces, and indentation in poem bodies, epigraphs, prefaces, and dedications are preserved verbatim.
3. **Verifiable Integrity:** Every JSON entry and binary asset in `assets/` is recorded with its SHA-256 hex digest and byte size in `manifest.json`.
4. **Security & Compatibility:** Path traversal (`..`, absolute paths, backslashes), symlinks, oversized entries, and zip bombs are rejected on both iOS and Go server decoders. Unknown future minor fields are ignored; incompatible major `schemaVersion` values fail explicitly.

---

## 2. Archive Directory Layout

```text
book.folio (ZIP)
├── manifest.json          # Required: format version, book metadata, asset & entry checksums
├── content.json           # Required: ordered content nodes (poems, chapters, preface, etc.)
├── cover.json             # Required: CoverStyle configuration + cover asset reference
├── layout.json            # Required: TypesettingStyle & BookTrimSize configuration
├── dedication.json        # Optional: GiftEdition dedication metadata (present for gift shares)
└── assets/                # Optional: binary image assets (PNG/JPEG/WebP)
    ├── cover-image.jpg    # Referenced by cover.json / manifest.json
    └── insert-<uuid>.png  # Referenced by content.json imageInsert items
```

### Path Rules
- All archive paths MUST be relative, normalized, and use `/` separators.
- Paths MUST NOT start with `/`, contain `..`, `\`, or NUL bytes.
- Only `manifest.json`, `content.json`, `cover.json`, `layout.json`, `dedication.json`, and files directly under `assets/` with allowed extensions (`.png`, `.jpg`, `.jpeg`, `.webp`) are permitted.

---

## 3. JSON Schemas

### 3.1 `manifest.json`
```json
{
  "format": "folio-package",
  "schemaVersion": 1,
  "packageId": "550E8400-E29B-41D4-A716-446655440000",
  "editionId": "11111111-2222-3333-4444-555555555555",
  "versionNumber": "v1.0",
  "finalizedAt": "2026-12-31T08:00:00Z",
  "packagedAt": "2026-12-31T09:00:00Z",
  "title": "冬日书简",
  "subtitle": "2026 诗选",
  "authorName": "林深",
  "summary": "收录三十首短诗。",
  "itemCount": 12,
  "hasDedication": false,
  "entries": [
    {
      "path": "content.json",
      "sha256": "<64-char lowercase hex>",
      "sizeBytes": 4096,
      "contentType": "application/json"
    }
  ],
  "assets": [
    {
      "assetId": "cover-image",
      "path": "assets/cover-image.jpg",
      "sha256": "<64-char lowercase hex>",
      "sizeBytes": 128400,
      "contentType": "image/jpeg"
    }
  ]
}
```
- `entries` records SHA-256 checksums for `content.json`, `cover.json`, `layout.json`, and `dedication.json` (if present).
- `assets` records SHA-256 checksums for all files in `assets/`.

### 3.2 `content.json`
```json
{
  "schemaVersion": 1,
  "editionId": "11111111-2222-3333-4444-555555555555",
  "items": [
    {
      "id": "...",
      "sortOrder": 0,
      "nodeType": "poem",
      "title": "雪夜",
      "body": "  窗外的雪\n\n落得很轻",
      "epigraph": "",
      "authorLocation": "北京",
      "writtenDate": "2026-01-12T00:00:00Z",
      "chapterTitle": "",
      "chapterSubtitle": "",
      "customNote": "",
      "imageAssetPath": null,
      "overrideTypesetting": null
    }
  ]
}
```
- `nodeType` matches `CollectionNodeType`: `titlePage`, `dedication`, `preface`, `chapter`, `poem`, `imageInsert`, `blankPage`, `afterword`.
- Binary image data for `imageInsert` is stored in `assets/` and referenced via `imageAssetPath` (or inline fallback compatibility).

### 3.3 `cover.json`
Stores `CoverStyle` fields plus `coverImageAssetPath` (if `coverImageData` was present in `CoverStyle`, it is extracted to `assets/cover-image.<ext>` during encoding and restored into `CoverStyle.coverImageData` on decode).

### 3.4 `layout.json`
Stores `TypesettingStyle` fields (trim size, custom width/height, fonts, font sizes, line spacing, letter spacing, margins, alignment, vertical position, page numbers, color scheme).

### 3.5 `dedication.json` (Optional)
```json
{
  "schemaVersion": 1,
  "giftId": "...",
  "giftCode": "FG-2026-0001",
  "recipientName": "致远",
  "dedicationMessage": "愿你在冬夜读到微光。",
  "giftDate": "2026-12-31T00:00:00Z",
  "showGiftCode": true
}
```

---

## 4. Security Limits (Encoder / Decoder / Server)

| Limit | Default Value |
|---|---|
| Max compressed `.folio` upload size | 32 MiB |
| Max total uncompressed size | 64 MiB |
| Max single file uncompressed size | 16 MiB |
| Max archive entry count | 512 entries |
| Supported `schemaVersion` | `1` |
