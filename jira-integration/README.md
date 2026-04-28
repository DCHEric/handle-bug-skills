# JIRA 集成技能 - Claude Code

用于 Claude Code 的 JIRA 和 Confluence 集成技能，通过 REST API 实现无缝对接。可以查询问题、创建工单、更新状态，并直接在 Claude Code 会话中访问文档。

## 功能特性

- 🔍 **搜索问题** - 使用 JQL (JIRA 查询语言) 查询 JIRA
- 📝 **创建问题** - 创建任务、缺陷、故事等各类问题
- 🔄 **更新状态** - 在工作流中转换问题状态
- 💬 **添加评论** - 对现有问题添加评论
- 📚 **Confluence 访问** - 查询和阅读 Confluence 文档
- 🔐 **安全** - 使用个人访问令牌（PAT）和 Bearer 认证
- 🚀 **高效** - 可在所有会话中复用客户端

## 前置要求

- 已安装 Claude Code CLI
- 可访问 JIRA 实例（Cloud、Server 或 Data Center）
- JIRA 用户名和个人访问令牌（PAT）

## 安装步骤

### 步骤 1: 复制技能文件

将 `jira-integration` 文件夹复制到 Claude Code 技能目录：

```bash
# 复制技能到 Claude Code 技能目录
cp -r jira-integration ~/.claude/skills/
```

### 步骤 2: 配置凭证

创建或编辑 `~/.claude/settings.json` 并添加 JIRA 凭证：

```json
{
  "plugins": {
    "jira-integration": {
      "baseUrl": "https://jira.your-company.com",
      "username": "your-username",
      "personalAccessToken": "your-personal-access-token"
    }
  }
}
```

**如需访问 Confluence**，添加 `confluenceUrl`：

```json
{
  "plugins": {
    "jira-integration": {
      "baseUrl": "https://jira.your-company.com",
      "confluenceUrl": "https://confluence.your-company.com",
      "username": "your-username",
      "personalAccessToken": "your-personal-access-token"
    }
  }
}
```

### 步骤 3: 保护配置文件

设置凭证文件权限：

```bash
chmod 600 ~/.claude/settings.json
```

### 步骤 4: 验证安装

重启 Claude Code 并测试技能：

```bash
# 让 Claude 查询 JIRA
claude "显示项目 ABC 中的所有开放问题"
```

## 配置说明

### 获取 JIRA URL

根据部署方式不同，JIRA 基础 URL 有所差异：

- **JIRA Cloud**: `https://your-company.atlassian.net`
- **JIRA Server/Data Center**: `https://jira.your-company.com`

### 获取个人访问令牌（PAT）

现代 JIRA 实例推荐使用个人访问令牌（Personal Access Token）进行认证：

**JIRA Cloud:**
1. 访问 https://id.atlassian.com/manage-profile/security/api-tokens
2. 点击 "Create API token"
3. 复制 token 并在 settings.json 中用作 personalAccessToken

**JIRA Server/Data Center:**
1. 登录 JIRA
2. 进入：设置 → 个人访问令牌（或 安全性 → API 令牌）
3. 点击 "创建令牌"
4. 复制生成的令牌

### 配置文件位置

配置文件必须位于：`~/.claude/settings.json`

不同系统的路径：
- **macOS/Linux**: `/Users/your-username/.claude/settings.json`
- **Windows**: `C:\Users\your-username\.claude\settings.json`

## 使用示例

配置完成后，直接让 Claude 与 JIRA 交互：

### 搜索问题

```
"显示项目 OTA 中所有开放的问题"
"查找项目 ABC 中高优先级的缺陷"
"列出分配给我且状态为进行中的问题"
"显示最近 7 天创建的问题"
```

### 创建问题

```
"在项目 OTA 中创建一个新缺陷：登录按钮无法工作"
"向项目 ABC 添加任务：更新文档"
```

### 更新问题

```
"将问题 OTA-123 移动到进行中状态"
"关闭问题 ABC-456"
"给问题 OTA-789 添加评论：已在 PR #42 中修复"
```

### 查询 Confluence

