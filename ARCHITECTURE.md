# ARCHITECTURE.md — Folio（成册）技术架构设计

## 1. 技术栈与模块划分

- **平台与系统**：iOS 17.0+，Swift 5.10+，SwiftUI，SwiftData，CoreText / PDFKit，PhotosUI。
- **架构风格**：模块化分层架构（`FolioCore` 领域与数据层 + `Folio` UI 表现层），单向依赖（`Folio` → `FolioCore`）。

### 模块职责

| 模块 | 路径 | 职责 |
|---|---|---|
| `FolioCore` | `Packages/FolioCore` | SwiftData 模型、持久化容器、版本快照服务、排版分页引擎、PDF/图片导出器、备份恢复、`ShareService` 协议、主题与字体 Token |
| `Folio` | `Folio/` | App 入口、Tab 导航、书架/手稿/我的功能视图、系统分享与相册权限桥接、多语言资源 |
| `FolioCoreTests` | `Packages/FolioCore/Tests` | 模型关系、删除规则、自动保存与版本历史、快照不可变性、分页算法、备份恢复单元测试 |

---

## 2. 核心数据模型与关系

所有持久化模型位于 `FolioCore/Models`，由 SwiftData 管理：

### 2.1 实体清单

1. **`AuthorProfile`**
   - `id: UUID`
   - `penName: String`（作者笔名）
   - `bio: String`
   - `defaultFontStyleRaw: String`
   - `defaultTypesettingData: Data?`（默认阅读/排版偏好 JSON）
   - `preferredLanguageRaw: String`（`system` / `zh-Hans` / `en`）
   - `preferredAppearanceRaw: String`（`system` / `light` / `dark`）
   - `updatedAt: Date`

2. **`Poem`**（独立手稿实体）
   - `id: UUID`
   - `title: String`（空字符串表示无题）
   - `body: String`（原样保留换行、空行、空格、缩进）
   - `epigraph: String`（可选题记）
   - `location: String`（可选创作地点）
   - `writtenAt: Date`（可选创作日期，默认创建时间）
   - `createdAt: Date`
   - `updatedAt: Date`
   - `revisions: [PoemRevision]`（`@Relationship(deleteRule: .cascade, inverse: \PoemRevision.poem)`）
   - `collectionItems: [CollectionItem]`（`@Relationship(deleteRule: .nullify, inverse: \CollectionItem.poem)`）

3. **`PoemRevision`**（诗歌历史版本）
   - `id: UUID`
   - `title: String`
   - `body: String`
   - `epigraph: String`
   - `location: String`
   - `createdAt: Date`
   - `note: String`（如：自动快照 / 恢复前备份）
   - `poem: Poem?`

4. **`Collection`**（诗集草稿/编辑实体）
   - `id: UUID`
   - `title: String`
   - `subtitle: String`
   - `authorName: String`
   - `summary: String`
   - `versionLabel: String`
   - `ownershipRaw: String`（`mine` / `gifted` 预留分类）
   - `createdAt: Date`
   - `updatedAt: Date`
   - `coverStyleData: Data`（编码后的 `CoverStyle` 值类型）
   - `typesettingStyleData: Data`（编码后的 `TypesettingStyle` 值类型）
   - `items: [CollectionItem]`（`@Relationship(deleteRule: .cascade, inverse: \CollectionItem.collection)`）
   - `editions: [Edition]`（`@Relationship(deleteRule: .cascade, inverse: \Edition.collection)`）

5. **`CollectionItem`**（诗集有序内容节点）
   - `id: UUID`
   - `orderIndex: Int`
   - `kindRaw: String`（`preface`, `chapter`, `poem`, `dedication`, `imageInsert`, `blankPage`, `afterword`）
   - `title: String`（章节名/序言标题/后记标题等）
   - `textContent: String`（序言/题赠/后记正文）
   - `imageData: Data?`（图片插页数据）
   - `typesettingOverrideData: Data?`（单首诗局部排版覆盖）
   - `poem: Poem?`（仅当 `kind == .poem` 时关联，删除节点不影响 `Poem`）
   - `collection: Collection?`

6. **`CoverStyle`**（值类型 `Codable, Equatable`）
   - `template: CoverTemplate`（6 套模板枚举）
   - `backgroundColorHex: String`
   - `accentColorHex: String`
   - `textColorHex: String`
   - `imageData: Data?`
   - `fontStyle: FolioFontStyle`
   - `titleFontSize: Double`
   - `subtitleFontSize: Double`
   - `authorFontSize: Double`
   - `textAlignment: FolioTextAlignment`
   - `verticalPosition: CoverTextPosition`（`top`, `center`, `bottom`）

7. **`TypesettingStyle`**（值类型 `Codable, Equatable`）
   - `fontStyle: FolioFontStyle`（宋体 / 黑体 / 楷体 / 衬线 / 无衬线）
   - `fontSize: Double`
   - `lineSpacing: Double`
   - `letterSpacing: Double`
   - `horizontalMargin: Double`
   - `verticalMargin: Double`
   - `alignment: FolioTextAlignment`
   - `paperColorHex: String`
   - `textColorHex: String`
   - `showPageNumbers: Bool`
   - `poemStartsOnNewPage: Bool`
   - `verticalPosition: PoemVerticalPosition`（`top`, `upperThird`, `center`）

