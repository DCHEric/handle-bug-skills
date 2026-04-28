#!/bin/bash
# Run all evals for lisa-query-feedback skill
# Usage: bash evals/run-eval.sh
# Returns exit code 0 if all pass, 1 if any fail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SKILL_DIR="$(dirname "$SCRIPT_DIR")"
CHECKS="$SCRIPT_DIR/checks.sh"

PASS=0; FAIL=0

run_check() {
    local id=$1 file=$2
    local result
    result=$(bash "$CHECKS" "$id" "$file" 2>&1)
    if [ "$result" = "PASS" ]; then
        PASS=$((PASS+1))
        printf "  ✓  %-35s PASS\n" "$id"
    else
        FAIL=$((FAIL+1))
        printf "  ✗  %-35s %s\n" "$id" "$result"
    fi
}

echo "=== lisa-query-feedback eval ==="
echo ""
echo "[SKILL.md]"
run_check "trigger_lisa_skill"   "$SKILL_DIR/SKILL.md"
run_check "warn_type_minus1"     "$SKILL_DIR/SKILL.md"
run_check "utc_offset_correct"   "$SKILL_DIR/SKILL.md"
run_check "mentions_filekey_doc" "$SKILL_DIR/SKILL.md"
run_check "no_cross_skill_download_example" "$SKILL_DIR/SKILL.md"
run_check "ask_for_accountid"    "$SKILL_DIR/SKILL.md"
run_check "multi_pkg_support"    "$SKILL_DIR/SKILL.md"

echo ""
echo "[scripts/query.sh]"
run_check "uses_default_type_0"      "$SKILL_DIR/scripts/query.sh"
run_check "no_type_minus1"           "$SKILL_DIR/scripts/query.sh"
run_check "pkgname_adjustable"       "$SKILL_DIR/scripts/query.sh"
run_check "page_params_passed"       "$SKILL_DIR/scripts/query.sh"
run_check "filekey_shown_in_output"  "$SKILL_DIR/scripts/query.sh"
run_check "date_end_linux_safe"      "$SKILL_DIR/scripts/query.sh"
run_check "curl_timeout"             "$SKILL_DIR/scripts/query.sh"

echo ""
echo "[Runtime behavior]"
run_check "show_usage_no_api_call"   "$SKILL_DIR/scripts/query.sh"
run_check "help_flag"                "$SKILL_DIR/scripts/query.sh"

echo ""
echo "Result: $PASS PASS / $FAIL FAIL"
[ $FAIL -eq 0 ] && exit 0 || exit 1