```
"查找关于认证的 Confluence 页面"
"显示 API 文档页面"
```

## JQL 查询模式

技能支持完整的 JIRA 查询语言 (JQL)。常用模式：

```jql
# 项目中所有开放问题
project = OTA AND status = Open

# 分配给我的问题
assignee = currentUser() AND status != Done

# 最近的问题
created >= -7d ORDER BY created DESC

# 高优先级缺陷
project = OTA AND issuetype = Bug AND priority = High

# 多状态问题
status in (Open, "In Progress", Reopened)

# 今天更新的问题
updated >= startOfDay()
```

## Python API

技能提供可复用的 Python 代码。在脚本中使用方法：

```python
# 加载配置并创建客户端
from jira_client import JiraClient

client = JiraClient()  # 自动从 ~/.claude/settings.json 加载

# 搜索问题
results = client.search_issues("project = OTA AND status = Open")
for issue in results['issues']:
    print(f"{issue['key']}: {issue['fields']['summary']}")

# 获取特定问题
issue = client.get_issue("OTA-123")
print(issue['fields']['description'])

# 创建问题
new_issue = client.create_issue(
    project_key="OTA",
    summary="新功能需求",
    description="详细描述"
)
print(f"已创建: {new_issue['key']}")

# 更新状态
transitions = client.get_transitions("OTA-123")
for t in transitions['transitions']:
    print(f"{t['id']}: {t['name']}")

client.transition_issue("OTA-123", transition_id="31")
```

## 故障排除

### 认证失败 (401)

**问题**: "401 Unauthorized" 错误

**解决方案**:
- 验证 `~/.claude/settings.json` 中的用户名和密码
- JIRA Cloud 使用：邮箱 + API token（非密码）
- JIRA Server 使用：用户名 + 密码
- 通过浏览器登录验证凭证是否正确

### 配置文件未找到

**问题**: "Claude Code settings not found"

**解决方案**:
- 确保 `~/.claude/settings.json` 存在
- 检查文件路径是否适合当前操作系统
- 验证 JSON 语法是否正确（使用 JSON 验证器）

### CORS 错误（浏览器）

**问题**: 在浏览器中运行时出现 CORS 错误

**解决方案**: JIRA 不支持直接的浏览器请求。请使用 Python 脚本或 Node.js 后端。

### 无效转换 (400)

**问题**: 更新状态时出现 "Invalid transition" 错误

**解决方案**:
- 始终先调用 `get_transitions()` 查看可用转换
- 转换 ID 因工作流和当前状态而异
- 并非所有转换在所有状态下都可用

### 项目未找到 (404)

**问题**: "Project ABC not found"

**解决方案**:
- 验证项目键是否正确（区分大小写）
- 确保有权限访问该项目
- 先列出所有项目：`client.list_projects()`

### 连接超时

**问题**: 连接超时

**解决方案**:
- 检查 JIRA URL 是否正确且可访问
- 验证网络连接（可能需要 VPN）
- 先在浏览器中访问 JIRA

## 安全最佳实践

1. **永不提交凭证** - 将 `settings.json` 添加到 `.gitignore`
2. **使用 API Tokens** - 优先使用 API token 而非密码
3. **限制权限** - 使用 `chmod 600 ~/.claude/settings.json`
4. **定期轮换** - 定期重新生成 API token
5. **独立账户** - 自动化使用专用服务账户

## API 参考

### 可用操作

| 操作 | 描述 |
|------|------|
| `search_issues(jql)` | 使用 JQL 搜索问题 |
| `get_issue(key)` | 通过键获取问题详情 |
| `create_issue()` | 创建新问题 |
| `get_transitions(key)` | 获取可用状态转换 |
| `transition_issue(key, id)` | 更新问题状态 |
| `add_comment(key, text)` | 给问题添加评论 |
| `list_projects()` | 列出所有可访问项目 |
| `get_project(key)` | 获取项目详情 |

### JIRA REST API 端点

