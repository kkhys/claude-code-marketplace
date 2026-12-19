#!/usr/bin/env bash
set -euo pipefail

# Tests for reply-to-review-threads.sh: payload validation, and what a reply
# looks like when it reaches GitHub, against a gh stub.
#
# A malformed entry found mid-loop used to abort after earlier replies had
# already been posted, leaving threads half-answered, so every rejection has to
# happen before the first request. The posted text matters as much: a reply is
# signed by the marker or by its badge, and the watcher reads that signature to
# know a thread is answered.

TEST_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly TEST_DIR
readonly SCRIPT="${TEST_DIR}/reply-to-review-threads.sh"
LIB_DIR="$(cd -- "${TEST_DIR}/../../../scripts/lib" && pwd)"
readonly LIB_DIR

pass_count=0
fail_count=0

WORK_DIR="$(mktemp -d)"
readonly WORK_DIR
trap 'rm -rf "${WORK_DIR}"' EXIT

# Assert the script's exit code and that its output mentions `expect_output`.
expect_reject() {
  local label="$1" payload="$2" expect_code="$3" expect_output="$4"
  local file="${WORK_DIR}/payload.json" output code=0
  printf '%s' "${payload}" > "${file}"
  output="$(bash "${SCRIPT}" "${file}" 2>&1)" || code=$?
  if [[ "${code}" -eq "${expect_code}" && "${output}" == *"${expect_output}"* ]]; then
    printf 'ok   %s\n' "${label}"
    pass_count=$((pass_count + 1))
  else
    printf 'FAIL %s\n       expected: exit %s containing %q\n       actual:   exit %s: %s\n' \
      "${label}" "${expect_code}" "${expect_output}" "${code}" "${output}" >&2
    fail_count=$((fail_count + 1))
  fi
}

expect_reject 'a missing body is rejected before anything is posted' \
  '{"replies":[{"thread_id":"T1"}]}' 1 'lack a non-empty thread_id and body'

expect_reject 'a null body is rejected' \
  '{"replies":[{"thread_id":"T1","body":null}]}' 1 'lack a non-empty thread_id and body'

expect_reject 'an empty body is rejected' \
  '{"replies":[{"thread_id":"T1","body":""}]}' 1 'lack a non-empty thread_id and body'

expect_reject 'a missing thread_id is rejected' \
  '{"replies":[{"body":"fixed in abc1234"}]}' 1 'lack a non-empty thread_id and body'

# The whole batch is rejected, not just the bad entry: posting the good half
# would leave the caller unable to tell which threads still need a reply.
expect_reject 'one bad entry rejects the entire batch' \
  '{"replies":[{"thread_id":"T1","body":"ok"},{"thread_id":"T2"}]}' \
  1 '1 of 2 replies'

expect_reject 'a non-array replies field is rejected' \
  '{"replies":"nope"}' 1 "must contain a 'replies' array"

expect_reject 'invalid JSON is rejected' \
  '{"replies":' 1 'Invalid JSON'

expect_reject 'an empty replies array is a no-op, not an error' \
  '{"replies":[]}' 0 'No replies to post.'

# Guards the marker contract the callers rely on: idempotent, first-token.
# Exercises the shared attribution module the scripts themselves load, not a
# copy of the expression, so drift in scripts/lib/attribution.jq fails here.
check_marker() {
  local label="$1" input="$2" expected="$3" actual
  actual="$(jq -rn -L "${LIB_DIR}" --argjson body "${input}" \
    'include "attribution"; $body | attribute')"
  if [[ "${actual}" == "${expected}" ]]; then
    printf 'ok   %s\n' "${label}"
    pass_count=$((pass_count + 1))
  else
    printf 'FAIL %s\n       expected: %s\n       actual:   %s\n' \
      "${label}" "${expected}" "${actual}" >&2
    fail_count=$((fail_count + 1))
  fi
}

check_marker 'the marker is prepended to a plain body' \
  '"abc1234 で修正しました。"' '[from Claude Code] abc1234 で修正しました。'
check_marker 'an already-marked body is left alone' \
  '"[from Claude Code] すでに付いている"' '[from Claude Code] すでに付いている'
check_marker 'a null body becomes the bare marker' \
  'null' '[from Claude Code]'
check_marker 'an empty body becomes the bare marker' \
  '""' '[from Claude Code]'

# gh stub: keeps the body of every reply it is asked to post, one JSON string
# per line.
mkdir -p "${WORK_DIR}/bin"
cat > "${WORK_DIR}/bin/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$1 $2" != "api graphql" ]]; then
  printf 'gh stub: unexpected call: %s\n' "$*" >&2
  exit 64
