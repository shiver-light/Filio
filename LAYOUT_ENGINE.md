# LAYOUT_ENGINE.md — Folio（成册）排版与分页引擎设计文档

## 1. 设计目标

`BookLayoutEngine` 与 `PaginationEngine` 是完全独立于 SwiftUI 视图层的纯排版计算模块，为阅读器（iPhone / iPad）与 PDF 导出提供一致的布局结果。

核心原则：
1. **书籍物理规格与设备屏幕分离**：基于 `BookTrimSize`（默认 A5 `420×595 pt`，支持 A4、B6、方形与自定义尺寸）进行分页计算，确保同一本书在 iPhone、iPad 与 PDF 中拥有完全一致的分页与目录页码。
2. **零截断、零丢字**：使用 CoreText `CTFramesetter` 基于真实字体度量进行精确分页，严禁按固定字符数截取。
3. **诗节与空白保真**：完整保留换行、空行、空格与缩进；跨页时优先在诗节空行（`\n\n`）处断页。

---

## 2. 输入与输出模型

- **输入（`PaginationBookInput`）**：
  - 书籍元数据（书名、副标题、作者、简介、封底寄语）。
  - 封面配置（`CoverStyle`）与全局排版配置（`TypesettingStyle`，含中英文字体、字号、字距、行距、段距、四边页边距、页码样式与 `BookTrimSize`）。
  - 有序内容快照 `[EditionItemSnapshot]`（支持单节点 `typesettingOverride` 与 `epigraphOverride`）。
  - 读者偏好（`ReaderPreferences`，仅影响阅读缩放，不修改原书装帧）。
- **输出（`PaginatedBook`）**：
  - `trimSize: BookTrimSize`
  - `pages: [BookPage]`（含 `.cover`, `.titlePage`, `.frontMatter`, `.tableOfContents`, `.chapter`, `.poem`, `.imageInsert`, `.blankPage`, `.backCover`）
  - `tocEntries: [PaginatedTOCEntry]`（含精确 `pageIndex` 与 `displayPageNumber`）

---

## 3. 分页算法与两遍扫描

1. **中英文混排属性串**：`makeAttributedString` 为正文设置中文字体与段落行距/段距，并通过正则匹配拉丁字母与数字片段，独立应用 `englishFontStyle`。
2. **CoreText 精确断页**：
   - 循环调用 `CTFramesetterCreateFrame` 获取每页可见 `CFRange`。
   - 若未到达末尾，回溯检查可见区域后半段是否存在 `\n\n` 诗节分隔；若存在且满足最小填充阈值（45%），则提前在诗节边界断页。
3. **两遍目录页码解析**：
   - 第一遍按估算目录页数完成全书排版，记录每个内容节点的精确起始页码。
   - 若实际目录页数与估算一致则直接注入；若目录跨页导致页数变化，则自动执行第二遍重排以保证页码 100% 准确。

---

## 4. 缓存与异步计算

- `BookLayoutEngine.shared` 内部维护 `NSCache<NSString, CachedLayoutBox>`，以书名、内容节点、排版配置与 `BookTrimSize` 哈希作为缓存键。
- 提供 `layoutAsync(...)` 在 `Task.detached` 后台线程计算大型诗集分页，避免阻塞主线程。
