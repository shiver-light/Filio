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

---

## Phase 6.6：批量文本导入与诗歌识别（暂停 Phase 7）
**目标**：为「手稿」页面增加确定性批量文本导入与文件导入工作流，支持数百首诗歌的无损识别、预览校正、事务写入与整批撤销。

- [x] 导入入口（`ManuscriptsView` 新建菜单：新建诗歌 / 批量文本导入 / 从文件导入 TXT & Markdown，预留 DOCX 提示）
- [x] 确定性解析引擎 `PoemImportParser`：支持自动识别、9 种简体/繁体/竖排书名与引号标记（`《》`/`〈〉`/`『』`/`「」`/`︽︾`/`︿﹀`/`﹃﹄`/`﹁﹂`/`【】`，支持单独启用/禁用与混合使用、保留内部标点）、Markdown 一二级标题、自定义分隔符/标题前缀与手动拆分；UTF-8/UTF-16 BOM 与 CRLF/CR/LF 处理；正文引用不误拆；无法归属文本作为无题候选展示
- [x] 批量导入与撤销 `PoemImportService`：重复作品检测（默认跳过）、事务性批量写入（可选同时收入诗集、批量设置创作日期/题记）、导入批次持久化与一键整批撤销
- [x] 预览与校正 UI `BatchPoemImportView`：后台异步解析与写入，支持编辑标题/正文、手动拆分、合并相邻诗歌、取消标题识别并入上一首、拖动调序、部分选中及导入统计展示

**验收记录**：
- `swift test --package-path Packages/FolioCore`：27 个单元测试全部通过（含 `PoemImportTests`：简繁体混合书名号、正文引用《红楼梦》防误拆、无标题/连续标题/空正文、UTF-8/UTF-16 BOM、500 首原创测试诗批量导入 + 重复跳过 + 收入诗集 + 整批撤销）。
- `xcodebuild -project Folio.xcodeproj -scheme Folio -destination 'platform=iOS Simulator,id=CEA22549-16C0-4E41-BCFB-40B432E04024' test`：`** TEST SUCCEEDED **`（`FolioTests` 1/1 passed）。
- 本阶段完成后按计划暂停，暂不进入 Phase 7。

---

## Phase 6.7：命题创作（继续暂停 Phase 7）
**目标**：为手稿创作提供可选的本地命题灵感模式，复用原有标题位置与极简编辑流，保持自由创作不受干扰。

- [x] **创作偏好开关**（`ProfileView` → `创作偏好` → `命题创作`，默认关闭；持久化于 `AuthorProfile.promptCreationEnabled`）
- [x] **极简命题交互**（`PoemEditorView`）：开启后新建诗歌在标题区直接展示随机主题，提供「就写这个」「换一个」「自由创作」；确认后将主题填入默认标题、自动聚焦正文、隐藏操作区并快照保存 `themeID`/`themeText`/`themeCategory`/`themeSelectedAt`；未确认且未输入正文退出时不生成空白手稿
- [x] **本地主题库与抽取**（`ThemeLibrary` + `ThemeSelectionService`）：内置 `themes_zh_hans.json`（1011 个原创中文主题，覆盖自然意象、时间季节、地点空间、情绪心理、人际关系、记忆往事、日常生活、孤独存在、哲学概念、具体情境、对立矛盾 11 类，0 重复）；同次创作不重复、已确认降权、耗尽自动洗牌
- [x] **全链路兼容**：`Poem` 轻量迁移、手稿列表「命题」标记、创作详情查看原始命题、搜索匹配原始命题、备份恢复与定稿快照保留；`TypesettingStyle.showThemePrompt`（默认关闭）控制 PDF、EPUB 与网页阅读器是否展示命题

**验收记录**：
- `swift test --package-path Packages/FolioCore --filter ThemePromptTests`：全部通过（1011 主题质量与去重检查、连续 100 次抽取不重复、磁盘数据库重开迁移、搜索/备份恢复/定稿与 `showThemePrompt` 显隐）。
- `xcodebuild -project Folio.xcodeproj -scheme Folio -destination 'platform=iOS Simulator,id=CEA22549-16C0-4E41-BCFB-40B432E04024' test`：`** TEST SUCCEEDED **`。
- 本阶段完成后继续暂停，暂不进入 Phase 7。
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

---

