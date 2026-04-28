---
name: jira-bug-analysis
description: JIRA Bug 端到端分析。自动拉取 JIRA issue、下载附件（日志/截图/视频）、按时间锚定法分析日志和源码、生成结构化分析报告。分析报告先提交给用户确认，经确认后才发布到 JIRA 评论。触发场景：用户提供 JIRA key 或 JIRA URL 要求分析 bug。
---

# JIRA Bug 分析

## 触发

用户提供 JIRA key（如 `PRJ-123`）或完整 URL（如 `https://jira.your-company.com/browse/PRJ-123`）。

## 整体流程

```
JIRA key
  ↓
1. 拉取 Bug 信息（标题、状态、指派人、描述、附件列表）
  ↓
2. 下载并解压所有附件（日志、截图、视频）
  ↓
3. 识别附件类型：App 日志 / 眼镜日志 / 截图 / 视频
  ↓
4. 确定 Bug 时间窗口（occurrenceTime + 截图时间 + 描述）
  ↓
5. 日志分析 + 源码对照（按时间锚定法）
  ↓
6. 生成结构化分析报告
  ↓
7. 提交报告给用户确认  ← 停在这，等用户确认
  ↓
8. 用户确认可以评论 → 发 JIRA 评论
  ↓
9. 归档报告到 reports/ + 更新 INDEX.md
```

## 附件类型识别

### 下载附件

通过 JIRA REST API 获取附件列表，用 curl 下载：

```bash
# 获取附件列表
curl -s -H "Authorization: Bearer <PAT>" \
  "https://jira.your-company.com/rest/api/2/issue/{KEY}" | jq '.fields.attachment[]'

# 下载附件（attachment.content 字段为 URL）
curl -s -L -H "Authorization: Bearer <PAT>" \
  -o "{filename}" "{attachment.content}"
```

JIRA PAT 存储在 `~/.claude/settings.json` 的 `plugins.jira-integration.personalAccessToken`。

### 类型识别规则

| 文件名特征 | 类型 | 对应源码 |
|---|---|---|
| `Android/...feedback-log.zip` 或 `.zip.z` | Android App 日志 | android-app/ |
| `ios/...*.zip` 或 `.zip.z` | iOS App 日志 | ios-app/ |
| 文件名含设备标识（如 `glasses` 等） | 设备固件日志 | device-firmware/ |
| `*.png` / `*.jpg` / `*.jpeg` | 截图 | 提取截图上的系统时间作时间锚点 |
| `*.mp4` / `*.mov` / `*.webm` | 问题发生视频 | 用 ffmpeg 提取关键帧获取时间戳 |

### 截图处理

截图上可能包含关键信息：
- **系统状态栏时间**：用于校准问题发生时间
- **App 界面内容**：用于在日志中定位对应操作
- **错误弹窗**：直接记录错误信息

使用 `read` 工具（支持图片）查看截图内容，从中提取时间线索。

### 视频处理

视频用于观察问题复现过程：
- 使用 `video-frames` skill 提取关键帧
- 关注视频开头的系统时间、App 界面状态
- 关注问题发生时的关键操作

## 时间窗口确定

### 时间优先级

1. **视频/截图上的系统时间** > **occurrenceTime** > **日志起止时间**
2. 截图/视频时间通常最准确（系统自动生成，不可篡改）
3. occurrenceTime 是用户手动填写，可能有偏差
4. 日志起止时间提供分析边界

### 时间窗口计算

```
问题时间窗口 = [参考时间 - 10min, 参考时间 + 5min]
分析窗口 = [窗口起点 ∩ 日志起点, 窗口终点 ∩ 日志终点]
日志缺口 = 日志终点 < 窗口终点 时声明
```

## 时间锚定根因分析法

详见 `git-docs/common/issue-analysis-workflow.md` 中的"时间锚定根因分析法（Time-Anchored RCA）"章节。

核心步骤：
1. 确定 Bug 时间窗口
2. 列出窗口内所有日志事件
3. 逐一验证候选根因的时间重合度
4. 用排除法收敛到唯一/少数根因

**候选根因排查模板**：

