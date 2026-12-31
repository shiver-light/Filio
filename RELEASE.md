# RELEASE.md — Folio（成册）V1.0 发布与 TestFlight 准备文档

## 1. 应用基本信息
- **应用名称**：成册 / Folio
- **Bundle Identifier**：`com.folio.poetry.app`
- **版本号**：`1.0.0`（Build `1`）
- **最低系统要求**：iOS 17.0（支持 iPhone 与 iPad）
- **App Icon**：`Folio/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png`（1024×1024）

---

## 2. 权限与隐私合规（Privacy Manifest）
- **Privacy Manifest**：`Folio/Resources/PrivacyInfo.xcprivacy`
  - `NSPrivacyTracking`: `false`
  - `NSPrivacyCollectedDataTypes`: 空（不收集、不上传任何用户个人数据）
  - `NSPrivacyAccessedAPITypes`: `NSPrivacyAccessedAPICategoryUserDefaults`（原因 `CA92.1`，仅用于本地阅读偏好设置）
- **相册权限**：`NSPhotoLibraryAddUsageDescription` — “将诗歌图片保存至您的相册。”（仅在用户主动点击「保存至相册」时触发，不读取相册内容）。

### 隐私政策摘要（Privacy Policy）
Folio（成册）是一款完全离线运行的个人诗歌创作与电子诗集出版工具。您的所有诗歌手稿、历史版本、诗集编排、封面图片、定稿快照与个人偏好均仅存储在您的设备本地（SwiftData）。本应用无需注册或登录，不包含任何第三方统计 SDK、广告 SDK 或服务端数据收集行为。

---

## 3. App Store 商店文案草稿

### 简体中文
- **副标题**：私人诗歌创作与电子诗集出版
- **简介**：
  每个人都可以拥有一本自己的诗集。
  成册（Folio）是一款专为个人诗歌创作、编排与出版而设计的极简文学工具。在这里，没有喧嚣的社交信息流，没有复杂的富文本按钮，也没有 AI 代写——只有一张安静的纸，和一本属于你的诗集。

  【核心功能】
  • 极简手稿创作：完整保留换行、空行、空格与缩进，支持无题诗、题记、创作地点、自动保存与本地历史版本恢复。
  • 诗集编排与目录：将零散手稿收入多本诗集，自由添加序言、章节、题赠、图片插页、空白页与后记，长按拖动排序并自动生成目录。
  • 六套原创装帧封面：极简素纸、经典布面、现代文字排版、黑白影像、传统文学、纯色装帧，支持图片裁剪与版式微调。
  • 专业排版与沉浸阅读：支持宋体/黑体/楷体、行距字距、四边页边距与单首诗局部覆盖，CoreText 精确分页，深色阅读与进度记忆。
  • 不可变定稿与专属赠阅：一键完成定稿快照，导出文字可选可搜的矢量 PDF 诗集、高清单诗图片，或为友人生成带专属题赠页与编号的赠阅本。
  • 离线优先与本地备份：无需登录，支持加密校验的 JSON 全量备份与合并/覆盖恢复。

### English
- **Subtitle**: Personal Poetry & Book Publishing
- **Description**:
  Everyone can have their own book of poetry.
  Folio is a quiet, offline-first studio for writing poems, arranging collections, designing covers, and publishing personal editions. No social feeds, no cluttered toolbars, no AI ghostwriting—just a clean page and a book of your own.

  Key Features:
  • Minimalist Manuscript Editor: Preserves every line break, blank line, space, and indentation verbatim. Auto-save, undo/redo, epigraphs, and local revision history.
  • Book Arrangement: Organize poems into multiple collections with prefaces, chapters, dedications, image inserts, blank pages, and afterwords, with drag-and-drop ordering and live table of contents.
  • Six Literary Cover Templates: Minimal Paper, Classic Cloth, Modern Typography, Monochrome Photo, Traditional Literary, and Solid Binding, with image cropping and typography controls.
  • CoreText Typesetting & Immersive Reader: Songti/Heiti/Kaiti fonts, custom margins, per-poem overrides, stanza-aware pagination, dark reading mode, and saved reading progress.
  • Immutable Editions & Gift PDFs: Finalize snapshots unaffected by future edits, export searchable vector PDFs and high-res poem cards, or generate personalized Gift Editions with custom dedications.
  • Private & Offline-First: No account required. Full local JSON backup with integrity verification.

---

## 4. TestFlight 与构建状态
- **Debug / Release 本地编译**：已通过 `xcodebuild -configuration Release -destination 'generic/platform=iOS' build` 验证。
- **TestFlight 上传阻塞说明**：当前工程绑定的是个人免费开发者团队（`Personal Team: P5XP9MKCP2`），该类型账号支持真机编译与调试，但**不具备 App Store Connect / TestFlight 上传与分发权限**。若需上传 TestFlight，需在 `project.yml` 中将 `DEVELOPMENT_TEAM` 替换为已付费的 Apple Developer Program Team ID 后执行 Archive 与上传。
