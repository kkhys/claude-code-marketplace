#!/usr/bin/env bash
set -euo pipefail

# Tests for lib/review-format.py: the look and length rules every review
# summary, line comment and thread reply passes before it is posted.
#
# The script is the only thing between a draft and the PR author's inbox once
# a review is submitted without the user reading it first. A rule it stops
# enforcing is a rule nobody enforces, and a normalization that is not
# idempotent rewrites a body again on every retry.

TEST_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly TEST_DIR
readonly SCRIPT="${TEST_DIR}/lib/review-format.py"

WORK="$(mktemp -d)"
readonly WORK
trap 'rm -rf "${WORK}"' EXIT

pass_count=0
fail_count=0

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

readonly APPROVED='![Claude Code approved](https://img.shields.io/badge/Claude_Code-approved-2ea44f?style=flat-square)'
readonly NEEDS_FIX='![Claude Code needs fix](https://img.shields.io/badge/Claude_Code-needs_fix-d73a49?style=flat-square)'
readonly CODEX_NEEDS_FIX='![Codex needs fix](https://img.shields.io/badge/Codex-needs_fix-d73a49?style=flat-square)'
readonly QUESTION='![Claude Code question](https://img.shields.io/badge/Claude_Code-question-0969da?style=flat-square)'
readonly OPTIONAL='![Claude Code optional](https://img.shields.io/badge/Claude_Code-optional-6e7781?style=flat-square)'
readonly FIXED='![Claude Code fixed](https://img.shields.io/badge/Claude_Code-fixed-2ea44f?style=flat-square)'

# Runs the script on a payload; stdout lands in ${WORK}/out, stderr in
# ${WORK}/err, the exit code in ${WORK}/code.
run() {
  local kind="$1" payload="$2" code=0
  printf '%s' "${payload}" > "${WORK}/payload.json"
  python3 "${SCRIPT}" "${kind}" "${WORK}/payload.json" > "${WORK}/out" 2> "${WORK}/err" || code=$?
  printf '%s' "${code}" > "${WORK}/code"
}

# A review whose summary is $1 and whose comments are the remaining arguments.
review() {
  local body="$1"
  shift
  jq -n --arg body "${body}" '{body: $body, comments: [$ARGS.positional[] | {path: "a.ts", line: 1, body: .}]}' \
    --args "$@"
}

replies() {
  jq -n '{replies: [$ARGS.positional[] | {thread_id: "T", body: .}]}' --args "$@"
}

# Assert that a text of the given kind (body, comment, reply) is refused with
# a message containing $3.
refuses() {
  local label="$1" kind="$2" expected="$3" text="$4"
  case "${kind}" in
    body) run review "$(review "${text}")" ;;
    comment) run review "$(review '' "${text}")" ;;
    reply) run replies "$(replies "${text}")" ;;
  esac
  if [[ "$(cat "${WORK}/code")" == "1" && ! -s "${WORK}/out" ]] && grep -qF -- "${expected}" "${WORK}/err"; then
    check "${label}" ok ok
  else
    check "${label}" "exit 1, no output, stderr containing: ${expected}" \
      "exit $(cat "${WORK}/code"): $(cat "${WORK}/err")"
  fi
}

accepts() {
  local label="$1" kind="$2" text="$3"
  case "${kind}" in
    body) run review "$(review "${text}")" ;;
    comment) run review "$(review '' "${text}")" ;;
    reply) run replies "$(replies "${text}")" ;;
  esac
  check "${label}" '0 ' "$(cat "${WORK}/code") $(cat "${WORK}/err")"
}

# --- blank lines are added, and only once -------------------------------------

