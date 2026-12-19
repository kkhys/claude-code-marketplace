#!/usr/bin/env bash
set -euo pipefail

# Offline tests for post-pr-review.sh, using a gh stub on PATH.
#
# Pins what reaches GitHub: the review stays PENDING, every text is signed by
# the marker or by its badges and never by neither, and a review that breaks
# the format is refused whole, before the first request.

TEST_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly TEST_DIR
readonly SCRIPT="${TEST_DIR}/post-pr-review.sh"

pass_count=0
fail_count=0

WORK_DIR="$(mktemp -d)"
readonly WORK_DIR
trap 'rm -rf "${WORK_DIR}"' EXIT

# gh stub: the PR context, and a reviews endpoint that keeps the request body.
mkdir -p "${WORK_DIR}/bin"
cat > "${WORK_DIR}/bin/gh" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "repo view") printf 'o/r\n' ;;
  "pr view") printf '{"number":42,"url":"https://github.com/o/r/pull/42","headRefOid":"abc1234def"}\n' ;;
  "api repos/o/r/pulls/42/reviews")
    cat > "${GH_STUB_DIR:?}/request.json"
    printf '{"id":7}\n'
    ;;
  *) printf 'gh stub: unexpected call: %s\n' "$*" >&2; exit 64 ;;
esac
EOF
chmod +x "${WORK_DIR}/bin/gh"

readonly APPROVED='![Claude Code approved](https://img.shields.io/badge/Claude_Code-approved-2ea44f?style=flat-square)'
readonly NEEDS_FIX='![Claude Code needs fix](https://img.shields.io/badge/Claude_Code-needs_fix-d73a49?style=flat-square)'
readonly OPTIONAL='![Claude Code optional](https://img.shields.io/badge/Claude_Code-optional-6e7781?style=flat-square)'

check() {
  local label="$1" expected="$2" actual="$3"
  if [[ "${expected}" == "${actual}" ]]; then
    printf 'ok   %s\n' "${label}"
    pass_count=$((pass_count + 1))
  else
    printf 'FAIL %s\n       expected: %s\n       actual:   %s\n' \
      "${label}" "${expected}" "${actual}" >&2
    fail_count=$((fail_count + 1))
  fi
}

# Posts a payload; the request the stub received lands in request.json (absent
# when nothing was posted), stderr in err.txt, the exit code in code.
post() {
  local code=0
  rm -f "${WORK_DIR}/request.json"
  printf '%s' "$1" > "${WORK_DIR}/payload.json"
  PATH="${WORK_DIR}/bin:${PATH}" GH_STUB_DIR="${WORK_DIR}" \
    bash "${SCRIPT}" "${WORK_DIR}/payload.json" > "${WORK_DIR}/out.txt" 2> "${WORK_DIR}/err.txt" || code=$?
  printf '%s' "${code}" > "${WORK_DIR}/code"
}

request() {
  jq -c "$1" "${WORK_DIR}/request.json" 2> /dev/null || printf 'nothing posted'
}

payload() {
  local attribution="$1" body="$2"
  shift 2
  jq -n --arg attribution "${attribution}" --arg body "${body}" \
    '{body: $body, comments: [$ARGS.positional[] | {path: "src/a.ts", line: 3, body: .}]}
     + (if $attribution == "" then {} else {attribution: $attribution} end)' --args "$@"
}

post "$(payload '' '要約です。' '握りつぶしています。')"
check 'without a badge the marker signs the summary and every comment' \
  '["[from Claude Code] 要約です。","[from Claude Code] 握りつぶしています。"]' \
  "$(request '[.body, .comments[0].body]')"
check 'the review is created PENDING on the head commit' \
  '["abc1234def",false,"src/a.ts",3,"RIGHT"]' \
  "$(request '[.commit_id, has("event"), .comments[0].path, .comments[0].line, .comments[0].side]')"

post "$(payload badge "${APPROVED}
問題ありません。" "${OPTIONAL}
任意の提案です。")"
check 'with attribution badge the badges sign, and the blank line after them is added' \
  "$(jq -cn --arg a "${APPROVED}" --arg o "${OPTIONAL}" '[$a + "\n\n問題ありません。", $o + "\n\n任意の提案です。"]')" \
  "$(request '[.body, .comments[0].body]')"

post "$(payload badge "${APPROVED}

問題ありません。" '任意の提案です。')"
check 'one comment without a badge puts the marker back on every text' \
  '[true,true]' "$(request '[.body, .comments[0].body] | map(startswith("[from Claude Code] "))')"
check 'and the fallback is said on stderr' \
  '1' "$(grep -c 'the marker is used instead' "${WORK_DIR}/err.txt")"

post "$(payload '' "${APPROVED}

問題ありません。" "${OPTIONAL}

任意の提案です。")"
check 'badges without the attribution item keep the marker' \
  '[true,true]' "$(request '[.body, .comments[0].body] | map(startswith("[from Claude Code] "))')"

long='A が通話中に B が参加すると発言が出ません。原因は購読の条件です。条件を足してください。確認をお願いします。念のため書きます。もう 1 文あります。'
post "$(payload badge "${NEEDS_FIX}

発言が出るよう修正をお願いします。" "${NEEDS_FIX}

${long}")"
check 'a six-sentence comment fails the whole review and names the comment' \
  '1 1 nothing posted' \
  "$(cat "${WORK_DIR}/code") $(grep -c 'comments\[0\] (src/a.ts:3): 6 sentences' "${WORK_DIR}/err.txt") $(request '.')"

post "$(payload badge "${NEEDS_FIX}

発言が出るよう修正をお願いします。" "${NEEDS_FIX}

A が通話中に B が参加すると発言が出ません。原因は購読の条件です。

<details><summary>Repro</summary>

念のため書きます。もう 1 文あります。

</details>")"
check 'once the comment is cut and folded the review is posted' \
  '0 1' "$(cat "${WORK_DIR}/code") $(request '.comments | length')"

table="| # | ケース | 期待 | 実測 | 結果 |
|---|---|---|---|---|
$(for n in $(seq 1 17); do printf '| %s | ケース | 200 | 200 | 合格 |\n' "${n}"; done)"
post "$(payload badge "${APPROVED}

問題ありません。

${table}")"
check 'a table of cases in the open summary is refused' \
  '1 nothing posted' "$(cat "${WORK_DIR}/code") $(request '.')"

post "$(payload badge "${APPROVED}

問題ありません。

## Verification

- Scope: 動かして確認、17 ケース中 17 合格

<details><summary>Manual QA (17/17 passed)</summary>

${table}

</details>")"
check 'the same table inside a fold is posted, with the tally on one line outside it' \
  '0 true' "$(cat "${WORK_DIR}/code") $(request '.body | contains("- Scope: 動かして確認、17 ケース中 17 合格") and contains("| 17 | ケース |")')"

post '{"body":"要約","comments":[{"path":"src/a.ts","body":"行がない"}]}'
check 'a comment without a line is still refused before anything is posted' \
  '1 nothing posted' "$(cat "${WORK_DIR}/code") $(request '.')"

printf '\n%s passed, %s failed\n' "${pass_count}" "${fail_count}"
[[ "${fail_count}" -eq 0 ]]
