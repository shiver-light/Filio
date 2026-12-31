# AGENTS.md — Folio（成册）开发协作与工程规范

本文档为在 `folio` 仓库中工作的开发者与 AI Agent 提供工程约定、架构边界、开发流程与验收要求。

---

## 1. 项目概述

**Folio（成册）** 是一款原生 iOS 私人文学创作与电子诗集出版工具（最低支持 iOS 17，SwiftUI + SwiftData），核心理念为：**每个人都可以拥有一本自己的诗集。**

产品定位：
- 离线优先、无需注册与登录。
- 非社交社区、非普通笔记软件、不引入 AI 写诗/续写/润色。
- 不引入非必要第三方依赖，全部基于 Apple 原生框架（SwiftUI, SwiftData, PDFKit / CoreText, ImageRenderer, UniformTypeIdentifiers 等）。

---

## 2. 仓库与模块化结构

```text
folio/
├── AGENTS.md                 # Agent 与工程规范
├── PRD.md                    # 产品需求文档
├── ARCHITECTURE.md           # 系统架构与数据模型设计
├── UI.md                     # 视觉规范与界面设计系统
├── ROADMAP.md                # 分阶段开发路线与验收记录
├── project.yml               # XcodeGen 工程配置
├── Packages/
│   └── FolioCore/            # 核心业务与数据模块（Local Swift Package）
│       ├── Package.swift
│       ├── Sources/FolioCore/
│       │   ├── Models/       # SwiftData @Model 与值类型配置
│       │   ├── Persistence/  # ModelContainer、Repository、Backup/Restore
│       │   ├── Services/     # 版本历史、排版分页、导出、ShareService 协议
│       │   └── Theme/        # 设计 Token、字体回退与纸张色板
│       └── Tests/FolioCoreTests/
└── Folio/                    # iOS App 主工程（UI 层与入口）
    ├── App/                  # FolioApp 入口、根导航、环境注入
    ├── Features/
    │   ├── Bookshelf/        # 书架、诗集创建与编排、阅读器
    │   ├── Manuscripts/      # 手稿列表、搜索筛选、极简编辑器、历史版本
    │   └── Profile/          # 作者笔名、默认偏好、备份恢复、导出记录
    ├── Components/           # 通用文学风格 UI 组件
    └── Resources/            # Assets、Localizable.xcstrings（zh-Hans, en）
```

---

## 3. 核心工程约束

1. **严格分层**：
   - `FolioCore` 不得直接依赖 UI 页面视图；SwiftData 模型、业务逻辑、快照生成、导出渲染与测试逻辑沉淀在 `FolioCore`。
   - `Folio` App 层负责 SwiftUI 视图、交互状态与系统分享/相册集成。
2. **数据独立性红线**：
   - `Poem`（手稿）、`Collection`（诗集草稿态）与 `Edition`（定稿快照）三者相互独立。
   - 删除 `CollectionItem` 不得删除原始 `Poem`；修改 `Poem` 不得改变已生成的 `Edition` 快照。
   - 换行、空行、空格与缩进必须原样持久化与渲染，禁止擅自 trim 或折叠空白。
3. **无假实现原则**：
   - 严禁使用空实现、假数据成功提示或占位按钮冒充已完成功能。
   - 预留接口（如 `ShareService`）必须有清晰协议定义，UI 中不得暴露未实现的虚假分享链接。
4. **阶段推进纪律**：
   - 严格按 `ROADMAP.md` 中 Phase 1 → Phase 5 顺序推进，每阶段必须编译通过并运行对应单元测试后方可进入下一阶段。
5. **代码质量**：
   - 优先使用值类型与明确的状态流；避免重复逻辑；保持函数短小单一职责；新类型与公共方法需附带简洁注释说明设计意图。
6. **国际化与深浅色模式**：
   - 所有用户可见文案必须使用国际化 Key（支持 `zh-Hans` 与 `en`）。
   - 所有颜色必须适配浅色模式与深色模式（通过语义化 Token 或 `ColorScheme` 适配）。

---

## 4. 构建与测试命令

仓库使用 `xcodegen` 生成 `.xcodeproj`（若修改 `project.yml` 或新增文件，需重新运行 `xcodegen generate`）：

```bash
# 生成 Xcode 工程
xcodegen generate

# 编译 iOS App
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild -project Folio.xcodeproj -scheme Folio \
  -destination 'generic/platform=iOS Simulator' build

# 运行单元测试（FolioCoreTests / FolioTests）
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild -project Folio.xcodeproj -scheme Folio \
  -destination 'platform=iOS Simulator,name=iPhone 16' test
```

> 注：若本机默认 `xcode-select` 指向 CommandLineTools，请显式传入 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`。
