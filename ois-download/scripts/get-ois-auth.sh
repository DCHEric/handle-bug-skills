#!/bin/bash
# Get OIS STS credentials via SIADA MCP (tool: getOisAuth, ID: YOUR_OIS_TOOL_ID)
#
# Usage: ./get-ois-auth.sh <fileKey> [appId] [identify] [durationSeconds] [authType]
#
# Output: JSON with accessKeyId, accessKeySecret, securityToken, bucketName, endpoint
# Returns: exit 0 on success, exit 1 on failure

FILE_KEY="${1:-}"

# Handle --help before treating first arg as fileKey
if [ "$FILE_KEY" = "--help" ] || [ "$FILE_KEY" = "-h" ]; then
    echo "Usage: $0 <fileKey> [appId] [identify] [durationSeconds] [authType]" >&2
    echo "" >&2
    echo "Arguments:" >&2
    echo "  fileKey          Required. Log file path from SIADA query or feedback record." >&2
    echo "  appId            Optional. Default: YOUR_APP_ID" >&2
    echo "  identify         Optional. Default: remote-control" >&2
    echo "  durationSeconds  Optional. STS token TTL in seconds. Default: 3600" >&2
    echo "  authType         Optional. Default: 1" >&2
    echo "" >&2
    echo "Output: JSON with STS credentials (accessKeyId, accessKeySecret, securityToken, ...)" >&2
    exit 0
fi

APP_ID="${2:-YOUR_APP_ID}"
IDENTIFY="${3:-YOUR_IDENTIFY}"
DURATION_SECONDS="${4:-3600}"
AUTH_TYPE="${5:-1}"

SIADA_URL="https://YOUR_SIADA_MCP_ENDPOINT/mcp"
SIADA_KEY_FILE="$HOME/.siada/api_key"
OIS_TOOL_ID="YOUR_OIS_TOOL_ID"

if [ -z "$FILE_KEY" ]; then
    echo "Usage: $0 <fileKey> [appId] [identify] [durationSeconds] [authType]" >&2
    echo "" >&2
    echo "Example:" >&2
    echo "  $0 'com.your-company.datacenter/ios/2026_03_27/xxx.zip.z'" >&2
    exit 1
fi

# Load API key from file
if [ ! -f "$SIADA_KEY_FILE" ]; then
    echo "Error: SIADA MCP API key not found" >&2
    echo "Configure: mkdir -p \"\$HOME/.siada\" && echo \"sk_your_key\" > \"$SIADA_KEY_FILE\" && chmod 600 \"$SIADA_KEY_FILE\"" >&2
    exit 1
fi
SIADA_API_KEY=$(tr -d '[:space:]' < "$SIADA_KEY_FILE")
if [ -z "$SIADA_API_KEY" ]; then
    echo "Error: API key file is empty: $SIADA_KEY_FILE" >&2
    exit 1
fi

for cmd in curl jq; do
    if ! command -v "$cmd" &>/dev/null; then
        echo "Error: '$cmd' is required but not installed" >&2
        exit 1
    fi
done

# Step 1: Initialize SIADA MCP session
INIT_RESP=$(curl -s -X POST "$SIADA_URL" \
    -H "Authorization: Bearer $SIADA_API_KEY" \
    -H "Content-Type: application/json" \
    -H "Accept: application/json, text/event-stream" \
    -d '{
        "jsonrpc": "2.0",
        "id": 1,
        "method": "initialize",
        "params": {
            "protocolVersion": "2024-11-05",
            "capabilities": {"tools": {}},
            "clientInfo": {"name": "openclaw", "version": "1.0.0"}
        }
    }')

if ! echo "$INIT_RESP" | jq -e '.result.serverInfo' &>/dev/null; then
    echo "Error: SIADA MCP initialization failed" >&2
    echo "$INIT_RESP" >&2
    exit 1
fi

# Step 2: Call getOisAuth tool
CALL_BODY=$(jq -n \
    --arg toolId "$OIS_TOOL_ID" \
    --arg appId "$APP_ID" \
    --arg fileKey "$FILE_KEY" \
    --arg identify "$IDENTIFY" \
    --argjson durationSeconds "$DURATION_SECONDS" \
    --argjson authType "$AUTH_TYPE" \
    '{
        jsonrpc: "2.0",
        id: 2,
        method: "tools/call",
        params: {
            name: $toolId,
            arguments: {
                appId: $appId,
                fileKey: $fileKey,
                identify: $identify,
                durationSeconds: $durationSeconds,
                authType: $authType
            }
        }
    }')

OIS_RESP=$(curl -s -X POST "$SIADA_URL" \
    -H "Authorization: Bearer $SIADA_API_KEY" \
    -H "Content-Type: application/json" \
    -H "Accept: application/json, text/event-stream" \
    -d "$CALL_BODY")

# Step 3: Parse two-layer JSON response
BUSINESS_JSON=$(echo "$OIS_RESP" | jq -r '.result.content[0].text // empty')
if [ -z "$BUSINESS_JSON" ]; then
    echo "Error: Empty response from SIADA MCP" >&2
    echo "$OIS_RESP" | jq '.' >&2
    exit 1
fi

SUCCESS=$(echo "$BUSINESS_JSON" | jq -r '.success')
if [ "$SUCCESS" != "true" ]; then
    MSG=$(echo "$BUSINESS_JSON" | jq -r '.msg // "unknown error"')
    CODE=$(echo "$BUSINESS_JSON" | jq -r '.code // ""')
    echo "Error: getOisAuth failed (code=$CODE, msg=$MSG)" >&2
    exit 1
fi

# Step 4: Output STS credentials as JSON (stdout)
echo "$BUSINESS_JSON" | jq -c '.data | {
    accessKeyId,
    accessKeySecret,
    securityToken,
    bucketName,
    endpoint,
    fileKey,
    expiration,
    region,
    storageType
}'