fi
for arg in "$@"; do
  if [[ "${arg}" == body=* ]]; then
    jq -cn --arg body "${arg#body=}" '$body' >> "${GH_STUB_DIR:?}/posted.jsonl"
  fi
done
EOF
chmod +x "${WORK_DIR}/bin/gh"

readonly FIXED='![Claude Code fixed](https://img.shields.io/badge/Claude_Code-fixed-2ea44f?style=flat-square)'

# Posts a payload through the stub and prints the bodies that reached it as a
# JSON array ([] when nothing was posted). The exit code lands in ${WORK_DIR}/code.
posted() {
  local file="${WORK_DIR}/payload.json" code=0
  : > "${WORK_DIR}/posted.jsonl"
  printf '%s' "$1" > "${file}"
  PATH="${WORK_DIR}/bin:${PATH}" GH_STUB_DIR="${WORK_DIR}" \
    bash "${SCRIPT}" "${file}" > /dev/null 2> "${WORK_DIR}/err.txt" || code=$?
  printf '%s' "${code}" > "${WORK_DIR}/code"
  jq -cs '.' "${WORK_DIR}/posted.jsonl"
}

check_posted() {
  local label="$1" expected="$2" actual="$3"
  if [[ "${actual}" == "${expected}" ]]; then
    printf 'ok   %s\n' "${label}"
    pass_count=$((pass_count + 1))
  else
    printf 'FAIL %s\n       expected: %s\n       actual:   %s\n' \
      "${label}" "${expected}" "${actual}" >&2
    fail_count=$((fail_count + 1))
  fi
}

replies() {
  local attribution="$1"
  shift
  jq -n --arg attribution "${attribution}" \
    '{replies: [$ARGS.positional[] | {thread_id: "T1", body: .}]}
     + (if $attribution == "" then {} else {attribution: $attribution} end)' --args "$@"
}

check_posted 'a plain reply is posted with the marker' \
  '["[from Claude Code] abc1234 で修正しました。"]' \
  "$(posted "$(replies '' 'abc1234 で修正しました。')")"

check_posted 'with attribution badge a reply that opens with a badge carries no marker, and gets its blank line' \
  "$(jq -cn --arg b "${FIXED}" '[$b + "\n\n提案のとおり修正しました。"]')" \
  "$(posted "$(replies badge "${FIXED}
提案のとおり修正しました。")")"

check_posted 'posting the normalized reply again gives the same text' \
  "$(jq -cn --arg b "${FIXED}" '[$b + "\n\n提案のとおり修正しました。"]')" \
  "$(posted "$(replies badge "${FIXED}

提案のとおり修正しました。")")"

check_posted 'with attribution badge a reply without a badge still gets the marker' \
  '["[from Claude Code] 提案のとおり修正しました。"]' \
  "$(posted "$(replies badge '提案のとおり修正しました。')")"

check_posted 'a badge without the attribution item keeps the marker' \
  'true' "$(posted "$(replies '' "${FIXED}

提案のとおり修正しました。")" | jq '.[0] | startswith("[from Claude Code] ")')"

# Every reply this script posts has to be one the thread reader takes for the
# agent's: a reply it does not recognize is answered a second time.
recognized() {
  jq -c -L "${LIB_DIR}" 'include "unresolved-threads"; map(is_agent_reply)'
}
check_posted 'a reply signed by the badge and one signed by the marker both read as the agent reply' \
  '[true,true]' \
  "$(posted "$(jq -n --arg b "${FIXED}" '{attribution: "badge", replies: [
       {thread_id: "T1", body: ($b + "\n\n提案のとおり修正しました。")},
       {thread_id: "T2", body: "提案のとおり修正しました。"}]}')" | recognized)"

check_posted 'a reply under another agent name keeps the marker, so it is still recognized' \
  '[true]' \
  "$(posted "$(replies badge "${FIXED/Claude_Code/Codex}

提案のとおり修正しました。")" | recognized)"

check_posted 'a three-sentence reply rejects the whole batch before anything is posted' \
  '[] 1 1' \
  "$(posted "$(replies badge "${FIXED}

提案のとおり修正しました。" '直しました。条件を足しました。テストも足しました。')") $(cat "${WORK_DIR}/code") $(grep -c 'replies\[1\] (T1): 3 sentences' "${WORK_DIR}/err.txt")"

check_posted 'a badge and the sentence on one line are rejected' \
  '[] 1' "$(posted "$(replies badge "${FIXED} 提案のとおり修正しました。")") $(cat "${WORK_DIR}/code")"

printf '\n%s passed, %s failed\n' "${pass_count}" "${fail_count}"
[[ "${fail_count}" -eq 0 ]]