| 端点 | 方法 | 用途 |
|------|------|------|
| `/rest/api/2/search` | GET | 搜索问题 |
| `/rest/api/2/issue/{key}` | GET | 获取问题 |
| `/rest/api/2/issue` | POST | 创建问题 |
| `/rest/api/2/issue/{key}/transitions` | GET/POST | 管理转换 |
| `/rest/api/2/issue/{key}/comment` | POST | 添加评论 |
| `/rest/api/2/project` | GET | 列出项目 |

## 支持

### 文档

- [JIRA REST API 文档](https://docs.atlassian.com/software/jira/docs/api/REST/latest/)
- [JQL 参考](https://support.atlassian.com/jira-software-cloud/docs/use-advanced-search-with-jira-query-language-jql/)
- [Claude Code 文档](https://github.com/anthropics/claude-code)

### 常见问题

查看 `~/.claude/skills/jira-integration/SKILL.md` 获取详细实现模式和故障排除。

### 获取帮助

如遇到问题：
1. 查看上述故障排除部分
2. 查看 SKILL.md 文件获取详细示例
3. 验证 JIRA 凭证在浏览器中是否有效
4. 检查 JIRA 系统状态和权限

## 贡献

发现 bug 或想改进技能？

1. Fork 仓库
2. 进行修改
3. 充分测试
4. 提交 pull request

## 许可证

此技能按原样提供，供 Claude Code 使用。可自由修改和分发。

## 更新日志

### v1.1.0 (2026-03-09)
- **重大变更**：认证方式从 Basic Auth 切换到 Bearer Token（个人访问令牌）
- 配置字段：`password` → `personalAccessToken`
- 移除 base64 编码依赖，简化认证流程
- 更新所有示例和文档

### v1.0.0 (2026-03-07)
- 初始发布
- 支持 JIRA 问题操作（搜索、创建、更新）
- Confluence 集成
- 通过 Claude Code 设置进行安全凭证管理
- 全面的错误处理
- JQL 查询支持

## 示例集

### 示例 1: 每日站会报告

```
"生成站会报告，显示：
- 我昨天完成的问题
- 我今天正在处理的问题
- 任何被阻塞的问题"
```

### 示例 2: Sprint 总结

```
"显示项目 OTA 的 sprint 统计：
- 总问题数
- 进行中的问题
- 已完成的问题
- 完成率"
```

### 示例 3: Bug 分类

```
"列出项目 ABC 中按优先级排序的所有开放缺陷"
```

### 示例 4: 创建发布检查清单

```
"在项目 OTA 中创建发布检查清单问题：
- 代码冻结
- QA 测试
- 文档更新
- 部署"
```

## 常见问题

**Q: 可以用于多个 JIRA 实例吗？**
A: 当前技能支持每个配置一个 JIRA 实例。要切换，编辑 `~/.claude/settings.json`。

**Q: 支持 JIRA Cloud 和 JIRA Server 吗？**
A: 是的，技能同时支持 JIRA Cloud 和 JIRA Server/Data Center。

**Q: 我的密码安全吗？**
A: 是的，凭证本地存储在 `~/.claude/settings.json` 中，除了你的 JIRA 实例外不会发送到任何地方。使用 `chmod 600` 保护文件。

**Q: 可以自动化 JIRA 工作流吗？**
A: 可以，配置完成后，可以创建使用 JiraClient 类自动化任何 JIRA 操作的脚本。

**Q: 需要什么权限？**
A: 至少需要 "Browse Projects" 权限。修改问题需要创建/编辑权限。

**Q: 可以查询自定义字段吗？**
A: 可以，自定义字段通过 REST API 访问。使用 `/rest/api/2/field` 查找自定义字段 ID。

## 快速入门检查清单

- [ ] 复制技能到 `~/.claude/skills/jira-integration/`
- [ ] 创建 `~/.claude/settings.json` 并配置凭证
- [ ] 设置文件权限：`chmod 600 ~/.claude/settings.json`
- [ ] 使用简单查询测试："显示开放问题"
- [ ] 查看 SKILL.md 获取详细模式
- [ ] 尝试创建和更新问题

---

**准备好将 JIRA 与 Claude Code 集成了吗？** 按照上述安装步骤，几分钟内即可开始查询 JIRA 实例！