| 异常信号 | 最后发生时间 | Bug 窗口内是否持续 | 能否解释现象 | 结论 |
|----------|------------|-------------------|-------------|------|
| ... | ... | ✅/❌ | ✅/❌ | 根因/排除 |

## 日志 → 源码对应关系

| 日志类型 | 源码仓库 | 文档 |
|---|---|---|
| iOS App 日志 | `~/your-repos/ios-app/` | `~/your-repos/docs/ios-app/` |
| Android App 日志 | `~/your-repos/android-app/` | `~/your-repos/docs/android-app/` |
| 设备固件日志 | `~/your-repos/device-firmware/` | `~/your-repos/docs/device-firmware/` |
| BLE/WiFi/音频流 | `~/your-repos/comm-sdk/`（iOS+Android 共用） | `~/your-repos/docs/comm-sdk/` |

## 分析报告生成

### 报告模板

```markdown
---
id: RPT-{YYYYMMDD}-{HHMMSS}-{jira-key}
date: {YYYY-MM-DD HH:MM:SS}
subject: {JIRA Key} {Bug 标题}
tags: [jira, {platform}, {module}, {key}]
---

# {JIRA Key} 根因分析

## Bug 信息
- **Key**: ...
- **标题**: ...
- **状态**: ...
- **指派人**: ...
- **报告人**: ...
- **创建时间**: ...
- **附件**: ...
- **设备/系统**: ...

## Bug 时间窗口
- occurrenceTime: ...
- 截图/视频时间: ...（如有）
- 日志起止: ...
- 日志缺口: ...（如有，必须声明）
- 分析窗口: ...

## 附件识别
| 文件名 | 类型 | 大小 | 处理状态 |
|--------|------|------|---------|
| ... | ... | ... | ... |

## 日志时间线
（关键事件按时间顺序列出，含原始日志片段）

## 根因结论
（候选根因排查表 + 最终结论）

## 涉及源码
| 文件 | 路径 | 关键行 |
|------|------|--------|
| ... | ... | ... |

## 建议修复方向
| 优先级 | 修复方向 |
|--------|---------|
| P0 | ... |
| P1 | ... |

## 报告质量自查
- [ ] 已做时间锚定
- [ ] 关键字段从日志原文引用
- [ ] 每个根因有源码证据
- [ ] 已排除时间不重合的异常
- [ ] 日志缺口已声明（如有）
```

## 发布规范（强制）

### 顺序

```
分析报告完成
  ↓
1. 归档到 /workspace/reports/jira-bugs/RPT-{YYYYMMDD}-{HHMMSS}-{jira-key}.md
  ↓
2. 更新 /workspace/reports/INDEX.md（JIRA Bug 分析 分区）
  ↓
3. ⚠️ 发布 JIRA 评论：必须用户明确说"评论到 JIRA"才可执行
```

### 禁止

- ❌ 分析完直接发 JIRA 评论
- ❌ 先发表再发 Update 修正
- ❌ 用户未明确说"评论到 JIRA"就自动发布

**默认行为**：分析完成后只归档本地文档 + 更新 INDEX.md，不发布 JIRA 评论。

### JIRA 评论要求

- 只发最终版，不留中间过程
- 每个根因附带日志证据 + 源码证据
- 已排除的候选根因简要说明排除理由
- 明确指出日志缺口（如有）

## JIRA API 凭证

存储在 `~/.claude/settings.json`：

```json
{
  "plugins": {
    "jira-integration": {
      "baseUrl": "https://jira.your-company.com",
      "username": "your-username",
      "personalAccessToken": "..."
    }
  }
}
```

## 依赖 Skills

| Skill | 用途 |
|-------|------|
| `jira-integration` | JIRA REST API 访问（读 issue、下载附件、发评论） |
| `video-frames` | 视频关键帧提取 |

## 典型工作模式

用户说："分析 PRJ-12345"

我执行：
1. 拉取 JIRA 信息
2. 下载附件
3. 识别附件类型
4. 确定时间窗口
5. 日志分析 + 源码对照
6. 生成报告
7. **提交报告给用户**："分析报告已完成，内容如下。确认无误后我可以发到 JIRA 评论。"
8. 等待用户确认
9. 用户确认后 → 发 JIRA 评论 + 归档
