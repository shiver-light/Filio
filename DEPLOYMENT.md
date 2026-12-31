# Folio（成册）服务端部署与对象存储指南（Phase 6.2）

本文档说明 Folio Go 服务端的环境配置、腾讯云 COS 对象存储隔离、与既有 Luminous 基础设施的完全隔离方案，以及生产部署前待确认的变更清单。

---

## 1. 环境配置与切换

| 环境 | 配置文件 | 存储驱动 | 监听地址 |
|---|---|---|---|
| 开发（Dev） | `server/configs/config.dev.yaml` | `local` (`./data/objects-dev`) | `:8080` |
| 测试（Test） | `server/configs/config.test.yaml` | `local` (`./data/objects-test`) | `127.0.0.1:18081` |
| 生产（Prod） | `server/configs/config.prod.yaml` + `.env.prod` | `cos`（支持回退 `local`） | `127.0.0.1:18080`（宿主机映射） |

所有敏感信息（`FOLIO_COS_SECRET_ID`、`FOLIO_COS_SECRET_KEY`、`FOLIO_COS_BUCKET`、`FOLIO_COS_REGION`）均通过环境变量或服务器本地 `.env.prod`（`chmod 600`）注入，**严禁提交至 Git 或写入日志**。

---

## 2. 对象存储与 COS 隔离策略

1. **驱动抽象**：`storage.ObjectStorage`（`LocalStorage` / `TencentCOSStorage`）与 `storage.Presigner`（`PresignGetURL`）。
2. **前缀隔离**：所有对象统一落在 `folio/` 前缀下：
   - `folio/publications/<sha256>.folio`
   - `folio/assets/<sha256>.<ext>`
   - `folio/temporary/share-<shareId>.folio`
3. **默认私有与防绕过**：
   - 上传 COS 时强制设置 `x-cos-acl: private` 与 `x-cos-meta-sha256`。
   - 客户端永不获取长期 COS 凭证；仅在通过分享状态、撤销状态与口令校验后，通过 `GET /api/v1/shares/{shareId}/download-url` 获取短时效（默认 600s）预签名链接。
   - 撤销分享（`POST /api/v1/shares/{shareId}/revoke`）后立即停止签发新链接并返回 `410 Gone`。
4. **SHA-256 去重与引用计数删除**：
   - 相同内容的 `.folio` 与图片资源按 SHA-256 复用存储对象。
   - 删除出版物时先查询 `CountPackageKeyReferences` / `CountAssetKeyReferences`，仅在引用归零时才删除底层对象，避免误删其他定稿或分享仍在使用的资源。

---

## 3. 与 Luminous 的基础设施隔离

参考 `~/src/Luminous/memory.md`，腾讯云服务器 `43.142.245.121` 当前运行着 Luminous（位于 `/srv/luminous/`，使用 Caddy 监听 `80`/`443`）。Folio 采用完全隔离的目录、容器、端口、数据库与日志：

- **服务器根目录**：`/srv/folio/`（与 `/srv/luminous/` 完全分离）
  - 代码与编排：`/srv/folio/app/`
  - 数据库与缓存：`/srv/folio/data/folio.db`
  - 日志与备份：`/srv/folio/logs/`、`/srv/folio/backups/`
- **容器与端口**：
  - `server/deploy/compose.prod.yaml` 启动独立容器 `folio-prod-api`，使用独立网络 `folio-prod-net`，仅绑定 `127.0.0.1:18080:8080`，不占用 `80`/`443` 与 Luminous 端口。
  - 提供独立 systemd 单元模板 `server/deploy/folio-api.service`。
- **数据库备份与恢复**：
  - 备份：`server/scripts/backup-db.sh`（基于 `sqlite3 .backup` + `gzip`）
  - 恢复：`server/scripts/restore-db.sh`（先执行 `PRAGMA integrity_check;` 校验再原子替换）

---

## 4. 生产部署变更方案（待用户确认后执行）

因 `~/src/Luminous/memory.md` 中未包含 COS 存储桶与 Folio 域名解析配置，执行生产部署前需补充并确认以下事项：

1. **待补充配置**：
   - 腾讯云 COS 独立存储桶名称（如 `folio-prod-<appid>`）与地域（如 `ap-shanghai`）。
   - 最小权限 CAM 子账号 `SecretID` / `SecretKey`（仅授权该存储桶 `folio/*` 读写删权限）。
   - 确认 API 生产域名（建议 `folio-api.shiverlight.cn` 或 `folio-api.shiverlight.date`）及 DNS 解析已指向 `43.142.245.121`。
2. **服务器部署步骤（确认后执行）**：
   - 在 `43.142.245.121` 创建 `/srv/folio/{app,data,logs,backups}`，上传代码与 `.env.prod`（`chmod 600`）。
   - 启动 `docker compose --env-file .env.prod -f compose.prod.yaml up -d --build`，验证 `curl http://127.0.0.1:18080/healthz`。
   - 在现有反向代理中追加 `server/deploy/Caddyfile.folio.example` 站点块（不改动 Luminous 既有站点配置）并重载，验证 `https://folio-api.shiverlight.cn/healthz`。
