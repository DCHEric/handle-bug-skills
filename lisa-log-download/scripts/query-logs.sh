#!/bin/bash

# Query Lisa log files via SIADA MCP service
# Usage: ./query-logs.sh --page_no <n> --page_size <n> [--tool_id <id>]
# Requires: curl, jq, internal network or VPN

API_URL="https://YOUR_SIADA_MCP_ENDPOINT/mcp"
SIADA_KEY_FILE_NEW="$HOME/.siada/api_key"
SIADA_KEY_FILE_LEGACY="$HOME/.crs/api_key"

TOOL_ID="YOUR_LOG_QUERY_TOOL_ID"
ENTITY_CODE="YOUR_ENTITY_CODE"

PAGE_NO=""
PAGE_SIZE=""

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --page_no)   PAGE_NO=$2;   shift 2 ;;
        --page_size) PAGE_SIZE=$2; shift 2 ;;
        --tool_id)   TOOL_ID=$2;   shift 2 ;;
        --help|-h)
            echo "Usage: $0 --page_no <n> --page_size <n> [--tool_id <id>]"
            echo ""
            echo "Options:"
            echo "  --page_no N      Page number (starts at 1)"
            echo "  --page_size N    Records per page"
            echo "  --tool_id ID     MCP tool ID (default: $TOOL_ID)"            exit 0 ;;
        *) echo "Unknown option: $1"; exit 1 ;;
    esac
done

# Validate required params
if [ -z "$PAGE_NO" ] || [ -z "$PAGE_SIZE" ]; then
    echo "Error: --page_no and --page_size are required"
    echo "Usage: $0 --page_no <n> --page_size <n>"
    exit 1
fi

# Read API key from config file.
# Standard path: ~/.siada/api_key
# Legacy fallback: ~/.crs/api_key
if [ -f "$SIADA_KEY_FILE_NEW" ]; then
    API_KEY_FILE="$SIADA_KEY_FILE_NEW"
elif [ -f "$SIADA_KEY_FILE_LEGACY" ]; then
    API_KEY_FILE="$SIADA_KEY_FILE_LEGACY"
    echo "Warning: using legacy API key path $SIADA_KEY_FILE_LEGACY; migrate to $SIADA_KEY_FILE_NEW" >&2
else
    echo "Error: SIADA MCP API key not found"
    echo "Configure: mkdir -p \"$HOME/.siada\" && echo \"sk_your_key\" > \"$SIADA_KEY_FILE_NEW\" && chmod 600 \"$SIADA_KEY_FILE_NEW\""
    exit 1
fi

API_KEY=$(tr -d '[:space:]' < "$API_KEY_FILE")
if [ -z "$API_KEY" ]; then
    echo "Error: API key file is empty: $API_KEY_FILE"
    exit 1
fi

# Check dependencies
for cmd in curl jq; do
    if ! command -v $cmd &>/dev/null; then
        echo "Error: '$cmd' is required but not installed"
        exit 1
    fi
done

COMMON_HEADERS=(
    -H "Authorization: Bearer $API_KEY"
    -H "Content-Type: application/json"
    -H "Accept: application/json, text/event-stream"
    -H "Connection: keep-alive"
)

TEMP_FILE=$(mktemp)

# Step 1: Initialize MCP session
INIT_BODY=$(jq -n '{
    jsonrpc: "2.0",
    id: 1,
    method: "initialize",
    params: {
        protocolVersion: "2024-11-05",
        capabilities: {tools: {}},
        clientInfo: {name: "openclaw", version: "1.0.0"}
    }
}')

HTTP_CODE=$(curl -s -X POST "$API_URL" \
    "${COMMON_HEADERS[@]}" \
    -d "$INIT_BODY" \
    -w "%{http_code}" \
    -o "$TEMP_FILE")

if [ "$HTTP_CODE" != "200" ]; then
    echo "Error: MCP initialize failed (HTTP $HTTP_CODE)"
    if grep -qi "waf" "$TEMP_FILE" 2>/dev/null; then
        echo "WAF block detected — not on internal network, connect VPN first"
    else
        cat "$TEMP_FILE"
    fi
    rm -f "$TEMP_FILE"
    exit 1
fi

INIT_OK=$(jq -r '.result.serverInfo.name // empty' "$TEMP_FILE" 2>/dev/null)
if [ -z "$INIT_OK" ]; then
    echo "Error: unexpected initialize response"
    jq '.' "$TEMP_FILE"
    rm -f "$TEMP_FILE"
    exit 1
fi

echo "MCP session initialized (server: $(jq -r '.result.serverInfo.name' "$TEMP_FILE") v$(jq -r '.result.serverInfo.version' "$TEMP_FILE"))"

