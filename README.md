# handle-bug-skills

A set of 5 Claude Code Skills that wire together a complete bug analysis pipeline — from pulling a JIRA ticket or user feedback record, downloading and extracting logs, to generating a structured root-cause report and optionally posting it back as a JIRA comment.

> **Note**: These skills are shared as a **process reference**. All internal endpoints, credentials, identifiers, and repository paths have been replaced with `YOUR_*` placeholders. They are not ready to deploy as-is; you need to fill in the placeholders for your own infrastructure.

---

## How It Works

There are two bug sources, each with its own chain:

```
Chain A — Internal QA (JIRA)
  Developer provides JIRA key
    → jira-bug-analysis (orchestrator)
    → jira-integration  (fetch issue + download attachments)
    → analyze logs → generate report → post JIRA comment

Chain B — User-submitted feedback
  Developer provides user accountId
    → lisa-query-feedback  (find fileKey from feedback platform)
    → lisa-log-download    (query log records from MCP service)
    → ois-download         (get BOS STS credentials → presigned URL → download)
    → analyze logs → generate report
```

Architecture:

```
┌─────────────────────────────────────────────┐
│              jira-bug-analysis               │  Orchestration
└────────────────────┬────────────────────────┘
                     │
       ┌─────────────┴──────────────┐
       ▼                            ▼
┌──────────────────┐    ┌───────────────────────┐
│ jira-integration │    │   lisa-log-download   │  Data access
│  (JIRA REST API) │    │   (SIADA MCP query)   │
└──────────────────┘    └───────────┬───────────┘
                                    │
                         ┌──────────▼──────────┐
                         │     ois-download     │  Foundation
                         │  (BOS STS auth)      │
                         └─────────────────────┘

User feedback chain:
┌──────────────────────┐
│  lisa-query-feedback │ → fileKey → lisa-log-download → ois-download
│  (feedback platform) │
└──────────────────────┘
```

---

## Skills Overview

### `jira-bug-analysis` — Pipeline Orchestrator

The single entry point for analyzing a JIRA bug. Give it a JIRA key and it handles everything: fetching the issue, downloading attachments (logs, screenshots, videos), identifying attachment types, determining the bug time window, running time-anchored root cause analysis, and generating a structured report.

**Key design decisions:**
- Report is presented to the developer for review before being posted to JIRA — no automatic publishing.
- Time references are prioritized: screenshot/video system time > `occurrenceTime` field > log timestamps.
- Bug time window defaults to `[reference_time − 10 min, reference_time + 5 min]`.

**Depends on:** `jira-integration`, optionally `video-frames`

---

### `jira-integration` — JIRA REST API Foundation

Provides shared JIRA credentials and a reusable `JiraClient` Python class. All other skills that need JIRA access import this rather than managing auth themselves.

Credentials live in `~/.claude/settings.json`:

```json
{
  "plugins": {
    "jira-integration": {
      "baseUrl": "https://jira.your-company.com",
      "username": "your-username",
      "personalAccessToken": "your-pat"
    }
  }
}
```

Uses Bearer Token (PAT) authentication. Basic Auth is intentionally not supported.

**Note on status transitions:** JIRA does not accept target state names directly — you must first call `get_transitions()` to retrieve valid transition IDs, then call `transition_issue()`. The skill enforces this two-step pattern.

---

### `lisa-query-feedback` — Find Log fileKey from User Feedback

Given a user `accountId`, queries the internal feedback platform and returns all feedback records for that user. Each record includes a `fileKey` pointing to the log file on object storage.

```bash
scripts/query.sh <accountId> [--page-no N] [--page-size N] \
  [--date-start ISO8601] [--date-end ISO8601] [--pkg-name NAME]
```

Output includes a summary table (time, app version, OS, content preview, whether a log is attached) and a deduplicated list of `fileKey` values ready to pass to `lisa-log-download`.