## Phase 6.6：批量文本导入与诗歌识别（暂停 Phase 7）
**目标**：为「手稿」页面增加确定性批量文本导入与文件导入工作流，支持数百首诗歌的无损识别、预览校正、事务写入与整批撤销。

- [x] 导入入口（`ManuscriptsView` 新建菜单：新建诗歌 / 批量文本导入 / 从文件导入 TXT & Markdown，预留 DOCX 提示）
- [x] 确定性解析引擎 `PoemImportParser`：支持自动识别、9 种简体/繁体/竖排书名与引号标记（`《》`/`〈〉`/`『』`/`「」`/`︽︾`/`︿﹀`/`﹃﹄`/`﹁﹂`/`【】`，支持单独启用/禁用与混合使用、保留内部标点）、Markdown 一二级标题、自定义分隔符/标题前缀与手动拆分；UTF-8/UTF-16 BOM 与 CRLF/CR/LF 处理；正文引用不误拆；无法归属文本作为无题候选展示
- [x] 批量导入与撤销 `PoemImportService`：重复作品检测（默认跳过）、事务性批量写入（可选同时收入诗集、批量设置创作日期/题记）、导入批次持久化与一键整批撤销
- [x] 预览与校正 UI `BatchPoemImportView`：后台异步解析与写入，支持编辑标题/正文、手动拆分、合并相邻诗歌、取消标题识别并入上一首、拖动调序、部分选中及导入统计展示

**验收记录**：
- `swift test --package-path Packages/FolioCore`：27 个单元测试全部通过（含 `PoemImportTests`：简繁体混合书名号、正文引用《红楼梦》防误拆、无标题/连续标题/空正文、UTF-8/UTF-16 BOM、500 首原创测试诗批量导入 + 重复跳过 + 收入诗集 + 整批撤销）。
- `xcodebuild -project Folio.xcodeproj -scheme Folio -destination 'platform=iOS Simulator,id=CEA22549-16C0-4E41-BCFB-40B432E04024' test`：`** TEST SUCCEEDED **`（`FolioTests` 1/1 passed）。
- 本阶段完成后按计划暂停，暂不进入 Phase 7。

---

## Phase 6.7：命题创作（继续暂停 Phase 7）
**目标**：为手稿创作提供可选的本地命题灵感模式，复用原有标题位置与极简编辑流，保持自由创作不受干扰。

- [x] **创作偏好开关**（`ProfileView` → `创作偏好` → `命题创作`，默认关闭；持久化于 `AuthorProfile.promptCreationEnabled`）
- [x] **极简命题交互**（`PoemEditorView`）：开启后新建诗歌在标题区直接展示随机主题，提供「就写这个」「换一个」「自由创作」；确认后将主题填入默认标题、自动聚焦正文、隐藏操作区并快照保存 `themeID`/`themeText`/`themeCategory`/`themeSelectedAt`；未确认且未输入正文退出时不生成空白手稿
- [x] **本地主题库与抽取**（`ThemeLibrary` + `ThemeSelectionService`）：内置 `themes_zh_hans.json`（1011 个原创中文主题，覆盖自然意象、时间季节、地点空间、情绪心理、人际关系、记忆往事、日常生活、孤独存在、哲学概念、具体情境、对立矛盾 11 类，0 重复）；同次创作不重复、已确认降权、耗尽自动洗牌
- [x] **全链路兼容**：`Poem` 轻量迁移、手稿列表「命题」标记、创作详情查看原始命题、搜索匹配原始命题、备份恢复与定稿快照保留；`TypesettingStyle.showThemePrompt`（默认关闭）控制 PDF、EPUB 与网页阅读器是否展示命题

**验收记录**：
- `swift test --package-path Packages/FolioCore --filter ThemePromptTests`：全部通过（1011 主题质量与去重检查、连续 100 次抽取不重复、磁盘数据库重开迁移、搜索/备份恢复/定稿与 `showThemePrompt` 显隐）。
- `xcodebuild -project Folio.xcodeproj -scheme Folio -destination 'platform=iOS Simulator,id=CEA22549-16C0-4E41-BCFB-40B432E04024' test`：`** TEST SUCCEEDED **`。
- 本阶段完成后继续暂停，暂不进入 Phase 7。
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

---

