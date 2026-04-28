---
name: lisa-log-download
description: Query app log file records via the SIADA MCP service, and download/extract log files by fileKey. Download uses OIS path via SIADA MCP getOisAuth — no token maintenance needed. Use when asked to query log files, download device logs, look up feedback file records, or retrieve and extract a log file by fileKey. Requires internal network or VPN and ois-download skill installed.
---

# Log Download

Two capabilities:
1. **Query** log file records from SIADA MCP service (when fileKey is unknown)
2. **Download + extract** a log file by `fileKey` (via OIS/Baidu BOS STS)

Entity code is fixed to `YOUR_ENTITY_CODE`.

> **唯一下载路径**：只保留 OIS 路径（通过 SIADA MCP 获取 Baidu BOS STS 凭证），无需手动维护任何 token。

---

## 日志包与源码的对应关系（核心概念）

每次用户反馈通常会产生**两份日志**，分别对应不同的源码仓库：

| 日志包类型 | fileKey 路径特征 | 对应源码 | 对应文档 |
|---|---|---|---|
| **App 日志**（iOS） | `ios/` + 无设备后缀 | `~/your-repos/ios-app/` | `~/your-repos/docs/ios-app/` |
| **App 日志**（Android） | `Android/` + 无设备后缀 | `~/your-repos/android-app/` | `~/your-repos/docs/android-app/` |
| **设备日志** | 文件名包含设备标识 | `~/your-repos/device-firmware/` | `~/your-repos/docs/device-firmware/` |

**通信 SDK** 是 iOS 和 Android 共用的通信库，凡是涉及 BLE 连接、WiFi 传输、音频流的日志，源码同时要查：
- App 侧：iOS App 或 Android App 仓库
- 协议层：`~/your-repos/comm-sdk/`（文档：`~/your-repos/docs/comm-sdk/`）

**分析原则**：
1. App 日志 → 定位 App 侧问题（UI 流程、业务逻辑、网络请求）
2. 眼镜日志 → 定位固件侧问题（蓝牙事件、WiFi 信道、Activity 状态机、MCP 工具执行）
3. 两份日志同时分析时，用时间戳对齐（见 `issue-analysis-workflow.md` 时间对齐方法）

---

## Part 1: Query Log Records

Use this when you have an `accountId` but no `fileKey`. Results include the `fileKey` needed for download.

### Service

- **Endpoint**: `POST https://YOUR_SIADA_MCP_ENDPOINT/mcp`
- **Auth**: Bearer token from `~/.siada/api_key`（兼容旧路径 `~/.crs/api_key`）
- **Network**: Internal only — VPN required

### Usage

```bash
scripts/query-logs.sh --page_no <n> --page_size <n>
```

| Flag | Required | Description |
|------|----------|-------------|
| `--page_no` | yes | Page number (starts at 1) |
| `--page_size` | yes | Records per page |
| `--tool_id` | no | MCP tool ID (default: `YOUR_LOG_QUERY_TOOL_ID`) |

Two implementations:
- `scripts/query-logs.sh` — bash + curl + jq, no extra deps (recommended)
- `scripts/mcp-client.js` — Node.js ≥ 14 alternative

### Output Fields

Each record includes:
- `accountId` — user account ID
- `fileKey` — path used to fetch presigned download URL
- `fileName` — original file path on device
- `fileSize` — bytes
- `appVersion`, `deviceType`, `deviceId`, `reportTime`, `vin`

---

## Part 2: Download + Extract by fileKey

### Flow

```
fileKey → SIADA MCP (getOisAuth) → Baidu BOS STS credentials
    → pre-signed URL → download → extract
```

### Usage

```bash
scripts/download-by-ois.sh <fileKey> [output_dir]
```

| Argument | Required | Description |
|----------|----------|-------------|
| `fileKey` | yes | Path from log query or feedback record |
| `output_dir` | no | Default: `/tmp/lisa_logs` |

### Prerequisites

- `/workspace/skills/ois-download/` 已安装
- Python `baidubce` 包：`pip3 install baidubce`
- `~/.siada/api_key` — SIADA MCP 认证密钥（标准路径；兼容旧路径 `~/.crs/api_key`）

### Example

```bash
scripts/download-by-ois.sh \
  "com.your-company.datacenter/ios/2026_03_28/UUID_xxx.zip.z" \
  /tmp/app_logs
```

Extracted structure:
```
extracted_xxx/
  logs/
    2026-03-27 10:44:23:732.log   # main app logs
    rtc/logs/agora/               # Agora RTC SDK logs
    bstLog/                       # BST video/image SDK logs
```

### File Format

`.zip.z` files are standard ZIP archives (not gzip), despite the `.z` extension.
The script detects by magic bytes and handles both formats.

---

## Log Format (Glasses Logs)

Glasses log files (`sys_log/glasses_*.log`) use two timestamp formats:

**1. Relative timestamp (per line)**
```
   1/      868/I/NONE  /   4 | HARDWARE STATS: Started with interval 10000 ms
<seq> / <ms> / <level> / <module> / <thread> | <message>
```
- `ms` — milliseconds since device boot (relative, not UTC)
- `level` — I=INFO, D=DEBUG, W=WARN, E=ERROR
- Useful for measuring intervals between events

**2. UTC anchor via `[UA]` events**
```
0310/  10383/I/main | [UA] 2026-03-28 00:54:20 [FIRMWARE_VERSION] LIG_b8da0718@...
```
- `[UA]` lines carry real UTC time, enabling absolute time calculation for any line:
  ```
  absolute_time = anchor_utc + (line_ms - anchor_ms) / 1000
  ```