# Step 2: Call tool
CALL_BODY=$(jq -n \
    --arg toolId "$TOOL_ID" \
    --arg entityCode "$ENTITY_CODE" \
    --argjson pageNo "$PAGE_NO" \
    --argjson pageSize "$PAGE_SIZE" \
    '{
        jsonrpc: "2.0",
        id: 2,
        method: "tools/call",
        params: {
            name: $toolId,
            arguments: {
                entityCode: $entityCode,
                pageNo: $pageNo,
                pageSize: $pageSize
            }
        }
    }')

HTTP_CODE=$(curl -s -X POST "$API_URL" \
    "${COMMON_HEADERS[@]}" \
    -d "$CALL_BODY" \
    -w "%{http_code}" \
    -o "$TEMP_FILE")

if [ "$HTTP_CODE" != "200" ]; then
    echo "Error: tools/call failed (HTTP $HTTP_CODE)"
    cat "$TEMP_FILE"
    rm -f "$TEMP_FILE"
    exit 1
fi

# Parse two-layer JSON: MCP layer → business layer
IS_ERROR=$(jq -r '.result.isError // false' "$TEMP_FILE")
if [ "$IS_ERROR" = "true" ]; then
    echo "Error: MCP returned isError=true"
    jq '.' "$TEMP_FILE"
    rm -f "$TEMP_FILE"
    exit 1
fi

BUSINESS_JSON=$(jq -r '.result.content[0].text' "$TEMP_FILE")
if [ -z "$BUSINESS_JSON" ] || [ "$BUSINESS_JSON" = "null" ]; then
    echo "Error: empty business payload in MCP response"
    jq '.' "$TEMP_FILE"
    rm -f "$TEMP_FILE"
    exit 1
fi

SUCCESS=$(echo "$BUSINESS_JSON" | jq -r '.success')
if [ "$SUCCESS" != "true" ]; then
    CODE=$(echo "$BUSINESS_JSON" | jq -r '.code')
    MSG=$(echo "$BUSINESS_JSON" | jq -r '.msg // "unknown error"')
    echo "Error: API returned success=false (code=$CODE, msg=$MSG)"
    rm -f "$TEMP_FILE"
    exit 1
fi

# Extract stats
TOTAL=$(echo "$BUSINESS_JSON" | jq -r '.data.totalCount')
PAGE_COUNT=$(echo "$BUSINESS_JSON" | jq -r '.data.pageCount')
CURRENT=$(echo "$BUSINESS_JSON" | jq -r '.data.pageNo')
RESULT_COUNT=$(echo "$BUSINESS_JSON" | jq '.data.results | length')

echo ""
echo "============================================================"
echo " Query Results"
echo "============================================================"
echo " Total:        $TOTAL records | $PAGE_COUNT pages"
echo " Current page: $CURRENT / $PAGE_COUNT  ($RESULT_COUNT records)"
echo "============================================================"
echo ""

# Print each record
echo "$BUSINESS_JSON" | jq -r '
  .data.results | to_entries[] |
  .key as $i | .value |
  [
    ("[" + ($i + 1 | tostring) + "] " + (.questionDesc // "N/A")),
    "    Device:   " + (.deviceType // "N/A") + " / " + (.deviceId // "N/A"),
    "    Account:  " + (.accountId // "N/A"),
    ("    File:     " + ((.fileName // "N/A") | split("/") | last)),
    ("    fileKey:  " + (.fileKey // "N/A")),
    ("    Size:     " + (if .fileSize then ((.fileSize | tonumber / 1048576 * 100 | round / 100) | tostring) + " MB" else "N/A" end)),
    "    Version:  " + (.appVersion // "N/A"),
    ("    Reported: " + (if .reportTime then (.reportTime | tostring) else "N/A" end)),
    (if .vin then "    VIN:      " + .vin else empty end),
    ""
  ] | .[]'

# Pagination hint — use printf to safely cast to integer before comparison
CURRENT_INT=$(printf '%d' "$CURRENT" 2>/dev/null || echo 0)
PAGE_COUNT_INT=$(printf '%d' "$PAGE_COUNT" 2>/dev/null || echo 0)
if [ "$CURRENT_INT" -lt "$PAGE_COUNT_INT" ] && [ "$PAGE_COUNT_INT" -gt 0 ]; then
    NEXT_PAGE=$((CURRENT_INT + 1))
    echo "Next page: $0 --page_no $NEXT_PAGE --page_size $PAGE_SIZE"
    echo ""
fi

# Save raw JSON for inspection
RAW_FILE=$(mktemp /tmp/lisa-log-XXXXXX.json)
echo "$BUSINESS_JSON" > "$RAW_FILE"
echo "Raw JSON: $RAW_FILE"
echo "Inspect:  jq '.' $RAW_FILE"

rm -f "$TEMP_FILE"
