#!/bin/bash
# Eval harness for lisa-log-download skill
SKILL_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PASS=0; FAIL=0

check() {
    local id=$1; local result=$2
    if [ "$result" = "PASS" ]; then
        PASS=$((PASS+1)); printf "  ✓  %-40s PASS\n" "$id"
    else
        FAIL=$((FAIL+1)); printf "  ✗  %-40s %s\n" "$id" "$result"
    fi
}

# 1. description covers key trigger phrases
DESC=$(grep "^description:" "$SKILL_DIR/SKILL.md" | head -1)
echo "$DESC" | grep -qiE "download|query|log|fileKey|glasses" \
    && check "description_covers_triggers" "PASS" \
    || check "description_covers_triggers" "FAIL: missing trigger words"

# 2. OIS path documented as only download path
grep -qi "ois" "$SKILL_DIR/SKILL.md" \
    && check "ois_path_documented" "PASS" \
    || check "ois_path_documented" "FAIL: OIS path not documented"

# 3. fileKey shown in query output
grep -qiE "fileKey" "$SKILL_DIR/scripts/query-logs.sh" \
    && check "query_outputs_filekey" "PASS" \
    || check "query_outputs_filekey" "FAIL: fileKey not in query output"

# 4. --help on query-logs.sh works without API call
OUT=$(bash "$SKILL_DIR/scripts/query-logs.sh" --help 2>&1)
echo "$OUT" | grep -qi "usage\|page_no" \
    && check "query_help_flag" "PASS" \
    || check "query_help_flag" "FAIL: --help not recognized"
echo "$OUT" | grep -qiE "MCP session initialized|initialize|Error: MCP" \
    && check "query_help_no_api_call" "FAIL: --help triggers MCP call" \
    || check "query_help_no_api_call" "PASS"

# 5. missing args behavior
OUT=$(bash "$SKILL_DIR/scripts/query-logs.sh" 2>&1)
echo "$OUT" | grep -qi "required\|Usage" \
    && check "query_missing_args" "PASS" \
    || check "query_missing_args" "FAIL: no error on missing args"

# 6. download-by-ois.sh missing fileKey
OUT=$(bash "$SKILL_DIR/scripts/download-by-ois.sh" 2>&1)
echo "$OUT" | grep -qi "Usage\|fileKey" \
    && check "ois_missing_arg" "PASS" \
    || check "ois_missing_arg" "FAIL: no usage on missing fileKey"

# 7. Step comment numbering consecutive in download-by-ois.sh
STEPS=$(grep -oE "# Step [0-9]+" "$SKILL_DIR/scripts/download-by-ois.sh" | grep -oE "[0-9]+" | sort -n | tr '\n' ',')
[ "$STEPS" = "1,2,3,4," ] \
    && check "ois_step_numbering" "PASS" \
    || check "ois_step_numbering" "FAIL: step numbering broken ($STEPS)"

# 8. cleanup rule documented
grep -qi "7.*天\|mtime.*7\|7 day" "$SKILL_DIR/SKILL.md" \
    && check "cleanup_rule_documented" "PASS" \
    || check "cleanup_rule_documented" "FAIL: 7-day cleanup rule not documented"

# 9. Standard SIADA key path documented
grep -qi "\.siada/api_key" "$SKILL_DIR/SKILL.md" \
    && check "siada_key_path_documented" "PASS" \
    || check "siada_key_path_documented" "FAIL: ~/.siada/api_key not documented"

# 10. ApiKey apply URL documented
grep -qi "crs-wisdom-agent-front\.inner\.chj\.cloud/resource/apikeys" "$SKILL_DIR/SKILL.md" \
    && check "apikey_apply_url_documented" "PASS" \
    || check "apikey_apply_url_documented" "FAIL: ApiKey apply URL not documented"

# 11. Required API resources documented
grep -qi "手机日志下载" "$SKILL_DIR/SKILL.md" \
    && grep -qi "getOisAuth" "$SKILL_DIR/SKILL.md" \
    && grep -qi "queryFileRecordV2" "$SKILL_DIR/SKILL.md" \
    && check "apikey_resources_documented" "PASS" \
    || check "apikey_resources_documented" "FAIL: required API resources not fully documented"

# 12. No hardcoded API key remains in query scripts
grep -Eq "API_KEY=.*sk_|apiKey\s*=\s*['\"]sk_" "$SKILL_DIR/scripts/query-logs.sh" "$SKILL_DIR/scripts/mcp-client.js" \
    && check "no_hardcoded_api_key" "FAIL: hardcoded API key still exists in scripts" \
    || check "no_hardcoded_api_key" "PASS"

# 13. Legacy CRS download path removed from docs
grep -qi "download-by-filekey\|crs_tokens\.json\|refresh_token_crs" "$SKILL_DIR/SKILL.md" \
    && check "legacy_crs_download_removed" "FAIL: legacy CRS download path still referenced in SKILL.md" \
    || check "legacy_crs_download_removed" "PASS"

# 14. CRS download script deleted
[ ! -f "$SKILL_DIR/scripts/download-by-filekey.sh" ] \
    && check "crs_script_deleted" "PASS" \
    || check "crs_script_deleted" "FAIL: download-by-filekey.sh still exists"

# 15. OIS script no longer mentions old CRS flow
grep -qi "old CRS\|refresh_token flow" "$SKILL_DIR/scripts/download-by-ois.sh" \
    && check "ois_script_no_crs_wording" "FAIL: download-by-ois.sh still mentions old CRS flow" \
    || check "ois_script_no_crs_wording" "PASS"

echo ""
echo "Result: $PASS PASS / $FAIL FAIL"
[ $FAIL -eq 0 ] && exit 0 || exit 1