- Example: line at `868ms`, anchor `10383ms → 00:54:20`
  → `00:54:20 - 9.515s = 2026-03-28 00:54:10.485`

**Header fields** (at file start, before numbered lines):
- `SW_VER` — glasses firmware version
- `LILY_SW_VER` — companion chip firmware version
- `BUILD_DATE` — build timestamp
- `REV_INFO` — git hash + branch

---

## End-to-End Workflow

```bash
# 步骤 1：fileKey 未知时，先用 SIADA 查询
scripts/query-logs.sh --page_no 1 --page_size 20
# → 从结果中找到 fileKey

# 步骤 2：用 OIS 路径下载（唯一下载路径）
scripts/download-by-ois.sh <fileKey> [output_dir]
```

### SIADA API key 配置

ApiKey 申请地址：

`https://YOUR_APIKEY_MANAGEMENT_PORTAL/resource/apikeys`

申请时建议新建一个专用 key，并至少勾选以下 **3 个接口资源**：

- `手机日志下载`
- `getOisAuth`
- `queryFileRecordV2`

接口资源与能力对应关系：

- `queryFileRecordV2`：用于查询日志记录并拿到 `fileKey`
- `getOisAuth`：用于 OIS 下载链路，获取 Baidu BOS STS 临时凭证
- `手机日志下载`：用于日志下载相关能力，建议一并勾选，避免权限不完整

标准配置路径：

```bash
mkdir -p ~/.siada
echo "sk_your_key" > ~/.siada/api_key
chmod 600 ~/.siada/api_key
```

如果本地仍使用旧路径 `~/.crs/api_key`，脚本会兼容读取，但建议迁移到 `~/.siada/api_key`。

推荐配置步骤：

1. 打开 ApiKey 管理页：`https://YOUR_APIKEY_MANAGEMENT_PORTAL/resource/apikeys`
2. 点击“生成 ApiKey”，创建一个新的 key
3. 勾选 `手机日志下载`、`getOisAuth`、`queryFileRecordV2`
4. 复制生成的 key
5. 写入 `~/.siada/api_key`

常见失败原因：

- 未勾选 `queryFileRecordV2` → `query-logs.sh` 查询失败
- 未勾选 `getOisAuth` → `download-by-ois.sh` 下载失败
- API key 未写入 `~/.siada/api_key`，或文件为空 / 权限不正确 → 脚本报找不到 key
- 未连接内网或 VPN → MCP initialize 失败，或出现 WAF 拦截

---

## 日志文件清理规则

日志文件默认下载到 `/tmp/lisa_logs/`，按以下规则管理：

**下载完成后立即执行**：
```bash
# 删除 zip 原包，只保留解压目录
find /tmp/lisa_logs -name "*.zip.z" -not -type d -delete
find /tmp/lisa_logs -name "*.zip" -not -type d -delete
```

**超过 7 天自动清理**：
```bash
# 清理 7 天前的解压目录和用户目录
find /tmp/lisa_logs -mindepth 1 -maxdepth 1 -mtime +7 | xargs rm -rf
```

**手动全量清理**（分析完毕后）：
```bash
rm -rf /tmp/lisa_logs/*
```

**原则**：zip 原包解压后即可删除；解压目录保留 7 天供复查。

---

## 参考文档（按需读，不要预加载）

日志分析时按需参考以下文档，避免每次从零推断：

| 场景 | 文档 | 最有用的章节 |
|---|---|---|
| 时间戳换算 / 分析流程 | `~/your-repos/docs/common/issue-analysis-workflow.md` | 时间戳批量换算模板、源码直搜命令 |
| App 日志含义不明 | `~/your-repos/docs/common/log-system.md` | 日志 tag 列表 |
| 设备日志链路 | `~/your-repos/docs/common/device-log-flow.md` | 全链路 |
| iOS App 日志 → 模块定位 | `~/your-repos/docs/ios-app/architecture.md` | 模块速查 |
| Android App 日志 → 模块定位 | `~/your-repos/docs/android-app/architecture.md` | 多进程架构 |
| **设备日志 → 事件/状态定位** | `~/your-repos/docs/device-firmware/architecture.md` | 相关章节 |
| BLE/WiFi/音频流（App + 设备两侧） | `~/your-repos/docs/comm-sdk/` | API 指南 |

**关键原则（来自 2026-03-29 教训）**：日志是现象，源码是证据。P0/P1 结论必须已查源码，给出文件路径 + 代码片段 + 修复 diff。

### 文档缺失 / 过期处理规则

> **文档是加速路径，源码是权威。两者不符时源码优先，并立即更新文档。**

**文档缺失时**：
- 直接 `grep -rn` 搜源码（参考 `issue-analysis-workflow.md` 源码直搜命令表）- 分析完成后，将新发现补写到对应文档对应章节，避免下次重复劳动

**文档与源码不符时**（分析过程中发现）：
- 以源码为准得出结论
- 分析结束后当场更新文档：
  ```
  # 追加到文档末尾或对应章节
  > **更新 YYYY-MM-DD**：XXX 逻辑已变更，原描述有误，正确为 YYY（源码：path/to/file.rs:L123）
  ```

**判断文档是否可信**：
- 文档顶部有 `> 更新于 YYYY-MM-DD` → 与最近一次相关 commit 时间对比，差距 > 1 个月需验证
- 文档描述的方法名 / 常量 / 状态枚举 → 用 `grep -n` 确认在源码中确实存在
- 不确定时：读文档获取方向，查源码确认细节，两步走