## Phase 6.6：批量文本导入与诗歌识别（暂停 Phase 7）
**目标**：为「手稿」页面增加确定性批量文本导入与文件导入工作流，支持数百首诗歌的无损识别、预览校正、事务写入与整批撤销。

- [x] 导入入口（`ManuscriptsView` 新建菜单：新建诗歌 / 批量文本导入 / 从文件导入 TXT & Markdown，预留 DOCX 提示）
- [x] 确定性解析引擎 `PoemImportParser`：支持自动识别、9 种简体/繁体/竖排书名与引号标记（`《》`/`〈〉`/`『』`/`「」`/`︽︾`/`︿﹀`/`﹃﹄`/`﹁﹂`/`【】`，支持单独启用/禁用与混合使用、保留内部标点）、Markdown 一二级标题、自定义分隔符/标题前缀与手动拆分；UTF-8/UTF-16 BOM 与 CRLF/CR/LF 处理；正文引用不误拆；无法归属文本作为无题候选展示
- [x] 批量导入与撤销 `PoemImportService`：重复作品检测（默认跳过）、事务性批量写入（可选同时收入诗集、批量设置创作日期/题记）、导入批次持久化与一键整批撤销
- [x] 预览与校正 UI `BatchPoemImportView`：后台异步解析与写入，支持编辑标题/正文、手动拆分、合并相邻诗歌、取消标题识别并入上一首、拖动调序、部分选中及导入统计展示

**验收记录**：
- `swift test --package-path Packages/FolioCore`：27 个单元测试全部通过（含 `PoemImportTests`：简繁体混合书名号、正文引用《红楼梦》防误拆、无标题/连续标题/空正文、UTF-8/UTF-16 BOM、500 首原创测试诗批量导入 + 重复跳过 + 收入诗集 + 整批撤销）。
- `xcodebuild -project Folio.xcodeproj -scheme Folio -destination 'platform=iOS Simulator,id=CEA22549-16C0-4E41-BCFB-40B432E04024' test`：`** TEST SUCCEEDED **`（`FolioTests` 1/1 passed）。
- 本阶段完成后按计划暂停，暂不进入 Phase 7。

---

## Phase 6.7：命题创作（继续暂停 Phase 7）
**目标**：为手稿创作提供可选的本地命题灵感模式，复用原有标题位置与极简编辑流，保持自由创作不受干扰。

- [x] **创作偏好开关**（`ProfileView` → `创作偏好` → `命题创作`，默认关闭；持久化于 `AuthorProfile.promptCreationEnabled`）
- [x] **极简命题交互**（`PoemEditorView`）：开启后新建诗歌在标题区直接展示随机主题，提供「就写这个」「换一个」「自由创作」；确认后将主题填入默认标题、自动聚焦正文、隐藏操作区并快照保存 `themeID`/`themeText`/`themeCategory`/`themeSelectedAt`；未确认且未输入正文退出时不生成空白手稿
- [x] **本地主题库与抽取**（`ThemeLibrary` + `ThemeSelectionService`）：内置 `themes_zh_hans.json`（1011 个原创中文主题，覆盖自然意象、时间季节、地点空间、情绪心理、人际关系、记忆往事、日常生活、孤独存在、哲学概念、具体情境、对立矛盾 11 类，0 重复）；同次创作不重复、已确认降权、耗尽自动洗牌
- [x] **全链路兼容**：`Poem` 轻量迁移、手稿列表「命题」标记、创作详情查看原始命题、搜索匹配原始命题、备份恢复与定稿快照保留；`TypesettingStyle.showThemePrompt`（默认关闭）控制 PDF、EPUB 与网页阅读器是否展示命题

**验收记录**：
- `swift test --package-path Packages/FolioCore --filter ThemePromptTests`：全部通过（1011 主题质量与去重检查、连续 100 次抽取不重复、磁盘数据库重开迁移、搜索/备份恢复/定稿与 `showThemePrompt` 显隐）。
- `xcodebuild -project Folio.xcodeproj -scheme Folio -destination 'platform=iOS Simulator,id=CEA22549-16C0-4E41-BCFB-40B432E04024' test`：`** TEST SUCCEEDED **`。
- 本阶段完成后继续暂停，暂不进入 Phase 7。
- Simulator 实机运行：`xcrun simctl launch` 启动成功并完成截图验证。

---

## Phase 5：测试与发布准备
**目标**：完成备份恢复、全量国际化与深色适配、全面测试与性能优化。

