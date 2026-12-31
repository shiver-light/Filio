# ROADMAP.md — Folio（成册）V1.0 开发路线图

严格按 Phase 1 → Phase 5 顺序推进，前一阶段构建与测试通过后再进入下一阶段。

---

## Phase 1：基础工程与手稿（当前阶段）
**目标**：完成工程初始化、核心数据模型、主题与国际化基础设施、手稿管理及沉浸式纯文本创作。

- [x] 初始化 `project.yml`、`Folio.xcodeproj` 与 `Packages/FolioCore` 模块
- [x] 建立全部 V1.0 核心 SwiftData 模型（含关系与删除规则）与 `ModelContainer`
- [x] 实现浅/深色主题系统、字体回退工具与中英文国际化（`zh-Hans` / `en`）
- [x] 实现三 Tab 根导航（书架、手稿、我的）与基础「我的」设置（笔名、默认字体、语言、外观）
- [x] 实现手稿列表：搜索、筛选（全部 / 未成册 / 已成册）、新建、删除
- [x] 实现极简诗歌创作页：标题/正文（保留空白缩进）、自动保存、撤销/重做、字数与时间、题记/地点/日期、预览切换、历史版本与恢复、收入诗集弹窗
- [x] 编写并运行 `FolioCoreTests` 单元测试，验证 Xcode iOS 构建与测试通过

**验收记录**：
- `swift test --package-path Packages/FolioCore`：5 个单元测试全部通过（`FolioCoreTests` 5/5 passed, 0 failures）。
- `xcodebuild -project Folio.xcodeproj -scheme Folio -destination 'generic/platform=iOS Simulator' build-for-testing`：`** TEST BUILD SUCCEEDED **`。

---

## Phase 2：诗集与编排
**目标**：完成书架与诗集内容节点编排。

- [x] 书架「我的作品 / 赠予我的」分类展示、创建、复制、删除诗集
- [x] 诗集基本信息编辑（书名、副标题、作者、简介、版本）
- [x] 内容节点管理（序言、章节、诗歌、题赠、图片插页、空白页、后记）
- [x] 从手稿库多选诗歌加入诗集、仅移除引用不删手稿
- [x] 长按拖动排序与自动目录生成
- [x] Phase 2 构建与单元测试验收

**验收记录**：
- `swift test --package-path Packages/FolioCore`：7 个单元测试全部通过（`FolioCoreTests` 7/7 passed, 0 failures），覆盖双诗集引用同一手稿、序言/章节/诗歌/空白页/后记编排、拖动排序、移动至章节、自动目录生成、手稿修改实时同步、复制诗集及删除手稿级联清理。
- `xcodebuild -project Folio.xcodeproj -scheme Folio -destination 'platform=iOS Simulator,id=CEA22549-16C0-4E41-BCFB-40B432E04024' test`：`** TEST SUCCEEDED **`（`FolioTests` 1/1 passed）。
- Simulator 实机运行：`xcrun simctl launch` 成功启动 `com.folio.poetry.app`。

---

## Phase 3：装帧与阅读
**目标**：完成封面模板、内部排版与实体书级阅读器。

- [x] 6 套封面模板及颜色/图片/裁剪/文字/对齐/位置自定义，统一渲染组件
- [x] 内部排版配置与实时预览、单首诗局部覆盖
- [x] CoreText 精确分页引擎（长诗自动分页，诗节感知断页，零截断零丢字）
- [x] 沉浸式阅读器（封面→扉页→题赠→序言→目录→正文→后记→封底）、进度保存、深色阅读模式与阅读偏好隔离
- [x] Phase 3 构建与单元测试验收

**验收记录**：
- `swift test --package-path Packages/FolioCore`：10 个单元测试全部通过（`FolioCoreTests` 10/10 passed, 0 failures），覆盖长诗跨页零丢字与空白缩进保留、完整阅读顺序与目录精确页码、非独占新页合页排版及 `ReadingProgress` 持久化。
- `xcodebuild -project Folio.xcodeproj -scheme Folio -destination 'platform=iOS Simulator,id=CEA22549-16C0-4E41-BCFB-40B432E04024' test`：`** TEST SUCCEEDED **`（`FolioTests` 1/1 passed）。
- Simulator 实机运行：`xcrun simctl launch` 启动成功并完成截图验证。

---

## Phase 4：定稿与分享
**目标**：完成不可变定稿、PDF/图片导出与专属赠阅。

- [x] 定稿（`Edition`）不可变快照生成与基于定稿创建可编辑草稿
- [x] 矢量 PDF 诗集导出（复用 `PaginationEngine`，含封面、扉页、题赠、目录、正文、后记、封底，支持 A5/A4/自定义尺寸，文字可选可搜）
- [x] 单首诗歌文学图片导出（自适应/方形/竖版、PNG/JPEG、保存相册 + 系统分享）
- [x] 专属赠阅（`GiftEdition`）与独立赠阅编号 PDF 生成（多份赠阅互不污染）
- [x] `ShareService` 服务端分享协议与 `WebCollectionSnapshot` 预留（无虚假链接）
- [x] Phase 4 构建与单元测试验收

**验收记录**：
- `swift test --package-path Packages/FolioCore`：12 个单元测试全部通过（`FolioCoreTests` 12/12 passed, 0 failures），新增测试覆盖 `Edition` 不可变快照与手稿/排版隔离、多版本并存、基于历史定稿创建草稿、同版本多份 `GiftEdition` 独立生成、`PDFExportService` 导出并通过 `PDFKit` 校验文字可选可搜、`ExportRecord` 持久化及 `WebCollectionSnapshot` 编解码。
- `xcodebuild -project Folio.xcodeproj -scheme Folio -destination 'platform=iOS Simulator,id=CEA22549-16C0-4E41-BCFB-40B432E04024' test`：`** TEST SUCCEEDED **`（`FolioTests` 1/1 passed）。
- Simulator 实机运行：`xcrun simctl launch` 启动成功并完成截图验证。

---

## Phase 5：测试与发布准备
**目标**：完成备份恢复、全量国际化与深色适配、全面测试与性能优化。

- [x] 本地数据 JSON 备份与恢复（`BackupService` 含 SHA256 校验、合并恢复与覆盖恢复，失败不破坏原数据）
- [x] 全界面中英文国际化与深色模式逐页检查、iPhone + iPad 及横竖屏适配
- [x] 补充边界测试（空诗/超长标题/Emoji/中英文混排）、300 首性能测试与端到端全流程测试
- [x] App Icon、Privacy Manifest（`PrivacyInfo.xcprivacy`）、[RELEASE.md](file:///Users/raymond/src/folio/RELEASE.md) 发布资料与 Release 构建验证

**验收记录**：
- `swift test --package-path Packages/FolioCore`：15 个单元测试全部通过（`FolioCoreTests` 15/15 passed, 0 failures, 0.318s）。
- `xcodebuild -project Folio.xcodeproj -scheme Folio -destination 'platform=iOS Simulator,id=CEA22549-16C0-4E41-BCFB-40B432E04024' test`：`** TEST SUCCEEDED **`（`FolioTests` 1/1 passed）。
- `xcodebuild -configuration Release -destination 'generic/platform=iOS' build` & 真机 `raymond的iPhone` 安装启动验证通过。
- TestFlight 阻塞项：当前使用 Personal Team（`P5XP9MKCP2`），需付费 Apple Developer Program 账号方可执行 App Store Connect 上传。
