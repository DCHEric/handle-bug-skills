---
name: ois-download
description: Get OIS STS credentials from SIADA MCP (tool YOUR_OIS_TOOL_ID / getOisAuth) and generate a Baidu BOS pre-signed download URL. Use when given a fileKey from SIADA MCP query results and need to download the actual log file. Also use when asked to download app log files without needing refresh tokens. Requires internal network or VPN. Depends on baidubce Python package.
---

# OIS Download

Generate a Baidu BOS pre-signed download URL from a `fileKey` using SIADA MCP OIS authorization.

## Scripts

- `scripts/get-ois-auth.sh <fileKey>` — Calls SIADA MCP `getOisAuth` tool → outputs STS credentials JSON
- `scripts/generate_url.py '<sts_info_json>'` — Takes STS JSON → outputs pre-signed URL string
- `scripts/check_dependencies.sh` — Installs `baidubce` + `bce-python-sdk` if missing

## Workflow

```bash
# Step 1: Install dependencies (first time only)
bash /workspace/skills/ois-download/scripts/check_dependencies.sh

# Step 2: Get STS credentials
STS=$(bash /workspace/skills/ois-download/scripts/get-ois-auth.sh "<fileKey>")

# Step 3: Generate presigned URL (outputs plain URL string)
URL=$(python3 /workspace/skills/ois-download/scripts/generate_url.py "$STS")

# Step 4: Download
curl -L -o output.zip "$URL"
```

For full end-to-end download (including extraction), use `lisa-log-download` skill's `download-by-ois.sh` instead.

## STS Info Format (output of get-ois-auth.sh)

```json
{
  "accessKeyId": "...",
  "accessKeySecret": "...",
  "securityToken": "...",
  "bucketName": "your-bucket-name",
  "endpoint": "https://bj.bcebos.com",
  "fileKey": "com.your-company.datacenter/ios/2026_03_27/xxx.zip.z",
  "expiration": "1774868183000"
}
```

## Notes

- `generate_url.py` outputs a plain URL string (bytes are decoded automatically).
- `get-ois-auth.sh` default params: `appId=YOUR_APP_ID`, `identify=YOUR_IDENTIFY`, `durationSeconds=3600`, `authType=1`.
- Requires internal network (SIADA MCP at `YOUR_SIADA_MCP_HOST` is internal only).