- [x] 本地数据 JSON 备份与恢复（`BackupService` 含 SHA256 校验、合并恢复与覆盖恢复，失败不破坏原数据）
- [x] 全界面中英文国际化与深色模式逐页检查、iPhone + iPad 及横竖屏适配
- [x] 补充边界测试（空诗/超长标题/Emoji/中英文混排）、300 首性能测试与端到端全流程测试
- [x] App Icon、Privacy Manifest（`PrivacyInfo.xcprivacy`）、[RELEASE.md](file:///Users/raymond/src/folio/RELEASE.md) 发布资料与 Release 构建验证

**验收记录**：
- `swift test --package-path Packages/FolioCore`：21 个单元测试全部通过（`FolioCoreTests` 21/21 passed, 0 failures），完整覆盖从手稿创作、版本差异、编排、A5/B6/方形规格、`BookLayoutEngine` 缓存与后台分页、不可变定稿、专属赠阅、PDF 目录跳转、标准 EPUB 3 导出、SHA256 备份恢复到 300 首诗性能基准。
- `xcodebuild -project Folio.xcodeproj -scheme Folio -destination 'platform=iOS Simulator,id=CEA22549-16C0-4E41-BCFB-40B432E04024' test`：`** TEST SUCCEEDED **`（`FolioTests` 1/1 passed）。

---

## Phase 6.6：批量文本导入与诗歌识别（暂停 Phase 7）
**目标**：为「手稿」页面增加确定性批量文本导入与文件导入工作流，支持数百首诗歌的无损识别、预览校正、事务写入与整批撤销。

- [x] 导入入口（`ManuscriptsView` 新建菜单：新建诗歌 / 批量文本导入 / 从文件导入 TXT & Markdown，预留 DOCX 提示）
- [x] 确定性解析引擎 `PoemImportParser`：支持自动识别、9 种简体/繁体/竖排书名与引号标记（`《》`/`〈〉`/`『』`/`「」`/`︽︾`/`︿﹀`/`﹃﹄`/`﹁﹂`/`【】`，支持单独启用/禁用与混合使用、保留内部标点）、Markdown 一二级标题、自定义分隔符/标题前缀与手动拆分；UTF-8/UTF-16 BOM 与 CRLF/CR/LF 处理；正文引用不误拆；无法归属文本作为无题候选展示
- [x] 批量导入与撤销 `PoemImportService`：重复作品检测（默认跳过）、事务性批量写入（可选同时收入诗集、批量设置创作日期/题记）、导入批次持久化与一键整批撤销
- [x] 预览与校正 UI `BatchPoemImportView`：后台异步解析与写入，支持编辑标题/正文、手动拆分、合并相邻诗歌、取消标题识别并入上一首、拖动调序、部分选中及导入统计展示

**验收记录**：
- `swift test --package-path Packages/FolioCore`：27 个单元测试全部通过（含 `PoemImportTests`：简繁体混合书名号、正文引用《红楼梦》防误拆、无标题/连续标题/空正文、UTF-8/UTF-16 BOM、500 首原创测试诗批量导入 + 重复跳过 + 收入诗集 + 整批撤销）。
- `xcodebuild -project Folio.xcodeproj -scheme Folio -destination 'platform=iOS Simulator,id=CEA22549-16C0-4E41-BCFB-40B432E04024' test`：`** TEST SUCCEEDED **`（`FolioTests` 1/1 passed）。
- 本阶段完成后按计划暂停，暂不进入 Phase 7。

---

## Phase 6.7：命题创作（继续暂停 Phase 7）
**目标**：为手稿创作提供可选的本地命题灵感模式，复用原有标题位置与极简编辑流，保持自由创作不受干扰。

- [x] **创作偏好开关**（`ProfileView` → `创作偏好` → `命题创作`，默认关闭；持久化于 `AuthorProfile.promptCreationEnabled`）
- [x] **极简命题交互**（`PoemEditorView`）：开启后新建诗歌在标题区直接展示随机主题，提供「就写这个」「换一个」「自由创作」；确认后将主题填入默认标题、自动聚焦正文、隐藏操作区并快照保存 `themeID`/`themeText`/`themeCategory`/`themeSelectedAt`；未确认且未输入正文退出时不生成空白手稿
- [x] **本地主题库与抽取**（`ThemeLibrary` + `ThemeSelectionService`）：内置 `themes_zh_hans.json`（1011 个原创中文主题，覆盖自然意象、时间季节、地点空间、情绪心理、人际关系、记忆往事、日常生活、孤独存在、哲学概念、具体情境、对立矛盾 11 类，0 重复）；同次创作不重复、已确认降权、耗尽自动洗牌
- [x] **全链路兼容**：`Poem` 轻量迁移、手稿列表「命题」标记、创作详情查看原始命题、搜索匹配原始命题、备份恢复与定稿快照保留；`TypesettingStyle.showThemePrompt`（默认关闭）控制 PDF、EPUB 与网页阅读器是否展示命题

**验收记录**：
- `swift test --package-path Packages/FolioCore --filter ThemePromptTests`：全部通过（1011 主题质量与去重检查、连续 100 次抽取不重复、磁盘数据库重开迁移、搜索/备份恢复/定稿与 `showThemePrompt` 显隐）。
- `xcodebuild -project Folio.xcodeproj -scheme Folio -destination 'platform=iOS Simulator,id=CEA22549-16C0-4E41-BCFB-40B432E04024' test`：`** TEST SUCCEEDED **`。
- 本阶段完成后继续暂停，暂不进入 Phase 7。
- `xcodebuild -configuration Release -destination 'generic/platform=iOS' build`：`** BUILD SUCCEEDED **`。
- 真机验证：已成功在 `raymond的iPhone`（iPhone 13 Pro Max，UDID `00008110-000A19203482401E`）安装并启动 `com.folio.poetry.app`。
- TestFlight 阻塞项：当前使用个人免费团队（`Personal Team: P5XP9MKCP2`），需付费 Apple Developer Program 账号方可执行 App Store Connect / TestFlight 上传。

---

## Phase 6.1：Go 服务端与 `.folio` 诗集交换协议
**目标**：建立独立 Go HTTP 服务端与版本化 `.folio` 交换容器协议，完成 iOS 客户端接口层对接与安全隔离验证（暂不接入 COS、网页阅读器与生产部署）。

- [x] 设计并文档化 `.folio` 交换包协议（[FOLIO_PACKAGE_SPEC.md](file:///Users/raymond/src/folio/FOLIO_PACKAGE_SPEC.md)）
- [x] iOS 接口层：`FolioPackageEncoder` / `FolioPackageDecoder`、`InstallationCredentialStore`（Keychain）、`HTTPPublicationService` & `HTTPShareService`
- [x] Go 服务端（`server/`）：REST API、SQLite（`modernc.org/sqlite`）+ 迁移抽象、`ObjectStorage` 本地磁盘实现、YAML/环境变量配置、`slog` 请求追踪与隐私脱敏、限流、Docker / Compose 与 OpenAPI（`server/api/openapi.yaml`）
- [x] 安全与权限隔离：安装凭证隔离、`.folio` 路径穿越与 SHA-256 校验、口令保护与撤销立即失效（`410 Gone`）

**验收记录**：
- `cd server && go test -v ./...`：`TestEndToEndUploadMultipleSharesRevocationIsolationAndPrivacyLogs` 与 `TestSecurityPackageRejectionsAndRateLimiting` 全部通过（PASS）。
- `swift test --package-path Packages/FolioCore`：24 个单元测试全部通过（`FolioCoreTests` 21/21 + `FolioPackageAndShareTests` 3/3，0 failures）。
- `xcodebuild -project Folio.xcodeproj -scheme Folio -destination 'platform=iOS Simulator,id=CEA22549-16C0-4E41-BCFB-40B432E04024' test`：`** TEST SUCCEEDED **`（`FolioTests` 1/1 passed）。

---

## Phase 6.6：批量文本导入与诗歌识别（暂停 Phase 7）
**目标**：为「手稿」页面增加确定性批量文本导入与文件导入工作流，支持数百首诗歌的无损识别、预览校正、事务写入与整批撤销。

- [x] 导入入口（`ManuscriptsView` 新建菜单：新建诗歌 / 批量文本导入 / 从文件导入 TXT & Markdown，预留 DOCX 提示）
- [x] 确定性解析引擎 `PoemImportParser`：支持自动识别、9 种简体/繁体/竖排书名与引号标记（`《》`/`〈〉`/`『』`/`「」`/`︽︾`/`︿﹀`/`﹃﹄`/`﹁﹂`/`【】`，支持单独启用/禁用与混合使用、保留内部标点）、Markdown 一二级标题、自定义分隔符/标题前缀与手动拆分；UTF-8/UTF-16 BOM 与 CRLF/CR/LF 处理；正文引用不误拆；无法归属文本作为无题候选展示
- [x] 批量导入与撤销 `PoemImportService`：重复作品检测（默认跳过）、事务性批量写入（可选同时收入诗集、批量设置创作日期/题记）、导入批次持久化与一键整批撤销
- [x] 预览与校正 UI `BatchPoemImportView`：后台异步解析与写入，支持编辑标题/正文、手动拆分、合并相邻诗歌、取消标题识别并入上一首、拖动调序、部分选中及导入统计展示

**验收记录**：
- `swift test --package-path Packages/FolioCore`：27 个单元测试全部通过（含 `PoemImportTests`：简繁体混合书名号、正文引用《红楼梦》防误拆、无标题/连续标题/空正文、UTF-8/UTF-16 BOM、500 首原创测试诗批量导入 + 重复跳过 + 收入诗集 + 整批撤销）。
- `xcodebuild -project Folio.xcodeproj -scheme Folio -destination 'platform=iOS Simulator,id=CEA22549-16C0-4E41-BCFB-40B432E04024' test`：`** TEST SUCCEEDED **`（`FolioTests` 1/1 passed）。
- 本阶段完成后按计划暂停，暂不进入 Phase 7。

---

## Phase 6.7：命题创作（继续暂停 Phase 7）
**目标**：为手稿创作提供可选的本地命题灵感模式，复用原有标题位置与极简编辑流，保持自由创作不受干扰。

- [x] **创作偏好开关**（`ProfileView` → `创作偏好` → `命题创作`，默认关闭；持久化于 `AuthorProfile.promptCreationEnabled`）
- [x] **极简命题交互**（`PoemEditorView`）：开启后新建诗歌在标题区直接展示随机主题，提供「就写这个」「换一个」「自由创作」；确认后将主题填入默认标题、自动聚焦正文、隐藏操作区并快照保存 `themeID`/`themeText`/`themeCategory`/`themeSelectedAt`；未确认且未输入正文退出时不生成空白手稿
- [x] **本地主题库与抽取**（`ThemeLibrary` + `ThemeSelectionService`）：内置 `themes_zh_hans.json`（1011 个原创中文主题，覆盖自然意象、时间季节、地点空间、情绪心理、人际关系、记忆往事、日常生活、孤独存在、哲学概念、具体情境、对立矛盾 11 类，0 重复）；同次创作不重复、已确认降权、耗尽自动洗牌
- [x] **全链路兼容**：`Poem` 轻量迁移、手稿列表「命题」标记、创作详情查看原始命题、搜索匹配原始命题、备份恢复与定稿快照保留；`TypesettingStyle.showThemePrompt`（默认关闭）控制 PDF、EPUB 与网页阅读器是否展示命题

**验收记录**：
- `swift test --package-path Packages/FolioCore --filter ThemePromptTests`：全部通过（1011 主题质量与去重检查、连续 100 次抽取不重复、磁盘数据库重开迁移、搜索/备份恢复/定稿与 `showThemePrompt` 显隐）。
- `xcodebuild -project Folio.xcodeproj -scheme Folio -destination 'platform=iOS Simulator,id=CEA22549-16C0-4E41-BCFB-40B432E04024' test`：`** TEST SUCCEEDED **`。
- 本阶段完成后继续暂停，暂不进入 Phase 7。

---

## Phase 6.2：腾讯云 COS、资源存储与服务端部署
**目标**：接入 `TencentCOSStorage`、SHA-256 去重与引用计数安全删除、短时效预签名链接，以及与 Luminous 完全隔离的多环境配置与生产部署方案。

- [x] 检查 `~/src/Luminous/memory.md`（确认服务器 `43.142.245.121`、`ubuntu`、`~/.ssh/raymond.pem` 与 Caddy 反代现状；识别未记录的 COS 桶与子域名配置项）
- [x] 实现 `TencentCOSStorage`（COS v5 HMAC-SHA1 签名、`folio/` 前缀隔离、`x-cos-acl: private`、`x-cos-meta-sha256` 校验、失败重试与 `PresignGetURL` 短时效签名链接）
- [x] 实现 `.folio` 与图片资源的 SHA-256 内容去重、引用计数安全删除及 `GET /api/v1/shares/{shareId}/download-url`（撤销后立即拒绝签发）
- [x] 新增 `dev` / `test` / `prod` 环境配置、`compose.prod.yaml`（`127.0.0.1:18080`）、`Caddyfile.folio.example`、`folio-api.service` 及 SQLite 备份/恢复脚本
- [x] 编写 [DEPLOYMENT.md](file:///Users/raymond/src/folio/DEPLOYMENT.md) 与本地 `.gitignore` 保护的 `memory.md`

- **验收记录**：
  - `cd server && go test -v ./...`：`internal/storage`（`TestTencentCOSStoragePutGetExistsDeleteRetryAndPresign`）与 `internal/httpapi`（3 个集成测试含去重、引用计数删除与预签名链接/撤销）全部通过（PASS）。
  - `swift test --package-path Packages/FolioCore`：24 个单元测试全部通过（0 failures）。
  - **生产部署与线上验证**：已部署隔离容器 `folio-prod-api` 至 `43.142.245.121`（`/srv/folio/`，端口 `127.0.0.1:18080`），Caddy 已签发 HTTPS 证书并代理 `https://folio-api.shiverlight.cn`；`https://folio-api.shiverlight.cn/healthz` 返回 `{"database":"ok","status":"ok"}`。
  - **COS 实测与全链路闭环**：已通过 `TestLiveTencentCOSIfConfigured`（存储桶 `folio-cos-buctet-1396794569`，`ap-guangzhou`，`1.28s` PASS）及 `https://folio-api.shiverlight.cn` 全链路端到端验证（安装注册 → `.folio` 与图片资源上传 COS → 创建分享 → 获取短时效 COS 预签名链接并直连下载校验字节一致 → 撤销分享立即返回 `410 Gone` → 删除出版物清理 COS 对象）；Luminous (`https://api.shiverlight.cn/health`) 保持正常运行不受影响。

---

## Phase 6.3–6.5：网页阅读器、iOS 在线赠阅与分享管理
**目标**：完成无需安装 App 的网页诗集阅读器、iOS 在线专属赠阅工作流、分享权限管理与完整端到端验收。

- [x] **Phase 6.3 Web Reader**（`server/internal/webreader/`）：独立 HTML5/CSS/JS 阅读器（`GET /s/{shareId}`），还原封面、扉页与专属赠言、序言、可点击目录、诗歌正文（`white-space: pre-wrap` 完整保留缩进与空行）、图片插页、空白页、后记与封底；支持手机左右滑动、桌面单/双页与键盘翻页、全屏、深浅色模式、`localStorage` 阅读进度、密码校验与过期/撤销/不存在/网络异常状态处理；图片通过受权代理 `/api/v1/shares/{shareId}/assets/...` 加载，防止绕过权限直连 COS。
- [x] **Phase 6.4 iOS 在线赠阅**（`OnlineGiftShareSheet.swift`）：支持选择已有定稿或即时定稿、设置收件人/赠言/密码/有效期（1天/7天/30天/长期）/是否允许下载、真实上传进度与取消/重试、生成可访问链接与二维码、系统分享与浏览器预览，并预留 `/.well-known/apple-app-site-association` Universal Links 映射。
- [x] **Phase 6.5 分享管理与安全**：`OnlineSharesManagementView.swift` 支持在「我的」与分享面板管理全部在线赠阅（复制/分享、修改密码、调整有效期与下载权限、撤销分享、删除服务端诗集与无引用 COS 对象），并提供 Keychain 管理凭证备份/恢复、5 次密码错误锁定、内容举报（`POST /api/v1/shares/{shareId}/report`）与 `noindex` 隐私保护。

**验收记录**：
- `cd server && go test -v ./...`：`internal/httpapi` 全部 4 个集成测试（含 Web Reader、授权资产代理、禁止下载、密码锁定、举报与 AASA）及 `internal/storage` 测试全部通过（PASS）。
- `swift test --package-path Packages/FolioCore`：24 个单元测试全部通过（0 failures）。
- `xcodebuild -project Folio.xcodeproj -scheme Folio -destination 'platform=iOS Simulator,id=CEA22549-16C0-4E41-BCFB-40B432E04024' test`：`** TEST SUCCEEDED **`（`FolioTests` 1/1 passed）。

---

## Phase 6.6：批量文本导入与诗歌识别（暂停 Phase 7）
**目标**：为「手稿」页面增加确定性批量文本导入与文件导入工作流，支持数百首诗歌的无损识别、预览校正、事务写入与整批撤销。

- [x] 导入入口（`ManuscriptsView` 新建菜单：新建诗歌 / 批量文本导入 / 从文件导入 TXT & Markdown，预留 DOCX 提示）
- [x] 确定性解析引擎 `PoemImportParser`：支持自动识别、9 种简体/繁体/竖排书名与引号标记（`《》`/`〈〉`/`『』`/`「」`/`︽︾`/`︿﹀`/`﹃﹄`/`﹁﹂`/`【】`，支持单独启用/禁用与混合使用、保留内部标点）、Markdown 一二级标题、自定义分隔符/标题前缀与手动拆分；UTF-8/UTF-16 BOM 与 CRLF/CR/LF 处理；正文引用不误拆；无法归属文本作为无题候选展示
- [x] 批量导入与撤销 `PoemImportService`：重复作品检测（默认跳过）、事务性批量写入（可选同时收入诗集、批量设置创作日期/题记）、导入批次持久化与一键整批撤销
- [x] 预览与校正 UI `BatchPoemImportView`：后台异步解析与写入，支持编辑标题/正文、手动拆分、合并相邻诗歌、取消标题识别并入上一首、拖动调序、部分选中及导入统计展示

**验收记录**：
- `swift test --package-path Packages/FolioCore`：27 个单元测试全部通过（含 `PoemImportTests`：简繁体混合书名号、正文引用《红楼梦》防误拆、无标题/连续标题/空正文、UTF-8/UTF-16 BOM、500 首原创测试诗批量导入 + 重复跳过 + 收入诗集 + 整批撤销）。
- `xcodebuild -project Folio.xcodeproj -scheme Folio -destination 'platform=iOS Simulator,id=CEA22549-16C0-4E41-BCFB-40B432E04024' test`：`** TEST SUCCEEDED **`（`FolioTests` 1/1 passed）。
- 本阶段完成后按计划暂停，暂不进入 Phase 7。

---

## Phase 6.7：命题创作（继续暂停 Phase 7）
**目标**：为手稿创作提供可选的本地命题灵感模式，复用原有标题位置与极简编辑流，保持自由创作不受干扰。

- [x] **创作偏好开关**（`ProfileView` → `创作偏好` → `命题创作`，默认关闭；持久化于 `AuthorProfile.promptCreationEnabled`）
- [x] **极简命题交互**（`PoemEditorView`）：开启后新建诗歌在标题区直接展示随机主题，提供「就写这个」「换一个」「自由创作」；确认后将主题填入默认标题、自动聚焦正文、隐藏操作区并快照保存 `themeID`/`themeText`/`themeCategory`/`themeSelectedAt`；未确认且未输入正文退出时不生成空白手稿
- [x] **本地主题库与抽取**（`ThemeLibrary` + `ThemeSelectionService`）：内置 `themes_zh_hans.json`（1011 个原创中文主题，覆盖自然意象、时间季节、地点空间、情绪心理、人际关系、记忆往事、日常生活、孤独存在、哲学概念、具体情境、对立矛盾 11 类，0 重复）；同次创作不重复、已确认降权、耗尽自动洗牌
- [x] **全链路兼容**：`Poem` 轻量迁移、手稿列表「命题」标记、创作详情查看原始命题、搜索匹配原始命题、备份恢复与定稿快照保留；`TypesettingStyle.showThemePrompt`（默认关闭）控制 PDF、EPUB 与网页阅读器是否展示命题

**验收记录**：
- `swift test --package-path Packages/FolioCore --filter ThemePromptTests`：全部通过（1011 主题质量与去重检查、连续 100 次抽取不重复、磁盘数据库重开迁移、搜索/备份恢复/定稿与 `showThemePrompt` 显隐）。
- `xcodebuild -project Folio.xcodeproj -scheme Folio -destination 'platform=iOS Simulator,id=CEA22549-16C0-4E41-BCFB-40B432E04024' test`：`** TEST SUCCEEDED **`。
- 本阶段完成后继续暂停，暂不进入 Phase 7。
