#!/bin/bash

# Query User Feedback Script
# Usage: ./query.sh <accountId> [options]

# Default values
ACCOUNT_ID=""
PAGE_NO=1
PAGE_SIZE=15
DATE_START="2024-02-28T16:00:00.000Z"
DATE_END=$(date -u -v+1d +"%Y-%m-%dT%H:%M:%S.000Z" 2>/dev/null || date -u -d "+1 day" +"%Y-%m-%dT%H:%M:%S.000Z" 2>/dev/null)
# App defaults: pkgName + type must be passed together to get correct results.
# Omitting both returns only the secondary app data.
TYPE=0
PKG_NAME="com.your-company.app-name"

# API endpoint
API_URL="https://YOUR_FEEDBACK_API_ENDPOINT/opinion/list-by-accountId"

# Parse arguments
if [ $# -eq 0 ]; then
    echo "Error: accountId is required"
    echo "Usage: $0 <accountId> [--page-no N] [--page-size N] [--date-start DATE] [--date-end DATE] [--type N] [--pkg-name NAME]"
    exit 1
fi

ACCOUNT_ID=$1

# Catch --help before treating first arg as accountId
if [ "$ACCOUNT_ID" = "--help" ] || [ "$ACCOUNT_ID" = "-h" ]; then
    echo "Usage: $0 <accountId> [--page-no N] [--page-size N] [--date-start DATE] [--date-end DATE] [--type N] [--pkg-name NAME]"
    echo ""
    echo "Options:"
    echo "  --page-no N         Page number (default: 1)"
    echo "  --page-size N       Results per page (default: 15)"
    echo "  --date-start DATE   Start date in UTC ISO8601 (default: 2024-02-28T16:00:00.000Z)"
    echo "  --date-end DATE     End date in UTC ISO8601 (default: tomorrow)"
    echo "  --type N            Feedback type; only 0 is valid (default: 0)"
    echo "  --pkg-name NAME     App package name (default: com.your-company.app-name)"
    echo ""
    echo "Note: type=-1 returns 0 results. Always use default type=0."
    exit 0
fi

shift

# Parse optional arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --page-no)
            PAGE_NO=$2
            shift 2
            ;;
        --page-size)
            PAGE_SIZE=$2
            shift 2
            ;;
        --date-start)
            DATE_START=$2
            shift 2
            ;;
        --date-end)
            DATE_END=$2
            shift 2
            ;;
        --type)
            TYPE=$2
            shift 2
            ;;
        --pkg-name)
            PKG_NAME=$2
            shift 2
            ;;
        *)
            echo "Unknown option: $1"
            exit 1
            ;;
    esac
done

# Validate DATE_END was set
if [ -z "$DATE_END" ]; then
    echo "Error: failed to compute DATE_END, please pass --date-end explicitly"
    exit 1
fi

# Create temp file for JSON response; cleaned up on exit
TEMP_FILE=$(mktemp)
trap 'rm -f "$TEMP_FILE"' EXIT

echo "Querying feedback for accountId: $ACCOUNT_ID..."
echo "Date range: $DATE_START to $DATE_END"
echo "Package: $PKG_NAME | Type: $TYPE | Page: $PAGE_NO (size: $PAGE_SIZE)"
echo ""

# Build JSON body via jq.
# API quirk: pkgName and type must be passed together; pkgName alone returns 0 results.
JQ_FILTER='{accountId:$accountId,pageNo:$pageNo,pageSize:$pageSize,dateStart:$dateStart,dateEnd:$dateEnd,types:[],labelIds:[]}|if $type!="" then .+{type:($type|tonumber)} else . end|if $pkgName!="" then .+{pkgName:$pkgName} else . end'
REQUEST_BODY=$(jq -n \
    --arg accountId "$ACCOUNT_ID" \
    --argjson pageNo "$PAGE_NO" \
    --argjson pageSize "$PAGE_SIZE" \
    --arg dateStart "$DATE_START" \
    --arg dateEnd "$DATE_END" \
    --arg type "$TYPE" \
    --arg pkgName "$PKG_NAME" \
    "$JQ_FILTER")

