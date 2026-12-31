# EXPORT_FORMATS.md — Folio（成册）导出格式说明

## 1. PDF 诗集（固定版式）
- **生成模块**：`PDFExportService`（复用 `BookLayoutEngine` 与 CoreText `CTFramesetterDraw`）。
- **纸张规格**：默认使用诗集自身的 `BookTrimSize`（A5 / A4 / B6 / 方形 / 自定义），更换导出尺寸时自动重算分页与目录页码。
- **文本与目录特性**：
  - 封面由统一 `BookCoverView` 渲染。
  - 扉页、题赠、序言、目录、章节、正文、后记与封底全部采用 CoreText 矢量文本，**支持文本选择、搜索与复制**。
  - 写入 `kCGPDFContextTitle`、`kCGPDFContextAuthor`、`kCGPDFContextCreator` 元数据，并通过 `PDFKit.PDFOutline` 注入可跳转目录书签。

## 2. EPUB 3 电子书（流式排版）
- **生成模块**：`EPUBExportService`（内置纯 Swift `SimpleZipBuilder`，零第三方依赖）。
- **打包结构**：
  - `mimetype`（`application/epub+zip`，首条无压缩条目）
  - `META-INF/container.xml`
  - `OEBPS/content.opf`（EPUB 3 Package Document，含 `dc:title` / `dc:creator` / `dcterms:modified`）
  - `OEBPS/nav.xhtml`（EPUB 3 `<nav epub:type="toc">` 目录）
  - `OEBPS/styles.css`（`white-space: pre-wrap;` 保留诗歌换行、空行与缩进）
  - `OEBPS/cover.xhtml`、`OEBPS/sec-*.xhtml` 与 `OEBPS/images/*`
- **兼容性**：符合 EPUB 3 规范，可直接导入 Apple Books 等兼容阅读器；流式阅读效果随阅读器字号设置自适应。

## 3. 单首诗歌图片
- **生成模块**：`PoemImageShareSheet`（基于 SwiftUI `ImageRenderer` 3x 渲染）。
- **规格**：支持自适应长图（长诗不截断）、方形（1:1）与竖版（3:4），输出高清 PNG 或 JPEG，支持保存至相册与系统分享。

## 4. 在线分享交换格式（预留）
- **数据结构**：`WebCollectionSnapshot`（含 `schemaVersion = 1`、`editionId`、元数据、装帧配置与 `[EditionItemSnapshot]`），配合 `ShareService` 协议供未来 Go 服务端接入。
