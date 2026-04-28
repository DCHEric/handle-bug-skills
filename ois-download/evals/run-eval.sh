#!/bin/bash
SKILL_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PASS=0; FAIL=0

check() {
    local id=$1; local result=$2
    if [ "$result" = "PASS" ]; then
        PASS=$((PASS+1)); printf "  ✓  %-45s PASS\n" "$id"
    else
        FAIL=$((FAIL+1)); printf "  ✗  %-45s %s\n" "$id" "$result"
    fi
}

# 1. description covers key triggers
DESC=$(grep "^description:" "$SKILL_DIR/SKILL.md" | head -1)
echo "$DESC" | grep -qiE "fileKey|download|OIS|STS|BOS" \
    && check "description_covers_triggers" "PASS" \
    || check "description_covers_triggers" "FAIL: missing key trigger words"

# 2. --help on get-ois-auth.sh doesn't call API
OUT=$(bash "$SKILL_DIR/scripts/get-ois-auth.sh" --help 2>&1)
echo "$OUT" | grep -qi "Usage\|fileKey\|Required" \
    && check "ois_auth_help_flag" "PASS" \
    || check "ois_auth_help_flag" "FAIL: --help not handled"
echo "$OUT" | grep -qiE "MCP session initialized|\"accessKeySecret\"" \
    && check "ois_auth_help_no_api_call" "FAIL: --help triggers real MCP call" \
    || check "ois_auth_help_no_api_call" "PASS"

# 3. missing fileKey error
OUT=$(bash "$SKILL_DIR/scripts/get-ois-auth.sh" 2>&1)
echo "$OUT" | grep -qi "Usage\|fileKey\|required" \
    && check "ois_auth_missing_arg" "PASS" \
    || check "ois_auth_missing_arg" "FAIL: no usage on missing fileKey"

# 4. generate_url.py decodes bytes
grep -q "decode\|isinstance.*bytes" "$SKILL_DIR/scripts/generate_url.py" \
    && check "generate_url_bytes_decoded" "PASS" \
    || check "generate_url_bytes_decoded" "FAIL: bytes not decoded in generate_url.py"

# 5. SKILL.md workflow doesn't mention manual b'...' stripping anymore
grep -q "b'" "$SKILL_DIR/SKILL.md" \
    && check "skill_no_manual_bytes_strip" "FAIL: SKILL.md still documents manual b' stripping" \
    || check "skill_no_manual_bytes_strip" "PASS"

# 6. check_dependencies.sh exists
[ -f "$SKILL_DIR/scripts/check_dependencies.sh" ] \
    && check "check_deps_script_exists" "PASS" \
    || check "check_deps_script_exists" "FAIL: check_dependencies.sh missing"

# 7. workflow documents all 4 steps
grep -qE "Step [0-9]" "$SKILL_DIR/SKILL.md" \
    && check "workflow_steps_documented" "PASS" \
    || check "workflow_steps_documented" "FAIL: no step-by-step workflow in SKILL.md"

echo ""
echo "Result: $PASS PASS / $FAIL FAIL"
[ $FAIL -eq 0 ] && exit 0 || exit 1