if [ $? -ne 0 ]; then
    echo "Error: failed to build request body (is jq installed?)"
    exit 1
fi

# Execute curl
HTTP_CODE=$(curl -X POST "$API_URL" \
    -H "Content-Type: application/json" \
    -d "$REQUEST_BODY" \
    -w "%{http_code}" \
    -s -o "$TEMP_FILE" \
    --connect-timeout 5 \
    --max-time 30)

CURL_EXIT=$?
if [ $CURL_EXIT -ne 0 ]; then
    echo "Error: curl failed (exit $CURL_EXIT) — check network/VPN"
    rm -f "$TEMP_FILE"
    exit 1
fi

if [ "$HTTP_CODE" != "200" ]; then
    echo "Error: API returned HTTP $HTTP_CODE"
    cat "$TEMP_FILE"
    rm -f "$TEMP_FILE"
    exit 1
fi

# Check if jq is available for formatting
if ! command -v jq &> /dev/null; then
    echo "Warning: jq not found, showing raw JSON"
    cat "$TEMP_FILE"
    rm -f "$TEMP_FILE"
    exit 0
fi

# Validate API-level success
SUCCESS=$(jq -r '.success' "$TEMP_FILE")
if [ "$SUCCESS" != "true" ]; then
    echo "Error: API returned success=false"
    jq '.' "$TEMP_FILE"
    rm -f "$TEMP_FILE"
    exit 1
fi

# Extract summary info
TOTAL_COUNT=$(jq -r '.data.totalCount' "$TEMP_FILE")
PAGE_COUNT=$(jq -r '.data.pageCount' "$TEMP_FILE")
CURRENT_PAGE=$(jq -r '.data.pageNo' "$TEMP_FILE")
NICKNAME=$(jq -r '.data.results[0].nickname // "N/A"' "$TEMP_FILE")
MOBILE=$(jq -r '.data.results[0].mobile // "N/A"' "$TEMP_FILE")

# Print compact header
echo "Account: $NICKNAME ($MOBILE) | Total: $TOTAL_COUNT"
echo ""

RESULT_COUNT=$(jq '.data.results | length' "$TEMP_FILE")
if [ "$RESULT_COUNT" -eq 0 ]; then
    echo "No feedback found."
    rm -f "$TEMP_FILE"
    exit 0
fi

# Print table
printf "%-8s | %-16s | %-7s | %-11s | %-4s | %-8s | %s\n" "ID" "Create Time" "Version" "System" "Type" "fileKey?" "Content"
echo "---------|------------------|---------|-------------|------|----------|------------------------------------"

jq -r '.data.results[] |
    [
        (.id | tostring),
        .createTime,
        (.version // "N/A"),
        (.system // "N/A"),
        (if .type == 0 then "0" elif .type == 6 then "6" else (.type | tostring) end),
        (if .fileKey != null and .fileKey != "" then "YES" else "no" end),
        (.content // "" | gsub("\n"; " ") | .[0:60])
    ] | @tsv' "$TEMP_FILE" | \
while IFS=$'\t' read -r id createTime version system type hasKey content; do
    printf "%-8s | %-16s | %-7s | %-11s | %-4s | %-8s | %s\n" "$id" "$createTime" "$version" "$system" "$type" "$hasKey" "$content"
done

# Print fileKeys found in feedback results
echo ""
echo "fileKeys:"
jq -r '.data.results[] | select(.fileKey != null and .fileKey != "") | "\(.id)\t\(.fileKey)"' "$TEMP_FILE" | \
while IFS=$'\t' read -r id fk; do
    echo "  [$id] $fk"
done

# Save raw JSON for deeper inspection if needed
SAVE_FILE=$(mktemp /tmp/lisa-feedback-XXXXXX.json)
cp "$TEMP_FILE" "$SAVE_FILE"
echo ""
echo "raw: $SAVE_FILE"
