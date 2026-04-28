---
name: lisa-query-feedback
description: Query user feedback, complaints, or opinions submitted through the app by accountId. Use when asked to check what a user reported, look up their feedback or complaints, investigate a user issue, search for user-submitted logs, or find fileKeys from feedback records. Requires internal network or VPN.
---

# User Feedback Query

Queries user feedback from the internal feedback platform via internal API. Supports multiple app package names. Requires internal network or VPN access.

## API

- **Endpoint**: `POST https://YOUR_FEEDBACK_API_ENDPOINT/opinion/list-by-accountId`

## Supported Apps (pkgName)

| pkgName | App | Notes |
|---------|-----|-------|
| `com.your-company.app-name` | Primary App | **默认值** |
| `com.your-company.app-name-2` | Secondary App | 需要显式传 `--pkg-name` |

> **不要传其他 pkgName**：目前仅已配置包名的反馈在系统中有效。

## Type 行为说明（实测）

| pkgName | type=0 | type=-1 | 说明 |
|---------|--------|---------|------|
| `com.your-company.app-name` | ✅ 返回正常数据 | ❌ 返回 0 条 | 主 App 只用 type=0 |
| `com.your-company.app-name-2` | ✅ 返回所有类型 | 未实测 | 副 App type 含义不同 |

> **核心规则**：`type=0` 对两个 App 都能查到所有反馈，**永远用默认的 type=0，不要传 --type -1**。

## Usage

```bash
scripts/query.sh <accountId> [options]
```

| Flag | Default | Description |
|------|---------|-------------|
| `--page-no N` | 1 | 页码 |
| `--page-size N` | 15 | 每页条数 |
| `--date-start ISO8601` | 2024-02-28T16:00:00.000Z | 起始时间（UTC） |
| `--date-end ISO8601` | 明天此时 | 结束时间（UTC） |
| `--type N` | 0 | 反馈类型（**默认 0，勿传 -1**） |
| `--pkg-name NAME` | com.your-company.app-name | App 包名 |

## 字段差异

两个 App 的反馈结构有差异，注意额外字段：

| 字段 | Lisa | 理想汽车 | 说明 |
|------|------|---------|------|
| `moduleName` | 通常无 | ✅ 有 | 反馈模块（如"充电"） |
| `vin` | 通常无 | ✅ 有 | 车辆 VIN 码 |
| `urls` | 通常无 | ✅ 有 | 用户截图 URLs |
| `contactMobile` | 通常无 | ✅ 有 | 用户联系电话 |
| `fileKey` | ✅ | ✅ | 日志附件标识 |

查询结果表格只展示通用字段，完整数据请查看输出的 raw JSON 文件。

## Timezone

> **`--date-start` / `--date-end` 参数是 UTC 时间。**
>
> 用户反馈的 `createTime` / `occurrenceTime` 显示的是**北京时间（UTC+8）**。
> 按北京时间指定日期时，UTC = 北京时间 - 8 小时：
> - 北京时间 4-24 全天 → `--date-start 2026-04-23T16:00:00.000Z --date-end 2026-04-24T15:59:59.000Z`
>
> 实践上推荐放宽 ±1 天来避免误算：
> - 查"北京时间 4-24 的反馈" → `--date-start 2026-04-23T00:00:00.000Z --date-end 2026-04-25T15:59:59.000Z`

## Examples

```bash
# 查主 App 用户的最新反馈（默认）
scripts/query.sh 1234567890123456789

# 查副 App 用户的反馈
scripts/query.sh 9876543210987654321 --pkg-name com.your-company.app-name-2

# 查北京时间 4-24 当天的反馈（UTC 放宽 ±1 天容错）
scripts/query.sh 1234567890123456789 \
  --date-start 2026-04-23T00:00:00.000Z \
  --date-end 2026-04-25T15:59:59.000Z

# 分页查询
scripts/query.sh 1234567890123456789 --page-no 2 --page-size 5
```

## Output

脚本输出三部分内容：

1. **摘要**：用户昵称、手机号、反馈总数
2. **表格**：ID、时间、版本、系统、type、是否有 fileKey、内容摘要
3. **fileKey 列表**：所有反馈中携带的日志附件标识，可直接用于后续日志下载流程

原始 JSON 会保存到 `/tmp/lisa-feedback-XXXXXX.json`，用于查看完整字段（如汽车 App 的 `moduleName`/`vin`/`urls` 等）。

## Not This Skill

- 查询/下载用户日志 → 用日志下载 skill，不在本 skill 范围内
- 查询眼镜固件反馈 → 仍用此 skill（眼镜日志上传归为 Lisa App type=6）
- 车控 App 以外的第三方反馈 → 不在本 API 范围内

## Missing AccountId

如果用户未提供 accountId，必须向用户询问：

> "请提供用户 ID（accountId），才能查询反馈记录。"