8. **`Edition`**（不可变定稿快照）
   - `id: UUID`
   - `versionNumber: String`（如 `v1.0`）
   - `finalizedAt: Date`
   - `collectionTitle: String`
   - `collectionSubtitle: String`
   - `authorName: String`
   - `summary: String`
   - `coverStyleData: Data`
   - `typesettingStyleData: Data`
   - `snapshotItemsData: Data`（编码后的 `[EditionItemSnapshot]`，包含当时诗歌正文、标题、题记、地点、创作时间、章节信息等完整静态副本）
   - `collection: Collection?`
   - `giftEditions: [GiftEdition]`（`@Relationship(deleteRule: .cascade, inverse: \GiftEdition.edition)`）

9. **`GiftEdition`**（专属赠阅版本）
   - `id: UUID`
   - `giftCode: String`（独立赠阅编号，如 `FOLIO-2026-XXXX`）
   - `recipientName: String`
   - `dedicationMessage: String`
   - `createdAt: Date`
   - `edition: Edition?`

10. **`ReadingProgress`**
    - `id: UUID`
    - `targetKey: String`（`collection:<uuid>` 或 `edition:<uuid>`）
    - `currentPageIndex: Int`
    - `totalPages: Int`
    - `updatedAt: Date`

11. **`ExportRecord`**
    - `id: UUID`
    - `kindRaw: String`（`pdfCollection`, `poemImage`, `giftPDF`, `backupJSON`）
    - `title: String`
    - `fileName: String`
    - `fileSizeBytes: Int64`
    - `createdAt: Date`

---

## 3. 删除规则与独立性保证

- 删除 `Poem`：级联删除其 `PoemRevision`；关联的 `CollectionItem.poem` 置空（`nullify`），界面可提示“原手稿已移除”或由用户在编排中清理。
- 删除 `CollectionItem`：仅移除节点本身，**绝不删除**引用的 `Poem`。
- 修改 `Poem`：只更新 `Poem` 自身及生成新的 `PoemRevision`；已定稿的 `Edition` 读取 `snapshotItemsData` 中的静态副本，完全隔离。
- 删除 `Collection`：级联删除其 `CollectionItem` 与 `Edition`，**绝不删除**手稿库中的 `Poem`。

---

## 4. 关键服务与接口设计

- **`PoemService`**：负责手稿搜索与筛选、`PoemRevision` 自动/手动快照记录与安全恢复、手稿删除时对关联 `CollectionItem` 的级联清理与重排。
- **`CollectionService`**：负责诗集创建、元数据更新、深拷贝复制、批量收入手稿、各类前后文/章节/插页/空白页节点维护、拖动排序、跨章节移动与实时目录（`TableOfContentsEntry`）生成。
- **`PaginationEngine` & `ReadingProgressService`**：基于 CoreText（`CTFramesetter`）与 `PaginationBookInput` 值类型输入，实现独立于 SwiftUI 视图的精确分页计算（完整保留换行/空行/空格/缩进、支持诗节感知断页、单首诗局部覆盖、两遍扫描生成精确目录页码），供阅读器与 Phase 4 PDF 导出共同复用；`ReadingProgressService` 持久化 `ReadingProgress`，且读者偏好（`ReaderPreferences`）与作者出版版式（`TypesettingStyle`）严格隔离。
- **`EditionService`**：负责从 `Collection` 捕获不可变 `Edition` 快照、基于历史定稿还原新草稿、生成带独立编号的 `GiftEdition`。
- **`PDFExportService`**：复用 `PaginationEngine` 与 CoreText（`CTFramesetterDraw`）生成矢量 PDF（封面由 `BookCoverView` 渲染，正文/目录/题赠/前后文均为真实可选可搜文本），支持 A5/A4/自定义尺寸、异步进度回调与任务取消，并持久化 `ExportRecord`。
- **`BackupService`**：导出带 `schemaVersion` 与 SHA256 校验的 `FolioBackupArchive` JSON 归档（覆盖全部手稿、历史版本、诗集编排、封面与排版配置、定稿快照、赠阅记录、阅读进度与作者设置），导入前先完整校验再执行合并（`merge`）或覆盖（`overwrite`）恢复，确保失败不破坏原有数据。
- **`ShareService` 协议**：定义 `WebCollectionSnapshot`、`ShareAccessLevel`、`uploadSnapshot`、`fetchSharedCollection`、`updateAccess`、`revokeShare` 接口与数据结构，V1.0 严格离线运行，不在 UI 暴露未实现分享链接。

---

## 5. 测试策略

1. **单元测试（`FolioCoreTests`）**：
   - 使用内存 `ModelConfiguration(isStoredInMemoryOnly: true)` 测试所有 SwiftData 实体 CRUD、关系与删除规则。
   - 测试换行/缩进原样保存、搜索与筛选逻辑、历史版本创建与恢复。
   - 测试定稿快照在原手稿修改/删除后的不可变性（Phase 4）。
   - 测试分页引擎边界（超长诗、极小边距、大字号不丢字）（Phase 3）。
   - 测试备份导出与恢复完整性（Phase 5）。
2. **UI 与真机/模拟器验证**：
   - 每个 Phase 完成后运行 `xcodebuild build` 与 `xcodebuild test`，验证无编译警告阻塞与全部测试通过。
