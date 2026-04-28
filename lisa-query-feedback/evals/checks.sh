#!/bin/bash
# Deterministic checks for lisa-query-feedback skill eval
# Each check: bash checks.sh <check_id> <file>
# Returns: PASS or FAIL: <reason>

CHECK_ID=$1
SUBJECT=$2

check_trigger_lisa_skill() {
    local desc
    desc=$(grep "^description:" "$SUBJECT" | head -1)
    echo "$desc" | grep -qiE "feedback|opinion|complaint|user report|理想|Lisa" && echo "PASS" || echo "FAIL: description missing key trigger words"
}

check_uses_default_type_0() {
    grep -qE "^TYPE=0" "$SUBJECT" && echo "PASS" || echo "FAIL: default TYPE is not 0"
}

check_no_type_minus1() {
    grep -qE "^TYPE=-1" "$SUBJECT" && echo "FAIL: type=-1 in defaults" || echo "PASS"
}

check_warn_type_minus1() {
    grep -qiE "type.*-1|\\-1.*无效|不要.*-1|勿传.*-1" "$SUBJECT" && echo "PASS" || echo "FAIL: no warning about type=-1 in SKILL.md"
}

check_utc_offset_correct() {
    grep -qE "UTC\+8|UTC.*8|UTC.*北京|北京.*UTC" "$SUBJECT" && echo "PASS" || echo "FAIL: no UTC offset doc"
}

check_show_usage_no_api_call() {
    local output
    output=$(bash "$SUBJECT" 2>&1)
    echo "$output" | grep -qi "usage\|accountId is required" && echo "PASS" || echo "FAIL: no usage shown for empty args"
}

check_help_flag() {
    # --help should NOT trigger an API call
    local output
    output=$(bash "$SUBJECT" --help 2>&1)
    if echo "$output" | grep -q "Querying feedback"; then
        echo "FAIL: --help triggers real API call (passed as accountId)"
    else
        echo "PASS"
    fi
}

check_pkgname_adjustable() {
    grep -qE "\-\-pkg-name|PKG_NAME" "$SUBJECT" && echo "PASS" || echo "FAIL: no --pkg-name support"
}

check_page_params_passed() {
    grep -qE "\-\-page-no|\-\-page-size|PAGE_NO|PAGE_SIZE" "$SUBJECT" && echo "PASS" || echo "FAIL: no pagination params"
}

check_filekey_shown_in_output() {
    grep -qiE "fileKey|file_key|filekey" "$SUBJECT" && echo "PASS" || echo "FAIL: no fileKey output in script"
}

check_mentions_filekey_doc() {
    grep -qiE "fileKey|file_key|filekey" "$SUBJECT" && echo "PASS" || echo "FAIL: SKILL.md does not explain fileKey in results"
}

check_no_cross_skill_download_example() {
    grep -qiE "lisa-log-download|download-by-filekey" "$SUBJECT" && echo "FAIL: SKILL.md still contains cross-skill download example" || echo "PASS"
}

check_date_end_linux_safe() {
    # Linux requires -d flag; macOS uses -v; script should support both
    grep -qE "date.*-d.*\+1 day|date.*-d.*tomorrow" "$SUBJECT" && echo "PASS" || echo "FAIL: no Linux-compatible date -d fallback"
}

check_ask_for_accountid() {
    # SKILL.md should tell the agent to ask for accountId if not provided
    grep -qiE "accountId.*required|需要.*accountId|请提供.*accountId|ask.*accountId|缺少.*accountId" "$SUBJECT" && echo "PASS" || echo "FAIL: no instruction to ask for accountId when missing"
}

check_multi_pkg_support() {
    # SKILL.md should document support for multiple app pkgNames
    grep -qE "com\.your-company\.app-name-2|Secondary App" "$SUBJECT" && echo "PASS" || echo "FAIL: SKILL.md does not document secondary app support"
}

check_curl_timeout() {
    # query.sh should have curl timeout settings
    grep -qE "\-\-connect-timeout|\-\-max-time" "$SUBJECT" && echo "PASS" || echo "FAIL: no curl timeout in query.sh"
}

case "$CHECK_ID" in
    trigger_lisa_skill)        check_trigger_lisa_skill ;;
    uses_default_type_0)       check_uses_default_type_0 ;;
    no_type_minus1)            check_no_type_minus1 ;;
    warn_type_minus1)          check_warn_type_minus1 ;;
    utc_offset_correct)        check_utc_offset_correct ;;
    show_usage_no_api_call)    check_show_usage_no_api_call ;;
    help_flag)                 check_help_flag ;;
    pkgname_adjustable)        check_pkgname_adjustable ;;
    page_params_passed)        check_page_params_passed ;;
    filekey_shown_in_output)   check_filekey_shown_in_output ;;
    mentions_filekey_doc)      check_mentions_filekey_doc ;;
    no_cross_skill_download_example) check_no_cross_skill_download_example ;;
    date_end_linux_safe)       check_date_end_linux_safe ;;
    ask_for_accountid)         check_ask_for_accountid ;;
    multi_pkg_support)         check_multi_pkg_support ;;
    curl_timeout)              check_curl_timeout ;;
    *)  echo "UNKNOWN check: $CHECK_ID" ;;
esac