**Timezone note:** `--date-start`/`--date-end` are UTC. User-facing timestamps in results are displayed in local time. When querying by date, widen the range by ±1 day to avoid off-by-one errors from timezone conversion.

---

### `lisa-log-download` — Query + Download + Extract Log Files

Two modes:

| Mode | When to use | Script |
|------|-------------|--------|
| **Known fileKey** | You have the fileKey from a feedback query | `scripts/download-by-ois.sh <fileKey>` |
| **Unknown fileKey** | You only have an accountId or need to browse | `scripts/query-logs.sh --page_no N --page_size N` |

After download, `.zip.z` files are extracted automatically. Despite the `.z` extension, these are standard ZIP archives — the script detects by magic bytes.

**Device log timestamp note:** Device firmware logs use milliseconds-since-boot rather than wall time. UTC anchor lines (`[UA]`) appear periodically in the log and allow conversion:

```
absolute_time = anchor_utc + (line_ms − anchor_ms) / 1000
```

Requires `ois-download` skill and a configured SIADA API key at `~/.siada/api_key`.

---

### `ois-download` — Object Storage Download via STS Credentials

The lowest layer: given a `fileKey`, obtains temporary STS credentials (Access Key + Secret Key + Security Token, valid for 3600 s) from the internal MCP service, then uses the Baidu Cloud SDK to generate a pre-signed download URL.

```bash
# Step 1: install deps (first time only)
bash scripts/check_dependencies.sh

# Step 2: get STS credentials
STS=$(bash scripts/get-ois-auth.sh "<fileKey>")

# Step 3: generate pre-signed URL
URL=$(python3 scripts/generate_url.py "$STS")

# Step 4: download
curl -L -o output.zip "$URL"
```

No long-lived credentials are stored. Every download gets a fresh STS token that expires after one hour.

**Why the MCP initialize step matters:** The internal MCP service requires an `initialize` handshake before any `tools/call` request — both go to the same endpoint. Skipping it results in a 4xx error.

**baidubce bytes gotcha:** `generate_pre_signed_url()` returns `bytes`, not `str`. The script explicitly decodes it to avoid a `b'https://...'` prefix in the output.

---

## Installation

1. Copy the skills you want to use into your Claude Code skills directory:

   ```bash
   cp -r jira-bug-analysis   ~/.claude/skills/
   cp -r jira-integration    ~/.claude/skills/
   cp -r lisa-query-feedback ~/.claude/skills/
   cp -r lisa-log-download   ~/.claude/skills/
   cp -r ois-download        ~/.claude/skills/
   ```

2. Configure JIRA credentials in `~/.claude/settings.json` (see `jira-integration/settings.json.template`).

3. Configure your SIADA MCP API key:

   ```bash
   mkdir -p ~/.siada
   echo "sk_your_key_here" > ~/.siada/api_key
   chmod 600 ~/.siada/api_key
   ```

4. Fill in the `YOUR_*` placeholders in each `SKILL.md` and script with your actual values:

   | Placeholder | What to replace with |
   |-------------|----------------------|
   | `YOUR_SIADA_MCP_ENDPOINT` | Internal MCP service hostname |
   | `YOUR_OIS_TOOL_ID` | MCP tool ID for `getOisAuth` |
   | `YOUR_LOG_QUERY_TOOL_ID` | MCP tool ID for log file query |
   | `YOUR_ENTITY_CODE` | Entity/app code used to filter log records |
   | `YOUR_APP_ID` | App ID passed to `getOisAuth` |
   | `YOUR_IDENTIFY` | Identity string passed to `getOisAuth` |
   | `YOUR_FEEDBACK_API_ENDPOINT` | Internal feedback platform API host |
   | `com.your-company.app-name` | Primary app package name |
   | `YOUR_APIKEY_MANAGEMENT_PORTAL` | Internal API key management portal URL |
   | `~/your-repos/...` | Local paths to your source code repositories |

5. Install the Python dependency for `ois-download`:

   ```bash
   pip3 install baidubce
   ```

---

## Usage