cramped="(aside)
${NEEDS_FIX}
通話中にささやきで参加すると、文字起こしに発言が出ません。修正をお願いします。
## Findings
- \`src/call.ts:42\` ささやきの発言が文字起こしに出ない
<details><summary>Checked (1)</summary>
- 通常の通話では文字起こしに発言が出ました。
</details>"
spaced="(aside)

${NEEDS_FIX}

通話中にささやきで参加すると、文字起こしに発言が出ません。修正をお願いします。

## Findings

- \`src/call.ts:42\` ささやきの発言が文字起こしに出ない

<details><summary>Checked (1)</summary>

- 通常の通話では文字起こしに発言が出ました。

</details>"

run review "$(review "${cramped}")"
once="$(jq -r '.body' "${WORK}/out")"
check 'a blank line is added after the aside line, the badge line, around a heading and around a fold' \
  "${spaced}" "${once}"
run review "$(review "${once}")"
check 'a second pass changes nothing' "${once}" "$(jq -r '.body' "${WORK}/out")"

run review "$(review '' "${NEEDS_FIX}
発言が文字起こしに出ません。")"
check 'a comment gets the blank line after its badge' \
  "${NEEDS_FIX}

発言が文字起こしに出ません。" "$(jq -r '.comments[0].body' "${WORK}/out")"

run review "$(review "${APPROVED}  ${CODEX_NEEDS_FIX/needs_fix-d73a49/approved-2ea44f}

問題ありません。")"
check 'badges on one line are joined by a single space' \
  "${APPROVED} ${CODEX_NEEDS_FIX/needs_fix-d73a49/approved-2ea44f}" "$(jq -r '.body' "${WORK}/out" | head -n 1)"

run review "$(review "<details>
<summary>Checked (1)</summary>
- 確認しました。
</details>
続きの文です。")"
check 'a summary on its own line stays with its details tag' \
  "<details>
<summary>Checked (1)</summary>

- 確認しました。

</details>

続きの文です。" "$(jq -r '.body' "${WORK}/out")"

# --- the look: one case per rule ----------------------------------------------

refuses 'a badge and a sentence on one line are refused' comment 'a badge line holds other text' \
  "${NEEDS_FIX} 発言が文字起こしに出ません。"
refuses 'a ### heading is refused' body 'only ## headings' "### Findings"
refuses 'a # heading is refused' body 'only ## headings' "# Findings"
refuses 'bold text is refused' comment 'bold text' "ここが **重要** です。"
refuses 'a nested list item is refused' body 'a nested list item' "- 親
  - 子"
refuses 'a table outside a fold is refused' body 'a table outside <details>' "| # | ケース |
|---|---|
| 1 | 通話 |"
accepts 'a table inside a fold is accepted' body "<details><summary>Manual QA (1/1 passed)</summary>

| # | ケース |
|---|---|
| 1 | 通話 |

</details>"
accepts 'bold and a heading inside a code fence are not read as markdown' comment "次のとおりです。

\`\`\`md
### title
**bold**
\`\`\`"
accepts 'bold inside inline code is not read as markdown' comment "\`**kwargs\` と \`**opts\` を渡します。"

# --- length -------------------------------------------------------------------

twelve="$(printf -- '- 行 %s\n' 1 2 3 4 5 6 7 8 9 10 11 12)"
accepts 'twelve lines outside a fold are accepted' body "${twelve}"
refuses 'a thirteenth line is refused' body '13 lines outside <details> (limit 12' "${twelve}
- 行 13"
accepts 'headings, badge lines, blank lines and folded lines are not counted' body "${APPROVED}

## Verification

${twelve}

<details><summary>Checked (3)</summary>

- 一。
- 二。
- 三。

</details>"

four='A が通話中に B がささやきで参加すると、A の文字起こしに B の発言が出ません。原因は購読の条件です。条件に whisper を足してください。判断をお願いします。'
accepts 'four sentences in a comment are accepted' comment "${NEEDS_FIX}

${four}"
refuses 'six sentences in a comment are refused' comment '6 sentences outside <details> (limit 4)' \
  "${NEEDS_FIX}

${four}念のため書きます。もう 1 文あります。"
accepts 'the same comment passes once the extra sentences are folded' comment "${NEEDS_FIX}

${four}

<details><summary>Repro</summary>

念のため書きます。もう 1 文あります。

</details>"
accepts 'dots in a link, a path and a version are not sentence ends' comment \
  "[abc1234](https://github.com/o/r/commit/abc1234.diff) で \`src/a.b.ts:12\` を直し、v1.2.3 に合わせました。"
accepts 'a suggestion block is not counted as sentences' comment "${OPTIONAL}

${four}

\`\`\`suggestion
const a = 1; // one. two. three. four. five.
\`\`\`"

accepts 'two sentences in a reply are accepted' reply "${FIXED}

[abc1234](https://github.com/o/r/commit/abc1234) で修正しました。購読の条件に whisper を足しています。"
refuses 'three sentences in a reply are refused' reply '3 sentences outside <details> (limit 2)' \
  "修正しました。条件を足しました。テストも足しました。"

# --- badges -------------------------------------------------------------------

refuses 'a verdict the summary does not have is refused' body "badge verdict 'looks good'" \
  "${APPROVED/approved-2ea44f/looks_good-2ea44f}

問題ありません。"
refuses 'a nit badge on a comment is refused' comment "badge verdict 'nit'" \
  "${NEEDS_FIX/needs_fix-d73a49/nit-6e7781}

名前を変えてください。"
refuses 'an approved badge on a comment is refused' comment "badge verdict 'approved'" "${APPROVED}

問題ありません。"
refuses 'a needs fix badge on a reply is refused' reply "badge verdict 'needs fix'" "${NEEDS_FIX}

直しました。"

run review "$(review '' "${QUESTION}

一つ目ですか。" "${QUESTION}

二つ目ですか。")"
check 'two questions in a review are accepted' '0' "$(cat "${WORK}/code")"
run review "$(review '' "${QUESTION}

一つ目ですか。" "${QUESTION}

二つ目ですか。" "${QUESTION}

三つ目ですか。")"
check 'a third question is refused' '1 3 question comments (limit 2 per review)' \
  "$(cat "${WORK}/code") $(cat "${WORK}/err")"
run review "$(review '' "${OPTIONAL}

一つ目です。" "${OPTIONAL}

二つ目です。")"
check 'a second optional is refused' '1 2 optional comments (limit 1 per review)' \
  "$(cat "${WORK}/code") $(cat "${WORK}/err")"

# --- which bodies a badge signs -----------------------------------------------

run review "$(review "${APPROVED}

問題ありません。" "${OPTIONAL}

任意です。")"
check 'a review is badged when the summary and every comment carry a badge' \
  'true' "$(jq '.badged' "${WORK}/out")"
run review "$(review "${APPROVED}

問題ありません。" "任意です。")"
check 'one comment without a badge leaves the review unbadged' 'false' "$(jq '.badged' "${WORK}/out")"
run review "$(review '' "${OPTIONAL}

任意です。")"
check 'a review without a summary is unbadged' 'false' "$(jq '.badged' "${WORK}/out")"

run replies "$(replies "${FIXED}

直しました。" "(aside)

${FIXED}

直しました。" "直しました。

${FIXED}")"
check 'a reply is badged when it opens with a badge line, an aside line before it allowed' \
  '[true,true,false]' "$(jq -c '[.replies[].badged]' "${WORK}/out")"

run review "$(review "問題ありません。

<details><summary>Checked (1)</summary>

${APPROVED}

- 確認しました。

</details>" "${OPTIONAL}

任意です。")"
check 'a badge only inside a fold does not sign the summary' 'false' "$(jq '.badged' "${WORK}/out")"

# The watcher recognizes an answered thread by the marker or the Claude Code
# badge; a reply signed by any other name has to keep the marker.
run replies "$(replies "${FIXED/Claude_Code/Codex}

直しました。")"
check 'a reply under another agent name is not badged' 'false' "$(jq '.replies[0].badged' "${WORK}/out")"

# --- where a rule ends -------------------------------------------------------

accepts 'one sentence wrapped over three lines is one sentence' reply "Fixed in abc1234 by keying the cache on the
speaker id instead of the call id, so a whisper
no longer overwrites the main transcript."
accepts 'a full stop inside a quotation or an abbreviation ends no sentence' reply \
  "表示を「保存しました。」に変更しました。Fixed short inputs, e.g. an empty line."
accepts 'underscores in a link target are not bold' comment \
  "読み込みで落ちます。[\`__init__.py\`](https://github.com/o/r/blob/abc/pkg/__init__.py#L3) を直してください。"

refuses 'a fold written on one line does not hide what follows it' reply '4 sentences outside <details>' \
  "<details><summary>Why</summary>x</details>

One. Two. Three. Four."
accepts 'the outer fold still holds its table after an inner fold closes' body "<details><summary>A</summary>

<details><summary>B</summary>

x

</details>

| a | b |
|---|---|

</details>"
refuses 'an open details hides nothing, so its lines count' body '13 lines outside <details>' \
  "<details open><summary>Checked (13)</summary>

${twelve}
- 行 13

</details>"
refuses 'a fence is closed only by its own marker, so what follows it is still checked' comment 'bold text' \
  "次のとおりです。

\`\`\`\`markdown
\`\`\`bash
echo
\`\`\`\`

ここが **重要** です。"
accepts 'a tilde line inside a backtick fence does not end it' comment "次のとおりです。

\`\`\`md
~~~
### not a heading
\`\`\`"

run replies "$(replies "	
${FIXED}

直しました。")"
once="$(jq -r '.replies[0].body' "${WORK}/out")"
run replies "$(replies "${once}")"
check 'a whitespace-only first line is dropped at once, not on the second pass' \
  "${once}" "$(jq -r '.replies[0].body' "${WORK}/out")"

# --- the reply signature, as the thread reader reads it ----------------------

LIB_DIR="${TEST_DIR}/lib"
# Assert that a reply leaves without the marker exactly when the reader will
# take the posted text for the agent's reply.
agrees() {
  local label="$1" text="$2" badged recognized
  run replies "$(replies "${text}")"
  badged="$(jq '.replies[0].badged' "${WORK}/out")"
  recognized="$(jq -L "${LIB_DIR}" 'include "unresolved-threads"; .replies[0].body | is_agent_reply' "${WORK}/out")"
  check "${label}" "$3 $3" "${badged} ${recognized}"
}
agrees 'a Codex badge before the Claude Code one is moved behind it, and both sides agree' \
  "${FIXED/Claude_Code/Codex} ${FIXED}

直しました。" true
agrees 'an indented aside line is normalized, and both sides agree' " (aside)

${FIXED}

直しました。" true
agrees 'two aside lines are not a signature on either side' "(aside)

(aside)

${FIXED}

直しました。" false

refuses 'the refused text is named by its place in the payload' comment 'comments[0] (a.ts:1): ' \
  "ここが **重要** です。"

printf '\n%s passed, %s failed\n' "${pass_count}" "${fail_count}"
[[ "${fail_count}" -eq 0 ]]