### Analyze a JIRA bug (Chain A)

```
Analyze PRJ-1234
```

`jira-bug-analysis` fetches the issue, downloads attachments, identifies log types, determines the bug time window, runs root cause analysis, and presents a structured report. After you confirm, it can post the report as a JIRA comment.

### Analyze user-submitted feedback (Chain B)

```
Query feedback for user 1234567890123456789
```

`lisa-query-feedback` fetches all feedback records and lists their `fileKey` values.

```
Download and analyze the log for fileKey com.your-company.datacenter/ios/2026_03_27/xxx.zip.z
```

`lisa-log-download` downloads and extracts the file via `ois-download`, then the Agent analyzes it.

---

## Root Cause Analysis Method

The core technique is **time-anchored RCA**:

1. Establish a bug time window from the most reliable timestamp source.
2. List all anomalous events within the window.
3. For each candidate root cause, check whether it was active during the window.
4. Eliminate candidates that don't overlap temporally, regardless of how suspicious they look.

Decision table:

| Anomaly | Last seen | Active in window | Explains symptom | Verdict |
|---------|-----------|-----------------|------------------|---------|
| BT disconnect | 14:23:17 | ✅ | ✅ | Candidate |
| Memory warning | 14:10:05 | ❌ | ✅ | Eliminated (time mismatch) |
| RTC timeout | 14:24:01 | ✅ | ❌ | Eliminated (symptom mismatch) |

This typically narrows the candidate set from dozens of anomalies down to 2–3 before deeper source code verification.

---

## Report Quality Checklist

Before posting a report to JIRA:

- [ ] Time window established and documented
- [ ] Every candidate root cause backed by raw log evidence
- [ ] P0/P1 conclusions verified against source code (file path + line)
- [ ] Time-mismatched anomalies explicitly eliminated
- [ ] Any log gaps declared (never assume coverage you don't have)

---

## File Structure

```
handle-bug-skills/
├── jira-bug-analysis/
│   └── SKILL.md                  # Orchestration logic, report template, publish rules
├── jira-integration/
│   ├── SKILL.md                  # JiraClient implementation, auth pattern
│   ├── README.md                 # Setup guide
│   ├── QUICKSTART.md
│   ├── example-usage.py
│   └── settings.json.template
├── lisa-query-feedback/
│   ├── SKILL.md                  # Feedback platform query logic
│   ├── scripts/query.sh          # CLI wrapper for feedback API
│   └── evals/                    # Evaluation test cases and checks
├── lisa-log-download/
│   ├── SKILL.md                  # Log query + download + extract logic
│   ├── scripts/
│   │   ├── download-by-ois.sh    # End-to-end download by fileKey
│   │   ├── query-logs.sh         # Query log records via MCP (bash)
│   │   └── mcp-client.js         # Query log records via MCP (Node.js)
│   └── evals/
└── ois-download/
    ├── SKILL.md                  # BOS STS auth + presigned URL generation
    ├── scripts/
    │   ├── get-ois-auth.sh       # Get STS credentials via MCP
    │   ├── generate_url.py       # Generate presigned URL from STS JSON
    │   └── check_dependencies.sh # Install baidubce if missing
    └── evals/
```

---

## Prerequisites

| Requirement | Used by |
|-------------|---------|
| Claude Code CLI | All skills |
| `curl`, `jq` | All scripts |
| Python 3 + `baidubce` | `ois-download` |
| Node.js ≥ 14 | `lisa-log-download` (mcp-client.js, optional) |
| Internal network / VPN | `lisa-*`, `ois-download` |
| JIRA Personal Access Token | `jira-integration`, `jira-bug-analysis` |
| SIADA MCP API key | `lisa-log-download`, `ois-download` |

---

## Related

Blog post (Chinese): [用 Skills 打通 Bug 分析流水线：5 个 Skill 的设计与串联](https://dcheric.github.io/2026/04/28/claude-code-skills-bug-analysis-workflow/)
