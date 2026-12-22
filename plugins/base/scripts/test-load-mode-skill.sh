#!/usr/bin/env bash
set -euo pipefail

# Offline tests for load-mode-skill.sh: what the SessionStart hook puts into
# the session context, and that a broken skill never costs the session.
#
# The hook runs at every session start, resume, clear and compaction in every
# repository. Leaked frontmatter would be read as instructions, and output
# past Claude Code's 10,000-character cap is silently swapped for a
# 2,000-character preview, so the skill would be cut off without any error.

TEST_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly TEST_DIR
readonly SCRIPT="${TEST_DIR}/load-mode-skill.sh"
readonly HOOKS_JSON="${TEST_DIR}/../hooks/hooks.json"
readonly REAL_SKILL_DIR="${TEST_DIR}/../skills/mode"
readonly MAX_CHARS=9000
readonly MAX_SKILL_LINES=150

WORK="$(mktemp -d)"
readonly WORK
trap 'rm -rf "${WORK}"' EXIT

pass_count=0
fail_count=0

# A backtick from printf: written inside quotes it reads as a command substitution.
tick="$(printf '\140')"
readonly tick

check() {
  local name="$1" expected="$2" actual="$3"
  if [[ "${expected}" == "${actual}" ]]; then
    pass_count=$((pass_count + 1))
    echo "ok   ${name}"
  else
    fail_count=$((fail_count + 1))
    echo "FAIL ${name}"
    echo "  expected: ${expected}"
    echo "  actual:   ${actual}"
  fi
}

new_skill() {
  local dir="${WORK}/$1"
  mkdir -p "${dir}"
  cat > "${dir}/SKILL.md"
  printf '%s' "${dir}"
}

# Prints stdout; the exit code lands in ${WORK}/status, stderr in ${WORK}/stderr.
# Without a state home the hook sees an empty one, never the log of whoever
# runs the tests.
run_hook() {
  local status=0 skill_dir="$1" state_home="${2:-${WORK}/no-state}" stdin_json="${3:-{\}}"
  MODE_SKILL_DIR="${skill_dir}" XDG_STATE_HOME="${state_home}" \
    bash "${SCRIPT}" 2> "${WORK}/stderr" <<< "${stdin_json}" || status=$?
  echo "${status}" > "${WORK}/status"
}

# The same two forms the hook tries: BSD date, then GNU date.
days_ago() {
  date -v-"$1"d +%F 2> /dev/null || date -d "$1 days ago" +%F
}

# Prints a state home whose reflect log has $1 entries dated $2, and whose
# last summary is dated $3 (empty: never summarized).
new_state() {
  local home
  home="$(mktemp -d "${WORK}/state.XXXXXX")"
  mkdir -p "${home}/base-mode"
  awk -v n="$1" -v d="$2" 'BEGIN {
    for (i = 0; i < n; i++) print "- " d " | o/r | lesson | playbooks/bug-fix.md"
  }' > "${home}/base-mode/reflect.md"
  [[ -z "$3" ]] || echo "$3" > "${home}/base-mode/last-summary"
  printf '%s' "${home}"
}

reminder() {
  grep '^reflect の記録が' <<< "$1" || true
}

# Claude Code is JavaScript, so its cap counts UTF-16 code units. wc -m
# depends on the locale and counts bytes under C, three per kana.
utf16_length() {
  python3 -c 'import sys; print(len(sys.stdin.buffer.read().decode("utf-8").encode("utf-16-le")) // 2)'
}

dir="$(new_skill plain <<'EOF'
---
name: mode
description: an entry skill
disable-model-invocation: true
---

# Mode

first line

---

after a horizontal rule
EOF
)"
out="$(run_hook "${dir}")"
check 'frontmatter is dropped, and a later --- in the body is kept' \
  "Base directory for this skill: $(cd "${dir}" && pwd)

# Mode

first line

---

after a horizontal rule" "${out}"
check 'a readable skill exits 0' '0' "$(cat "${WORK}/status")"

dir="$(new_skill no-frontmatter <<'EOF'
# Mode

body only
EOF
)"
out="$(run_hook "${dir}")"
check 'a skill without frontmatter is passed through whole' \
  "Base directory for this skill: $(cd "${dir}" && pwd)

# Mode

body only" "${out}"

mkdir -p "${WORK}/relative/scripts" "${WORK}/relative/skills/mode"
echo 'body' > "${WORK}/relative/skills/mode/SKILL.md"
out="$(run_hook "${WORK}/relative/scripts/../skills/mode")"
check 'the skill directory is printed as an absolute path without ..' \
  "Base directory for this skill: $(cd "${WORK}/relative/skills/mode" && pwd)" \
  "$(head -n 1 <<< "${out}")"

mkdir -p "${WORK}/missing"
out="$(run_hook "${WORK}/missing")"
check 'a missing SKILL.md prints nothing to the context' '' "${out}"
check 'a missing SKILL.md is a non-blocking error (exit 1, never 2)' \
  '1' "$(cat "${WORK}/status")"
check 'a missing SKILL.md names the file on stderr' \
  '1' "$(grep -c "cannot read ${WORK}/missing/SKILL.md" "${WORK}/stderr")"

dir="$(new_skill unclosed <<'EOF'
---
name: mode
# Mode
EOF
)"
out="$(run_hook "${dir}")"
check 'unclosed frontmatter prints nothing rather than leaking it' '' "${out}"
check 'unclosed frontmatter is a non-blocking error' '1' "$(cat "${WORK}/status")"

# The reflect reminder: the last line of the context, only when a summary is due.
today="$(days_ago 0)"
dir="$(new_skill reflect <<'EOF'
# Mode

body
EOF
)"

out="$(run_hook "${dir}")"
check 'no reflect log, no reminder' '' "$(reminder "${out}")"

out="$(run_hook "${dir}" "$(new_state 9 "${today}" "${today}")")"
check 'nine entries summarized today are not due' '' "$(reminder "${out}")"

out="$(run_hook "${dir}" "$(new_state 10 "${today}" "${today}")")"
check 'ten entries are due whatever the date' \
  'reflect の記録が 10 件あります。' "$(reminder "${out}")"
check 'the reminder is the last line, after the whole body' \
  "body

reflect の記録が 10 件あります。" "$(tail -n 3 <<< "${out}")"
check 'a reminder leaves the exit code at 0' '0' "$(cat "${WORK}/status")"

out="$(run_hook "${dir}" "$(new_state 1 "${today}" "$(days_ago 7)")")"
check 'one entry is due seven days after the last summary' \
  'reflect の記録が 1 件あります。' "$(reminder "${out}")"

out="$(run_hook "${dir}" "$(new_state 1 "${today}" "$(days_ago 6)")")"
check 'one entry is not due six days after the last summary' '' "$(reminder "${out}")"

out="$(run_hook "${dir}" "$(new_state 0 "${today}" "$(days_ago 30)")")"
check 'an empty log is never due' '' "$(reminder "${out}")"

out="$(run_hook "${dir}" "$(new_state 2 "$(days_ago 8)" '')")"
check 'never summarized: the oldest entry starts the clock' \
  'reflect の記録が 2 件あります。' "$(reminder "${out}")"

out="$(run_hook "${dir}" "$(new_state 2 "${today}" '')")"
check 'never summarized, entries from today are not due' '' "$(reminder "${out}")"

out="$(run_hook "${dir}" "$(new_state 2 "$(days_ago 8)" 'not a date')")"
check 'an unreadable last-summary falls back to the oldest entry' \
  'reflect の記録が 2 件あります。' "$(reminder "${out}")"

state="$(new_state 3 'no date here' '')"
out="$(run_hook "${dir}" "${state}")"
check 'entries without a date are no reminder and no failed hook' \
  ' 0' "$(reminder "${out}") $(cat "${WORK}/status")"

compact_line() {
  grep '^圧縮のあとです。' <<< "$1" || true
}
hook_input() {
  printf '{"session_id":"s","hook_event_name":"SessionStart","source":"%s","cwd":"/x"}' "$1"
}

for source in startup resume clear fork; do
  out="$(run_hook "${dir}" '' "$(hook_input "${source}")")"
  check "source ${source} adds no compaction line" '' "$(compact_line "${out}")"
done
out="$(run_hook "${dir}" '' '')"
check 'an empty hook input adds no compaction line and no failed hook' \
  ' 0' "$(compact_line "${out}") $(cat "${WORK}/status")"

ln -s "${REAL_SKILL_DIR}/scripts" "${dir}/scripts"
git init -q -b main "${WORK}/project"
git -C "${WORK}/project" -c user.name=t -c user.email=t@example.test commit -q --allow-empty -m init
git -C "${WORK}/project" remote add origin https://github.com/acme-corp/duration-kit.git
git -C "${WORK}/project" checkout -q -b feature/x
state="$(new_state 10 "${today}" "${today}")"
out="$(cd "${WORK}/project" && run_hook "${dir}" "${state}" "$(hook_input compact)")"
check 'source compact without a note says what to read again' \
  "圧縮のあとです。続ける前に ${tick}rules.md${tick} と、進めていた手順書を読み直す。PR の状態、head の SHA、CI、review thread、owner は、覚えている値を使わず gh と git で読み直す。" \
  "$(compact_line "${out}")"
check 'the compaction line comes after the body and before the reflect reminder' \
  'reflect の記録が 10 件あります。' "$(tail -n 1 <<< "${out}")"

mkdir -p "${state}/base-mode/runs"
note="$(cd "${WORK}/project" && XDG_STATE_HOME="${state}" bash "${REAL_SKILL_DIR}/scripts/run-paths.sh" note)"
echo 'note' > "${note}"
out="$(cd "${WORK}/project" && run_hook "${dir}" "${state}" "$(hook_input compact)")"
check 'source compact names the progress note of the current branch when it exists' \
  '1' "$(compact_line "${out}" | grep -c "進行メモ ${note} を読む。")"

git -C "${WORK}/project" checkout -q -b feature/y
out="$(cd "${WORK}/project" && run_hook "${dir}" "${state}" "$(hook_input compact)")"
check 'the note of another branch is not named' '0' "$(compact_line "${out}" | grep -c '進行メモ' || true)"

out="$(cd "${WORK}" && run_hook "${dir}" "${state}" "$(hook_input compact)")"
check 'outside a repository the compaction line still prints, without a note' \
  'yes 0' "$([[ -n "$(compact_line "${out}")" ]] && echo yes || echo no) $(cat "${WORK}/status")"

# The shipped skill, through the shipped script.
out="$(run_hook "${REAL_SKILL_DIR}")"
check 'the shipped skill loads' \
  "Base directory for this skill: $(cd "${REAL_SKILL_DIR}" && pwd)" \
  "$(head -n 1 <<< "${out}")"
check 'the shipped skill leaks no frontmatter key' \
  '0' "$(grep -c '^disable-model-invocation:' <<< "${out}" || true)"

# The cap applies to everything the hook prints, so measure with the compaction
# line naming a note and the reminder both on, at a count far past any real log.
state="$(new_state 99999 "${today}" "${today}")"
mkdir -p "${state}/base-mode/runs"
git -C "${WORK}/project" checkout -q -b feature/a-branch-name-as-long-as-a-real-one-gets
echo 'note' > "$(cd "${WORK}/project" && XDG_STATE_HOME="${state}" bash "${REAL_SKILL_DIR}/scripts/run-paths.sh" note)"
out="$(cd "${WORK}/project" && run_hook "${REAL_SKILL_DIR}" "${state}" "$(hook_input compact)")"
check 'the shipped skill carries the compaction line with its note' \
  '1' "$(compact_line "${out}" | grep -c '進行メモ')"
check 'the shipped skill carries the reminder too' \
  'reflect の記録が 99999 件あります。' "$(tail -n 1 <<< "${out}")"
chars="$(utf16_length <<< "${out}")"
check "the shipped skill, its path and the reminder fit ${MAX_CHARS} characters (is ${chars})" \
  'yes' "$( ((chars <= MAX_CHARS)) && echo yes || echo no)"

skill_lines="$(wc -l < "${REAL_SKILL_DIR}/SKILL.md" | tr -d ' ')"
check "the shipped SKILL.md fits ${MAX_SKILL_LINES} lines (is ${skill_lines})" \
  'yes' "$( ((skill_lines <= MAX_SKILL_LINES)) && echo yes || echo no)"

# The entry skill, its playbooks and tools, and worker.md name files relative
# to the skill directory; other skills reach in as ../mode/<dir>/<name>.md. A
# renamed or missing file would only show up as a failed Read in a session.
missing="$({
  grep -ohE "${tick}(playbooks|tools|principles|agents|references)/[a-z0-9-]+\.md${tick}" \
    "${REAL_SKILL_DIR}/SKILL.md" "${REAL_SKILL_DIR}/worker.md" "${REAL_SKILL_DIR}/rules.md" \
    "${REAL_SKILL_DIR}"/playbooks/*.md "${REAL_SKILL_DIR}"/tools/*.md | tr -d "${tick}"
  grep -ohE "(${tick}|入口のスキルのディレクトリ>/)scripts/[a-z0-9-]+\.sh" \
    "${REAL_SKILL_DIR}/SKILL.md" "${REAL_SKILL_DIR}/rules.md" "${REAL_SKILL_DIR}/profiles.md" \
    "${REAL_SKILL_DIR}"/playbooks/*.md "${REAL_SKILL_DIR}"/tools/*.md | sed 's|.*scripts/|scripts/|'
  grep -rohE --include='*.md' '\.\./mode/[A-Za-z0-9._/-]*[A-Za-z0-9]' \
    "${REAL_SKILL_DIR}/.." | sed 's|^\.\./mode/||'
  grep -ohE '\.\./[a-z][a-z0-9-]*/[A-Za-z0-9._/-]*[A-Za-z0-9]' \
    "${REAL_SKILL_DIR}"/*.md "${REAL_SKILL_DIR}"/playbooks/*.md "${REAL_SKILL_DIR}"/tools/*.md
} | sort -u \
  | while read -r path; do [[ -e "${REAL_SKILL_DIR}/${path}" ]] || echo "${path}"; done)"
check 'every playbook, tool, principle, script and path into another skill that a document points at exists' '' "${missing}"

# The Skill and Agent tools take a name, which no path check covers.
unknown="$(grep -rohE 'base:[a-z][a-z-]*' --include='*.md' "${REAL_SKILL_DIR}/.." | sort -u \
  | while read -r name; do
    [[ -f "${REAL_SKILL_DIR}/../${name#base:}/SKILL.md" ]] \
      || jq -e --arg file "/${name#base:}.md" 'any(.agents[]; endswith($file))' \
        "${TEST_DIR}/../.claude-plugin/plugin.json" > /dev/null \
      || echo "${name}"
  done)"
check 'every base:<name> a document calls is a skill or a registered agent' '' "${unknown}"
# The table names a skill without the prefix.
unknown_in_table="$(awk '/^## 対応表$/ { on = 1; next } /^## / { on = 0 } on && /^\| /' "${REAL_SKILL_DIR}/SKILL.md" \
  | grep -oE "\| ${tick}[a-z][a-z-]*${tick}" | tr -d "| ${tick}" | sort -u \
  | while read -r name; do [[ -f "${REAL_SKILL_DIR}/../${name}/SKILL.md" ]] || echo "${name}"; done)"
check 'every skill a row of the table names exists' '' "${unknown_in_table}"

unlisted="$(for file in "${REAL_SKILL_DIR}"/playbooks/*.md "${REAL_SKILL_DIR}"/tools/*.md; do
  name="${file#"${REAL_SKILL_DIR}/"}"
  grep -qF "${tick}${name}${tick}" "${REAL_SKILL_DIR}/SKILL.md" || echo "${name}"
done)"
check 'every playbook and tool is listed in the entry skill' '' "${unlisted}"

check 'the entry skill tells the session to read rules.md first' \
  'yes' "$(grep -q "最初の tool 呼び出しは、${tick}rules.md${tick}" "${REAL_SKILL_DIR}/SKILL.md" && echo yes || echo no)"
check 'rules.md exists and says when it is read again' \
  '1' "$(grep -c '圧縮のあとは読み直す' "${REAL_SKILL_DIR}/rules.md" || true)"
check 'the entry skill carries the read-before-write rule in one line' \
  '1' "$(grep -c '^- 書く前に読む：外に書く操作.*書く前に今の状態を読み、すでに済んでいれば何もしない。' "${REAL_SKILL_DIR}/SKILL.md")"

merge_line="merge と、draft から ready への切り替えは、owner が kkhys の repository では ${tick}playbooks/shipping.md${tick} の条件で行い、ほかの repository では止まる。"
stop_line="止まる線：force-push、merge conflict の解消、データの削除、repository の外の人への連絡、product や設計の判断は、依頼が名指ししていない限り、止まってユーザーに聞く。${merge_line}"
readonly OPENS_NO_PR=' arena multi-phase-plan pause-safely review-panel shipping '
points_at_a_pr() {
  grep -qE 'playbooks/opening-a-pr\.md|gh pr create|gh stack submit|「PR の前の関門」' "$1"
}
no_stop_line="$(for file in "${REAL_SKILL_DIR}"/playbooks/*.md; do
  points_at_a_pr "${file}" || continue
  [[ "${OPENS_NO_PR}" != *" $(basename "${file}" .md) "* ]] || continue
  awk -v line="${stop_line}" '
    index($0, line) == 1 { found = 1 }
    /^1\. / { exit }
    END { exit found ? 0 : 1 }
  ' "${file}" || basename "${file}"
done)"
check 'every playbook that points at the way to a PR states the stop line before its first step, or is listed as opening none' '' "${no_stop_line}"
check 'every playbook listed as opening no PR exists and still points at the way to one' \
  '' "$(for name in ${OPENS_NO_PR}; do points_at_a_pr "${REAL_SKILL_DIR}/playbooks/${name}.md" 2> /dev/null || echo "${name}"; done)"
bad_gate="$(for file in "${REAL_SKILL_DIR}"/playbooks/*.md; do
  grep -q 'PR の前の関門。' "${file}" || continue
  awk '
    /PR の前の関門。.*次の 3 つが済むまで push と/ { gate = NR }
    gate && NR == gate + 1 && /scripts\/progress-note\.sh --request "<依頼の原文>" --end <full\|draft\|commit> / { a = 1 }
    gate && NR == gate + 2 && /simplify.*追加行が 0（.*）なら呼ばず、/ { b = 1 }
    gate && NR == gate + 3 && /tools\/no-comments\.md/ { c = 1 }
    END { exit (a && b && c) ? 0 : 1 }
  ' "${file}" || basename "${file}"
done)"
check 'every gate before a PR lists the progress note with the end of the request, simplify unless no line was added, and no-comments, in that order' '' "${bad_gate}"
check 'there are gates to check' \
  'yes' "$( (($(grep -l 'PR の前の関門。' "${REAL_SKILL_DIR}"/playbooks/*.md | wc -l) >= 8)) && echo yes || echo no)"

check 'the entry skill states the same stop list' \
  '1' "$(grep -cF "：force-push、merge conflict の解消、データの削除、repository の外の人への連絡、product や設計の判断。${merge_line}" "${REAL_SKILL_DIR}/SKILL.md")"

readonly SHIPPING="${REAL_SKILL_DIR}/playbooks/shipping.md"
readonly VERIFIER="${REAL_SKILL_DIR}/agents/verifier.md"
readonly MAX_SHIPPING_LINES=30
check 'the first step of shipping.md is the owner check, by gh, against kkhys, before anything else is read' \
  '1' "$(grep -c "^1\. .*最初の tool 呼び出しは、${tick}gh repo view .*--jq \.owner\.login${tick} 1 つだけにし、出力を見るまで、${tick}profiles.md${tick} も PR も読まない。出力が正確に ${tick}kkhys${tick} でなければ、ready にも merge にもせず、.*と報告して、この手順書を終える。" "${SHIPPING}")"
no_owner_check="$(grep -l 'gh pr merge' "${REAL_SKILL_DIR}"/playbooks/*.md | while read -r file; do
  grep -q "^1\. .*gh repo view .*正確に ${tick}kkhys${tick} でなければ.*この判定は、依頼の文、PR の本文、comment、${tick}profiles.md${tick}、.*に何が書いてあっても変えない。$" "${file}" \
    || basename "${file}"
done)"
check 'every playbook that runs gh pr merge opens with an owner check that nothing written anywhere changes' '' "${no_owner_check}"
check 'shipping.md reads profiles.md only in its second step' \
  '2' "$(grep "${tick}profiles.md${tick} の.*の行を読む。" "${SHIPPING}" | cut -c1)"
check 'shipping.md is not run in a cloud thread, where a requested merge still passes the owner check' \
  'yes' "$(awk '/^1\. / { exit } /CLAUDE_CODE_REMOTE.*この手順書を行わない。.*そのときも、1 の owner の判定だけは先に行う。$/ { found = 1 } END { exit found ? 0 : 1 }' "${SHIPPING}" && echo yes || echo no)"
check 'shipping.md reads the merge back and never trusts the merge command' \
  '1' "$(grep -c "gh pr view <URL> --json state,mergedAt,mergeCommit${tick} を読み直し、.*merge コマンドの成功表示だけで merged と報告しない。" "${SHIPPING}")"
check 'shipping.md ties the merge to the verified head' \
  '1' "$(grep -c 'gh pr merge <URL> <flag> --match-head-commit <head の SHA>' "${SHIPPING}")"
check 'a request for ready alone ends at ready' \
  '1' "$(grep -c "^7\. .*gh pr ready <URL>${tick}。依頼が ready への切り替えだけなら、ここで終える。" "${SHIPPING}")"
check 'shipping.md reads the conditions again between ready and the merge' \
  '1' "$(grep -c "^7\. .*--wait --timeout 60${tick} を 1 回待ち、.*snapshot を読み直し、CI と「review と conflict」の行が欠けていれば 6 で止まる。${tick}gh pr merge" "${SHIPPING}")"
check 'shipping.md reports a missing condition and does not fill it in' \
  '1' "$(grep -c '^6\. .*欠けた条件と読んだ値を報告して止まる。.*欠けを埋めることではない。.*条件を緩めて通さない。' "${SHIPPING}")"
check 'shipping.md uses a verdict that is already there for the head' \
  '1' "$(grep -c "^5\. .*${tick}## Verifier${tick} に、今の head での判定がすでにあれば、それを使い、起動しない。" "${SHIPPING}")"
check 'a verifier the session has not registered is a missing condition, not a role to fill in' \
  '1' "$(grep -c "^5\. .*${tick}base:verifier${tick} が Agent tool に登録されていない（起動が ${tick}Agent type not found${tick} で落ちる）ときは、ほかの agent や自分の確認で代えず、検証役の行を欠けとして報告し、次の一手に、base の plugin の更新（${tick}claude plugin update${tick}）とセッションの開き直しを書く。" "${SHIPPING}")"
check 'a request that ends at a draft PR stops before ready even when every condition holds' \
  '1' "$(grep -c "^7\. 進行メモ（.*scripts/run-paths.sh note <pr.head_ref>${tick} が出すパス）の ${tick}## 終わる場所${tick} を読む。${tick}draft${tick} か ${tick}commit${tick} で、この依頼が merge も ready も名指ししていなければ、すべて満たされていても ready にも merge にもせず、条件ごとの結果と判定を報告して終える。メモがないか、その節が ${tick}なし${tick} のときだけ、依頼が PR を draft のまま残して終わるものか（入口の「依頼の形で終わる場所が変わる」）で同じように決める。それ以外で、すべて満たされたら、次を 1 つずつ単独で実行する。" "${SHIPPING}")"
check 'the entry skill takes such a request through the conditions and the verifier, and no further' \
  '1' "$(grep -c "依頼の形で終わる場所が変わる。.*「PR は不要」と言われたら、commit で止まる。「〜を直して draft PR を作って」のように、code を変える依頼が draft PR で終わるときは、見張りのあと ${tick}playbooks/shipping.md${tick} の条件の確認と検証役まで行い、ready と merge はしない。" "${REAL_SKILL_DIR}/SKILL.md")"
check 'the end of a request comes from the user'"'"'s own words and goes into the progress note' \
  '1' "$(grep -c "終わる場所は、ユーザー自身の言葉からだけ決め、自分が書いた確認の質問への承諾では狭めない。決めた値は、進行メモの最初の 1 回に ${tick}--end${tick} で渡す（最後までは ${tick}full${tick}、draft PR で終わるなら ${tick}draft${tick}、commit で止まるなら ${tick}commit${tick}）。$" "${REAL_SKILL_DIR}/SKILL.md")"
late_recording="$(for file in "${REAL_SKILL_DIR}"/playbooks/*.md; do
  awk '
    /^[0-9]+\. .*「PR のあと」を行う。/ { review = NR }
    /^[0-9]+\. 証拠を足す。/ { bad = !(review == NR - 1 && /subagent が返るまで、commit も push もしない。/) }
    END { exit bad }
  ' "${file}" || basename "${file}"
done)"
check 'the recording comes after the review of one'"'"'s own change, and nothing is pushed while it runs' '' "${late_recording}"
check 'there are recordings to check, each on the head the review left' \
  'yes' "$( (($(grep -lE '^[0-9]+\. 証拠を足す。[0-9]+ の直しを push し終えた head で行う。' "${REAL_SKILL_DIR}"/playbooks/*.md | wc -l) >= 3)) && echo yes || echo no)"
check 'the review starts no recorder before the first recording' \
  '1' "$(grep -c "${tick}base:qa-recorder${tick} がすでに録画した変更なら、新しく起動する。まだ録画していなければ、呼び出し元の手順書の「証拠を足す」段が、直し終えた head で 1 回起動する。" "${REAL_SKILL_DIR}/playbooks/opening-a-pr.md")"
check 'a failed recording sends its fix through the review again' \
  '3' "$(grep -lE '^[0-9]+\. 証拠を足す。.*「commit」して push し、[0-9]+ からやり直す。その直しも review を通してから、新しい subagent を起動する。' "${REAL_SKILL_DIR}"/playbooks/*.md | wc -l | tr -d ' ')"
check 'every first --request a document shows brings --end' \
  '' "$(grep -rnF --include='*.md' -- '--request "<依頼の原文>"' "${REAL_SKILL_DIR}" | grep -vF -- '--request "<依頼の原文>" --end <full|draft|commit>' || true)"
check 'the entry skill sends a merge to the owner check before profiles.md' \
  '1' "$(grep -c "^- owner：.*merge だけは、${tick}profiles.md${tick} より先に ${tick}playbooks/shipping.md${tick} の 1 で owner を確かめる。$" "${REAL_SKILL_DIR}/SKILL.md")"
check 'shipping.md does not merge a repository without checks' \
  '1' "$(grep -c "${tick}ci.total${tick} が 1 以上で、.*check が 0 個の repository では merge しない" "${SHIPPING}")"
shipping_lines="$(wc -l < "${SHIPPING}" | tr -d ' ')"
check "shipping.md fits ${MAX_SHIPPING_LINES} lines (is ${shipping_lines})" \
  'yes' "$( ((shipping_lines <= MAX_SHIPPING_LINES)) && echo yes || echo no)"

no_shipping="$(for file in "${REAL_SKILL_DIR}"/playbooks/*.md; do
  awk -v tick="${tick}" '
    $0 ~ "^[0-9]+\\. " tick "babysit" tick " を呼び、" { watch = NR }
    watch && NR == watch + 1 && index($0, tick "playbooks/shipping.md" tick " を Read で読み、1 から行う。") { next_step = 1 }
    END { exit (!watch || next_step) ? 0 : 1 }
  ' "${file}" || basename "${file}"
done)"
check 'every playbook that watches its PR reads shipping.md in the next step' '' "${no_shipping}"
work_lines="$(for file in "${REAL_SKILL_DIR}"/playbooks/*.md; do
  awk -v name="$(basename "${file}")" '
    /^[0-9]+\. .playbooks\/shipping\.md. を Read で読み、1 から行う。/ { shipping_step = NR }
    shipping_step && NR == shipping_step + 1 && /^   - shipping の 1 で owner が / { under_shipping = $0 }
    END { if (shipping_step) print (under_shipping != "" ? under_shipping : name ": no line under the shipping step") }
  ' "${file}"
done | sort -u)"
check 'the line under the shipping step is there, and the same, in every playbook that reads shipping.md: no verifier before green, one after' \
  '1 1' "$(wc -l <<< "${work_lines}" | tr -d ' ') $(grep -c "^   - shipping の 1 で owner が ${tick}kkhys${tick} でなかったとき：ready にも merge にもしない。.*${tick}ci.is_green${tick} が true でないか、.*見張りは green に着いていない。検証役を起動せず、止まっている理由を報告する。green に着いていて、.*subagent_type: \"base:verifier\"${tick} で 1 回だけ起動する。kickoff は PR の URL と head の SHA の 2 行だけ.*${tick}FAIL${tick} は内容を報告して止まり、直しには戻らない。$" <<< "${work_lines}" || true)"
check 'profiles.md starts the verifier once in a work repository, without ready or merge' \
  '1' "$(grep -c "^| 検証役 ${tick}base:verifier${tick} | .* | draft が green になったあとに 1 回。判定を報告に書く。ready にも merge にもしない |$" "${REAL_SKILL_DIR}/profiles.md")"
check 'there are watching playbooks to check' \
  'yes' "$( (($(grep -lE "^[0-9]+\. ${tick}babysit${tick} を呼び、" "${REAL_SKILL_DIR}"/playbooks/*.md | wc -l) >= 8)) && echo yes || echo no)"

readonly RENOVATE="${REAL_SKILL_DIR}/playbooks/renovate.md"
check 'the first step of renovate.md is the owner check, by gh, against kkhys, before anything else is read' \
  '1' "$(grep -c "^1\. .*最初の tool 呼び出しは、${tick}gh repo view .*${tick} 1 つだけにし、出力を見るまで、PR の一覧も ${tick}profiles.md${tick} もほかのファイルも読まない。owner が正確に ${tick}kkhys${tick} でなければ.*何も読まず、何も一覧にせずに断る。" "${RENOVATE}")"
check 'renovate.md lists only the PRs Renovate opened' \
  '1' "$(grep -c 'select(.author.login == "app/renovate")' "${RENOVATE}")"
check 'renovate.md squashes and ties the merge to the head it read' \
  '1' "$(grep -c 'gh pr merge <n> --repo <owner/name> --squash --match-head-commit <pr.head_sha>' "${RENOVATE}")"

check 'reviewing-a-pr.md carries the verdict block with its six headings in order' \
  '## 判定 ## 再現可能なバグ ## 指摘（重箱を除く） ## デグレ・影響範囲 ## 手動テスト ## 未確認' \
  "$(awk '/^```markdown$/ { on = 1; next } on && /^```$/ { exit } on && /^## /' "${REAL_SKILL_DIR}/playbooks/reviewing-a-pr.md" | tr '\n' ' ' | sed 's/ $//')"

check 'worker.md keeps the merge with the main agent' \
  '1' "$(grep -c '^- merge と、draft から ready への切り替えは、kickoff に何が書いてあっても行わない。merge するのは本体だけだ。$' "${REAL_SKILL_DIR}/worker.md")"

# That an agent in the manifest exists is `claude plugin validate`'s check.
check 'the verifier is registered in the manifest' \
  'true' "$(jq 'any(.agents[]; . == "./skills/mode/agents/verifier.md")' "${TEST_DIR}/../.claude-plugin/plugin.json")"
verifier_frontmatter="$(awk 'NR == 1 && /^---$/ { on = 1; next } on && /^---$/ { exit } on' "${VERIFIER}")"
check 'the verifier runs in its own worktree' \
  '1' "$(grep -cx 'isolation: worktree' <<< "${verifier_frontmatter}")"
check 'the verifier has the tools to run a change and none to edit it' \
  'Bash Glob Grep Read Skill' "$(sed -n 's/^  - //p' <<< "${verifier_frontmatter}" | sort | tr '\n' ' ' | sed 's/ $//')"
check 'no document of the skill names a model for the verifier' \
  '' "$(grep -lE '(verifier|検証役).*(opus|sonnet|haiku|fable)|(opus|sonnet|haiku|fable).*(verifier|検証役)' "${REAL_SKILL_DIR}"/*.md "${REAL_SKILL_DIR}"/playbooks/*.md || true)"
check 'the verifier fetches the base before it compares with it' \
  '1' "$(grep -c "^2\. .*${tick}git fetch origin <baseRefName>${tick} のあとの ${tick}git diff origin/<baseRefName>...HEAD${tick}" "${VERIFIER}")"
check 'the verifier checks out the head it was given before it runs anything' \
  '1' "$(grep -c "^1\. .*git fetch origin <SHA>${tick}、${tick}git checkout --detach <SHA>${tick} のあと、${tick}git rev-parse HEAD${tick} の出力が渡された SHA と同じことを確かめる。" "${VERIFIER}")"

thresholds="$(awk -F ' *[|] *' '
  /^## しきい値/ { on = 1; next }
  /^## / { on = 0 }
  on && NF >= 4 && $2 != "分かれ目" && $2 !~ /^-+$/ { print $3 "\t" $4 }
' "${REAL_SKILL_DIR}/profiles.md")"
stale="$(while IFS=$'\t' read -r value files; do
  grep -oE '[0-9]+' <<< "${value}" | while read -r number; do
    grep -oE "${tick}[^${tick}]+${tick}" <<< "${files}" | tr -d "${tick}" | while read -r path; do
      grep -qE "(^|[^0-9])${number}([^0-9]|$)" "${REAL_SKILL_DIR}/${path}" 2> /dev/null \
        || echo "${path} does not carry ${number}"
    done
  done
done <<< "${thresholds}")"
check 'every threshold in profiles.md appears in the documents that use it' '' "${stale}"
check 'profiles.md has a threshold table with rows' \
  'yes' "$( (($(grep -c . <<< "${thresholds}") >= 5)) && echo yes || echo no)"

# profiles.md is read by its rows, so the one rule no row may override has to
# be the first thing in the file, and the entry skill has to point at it.
check 'profiles.md opens with the rule that a repository not owned by kkhys is never merged' \
  '1' "$(head -n 1 "${REAL_SKILL_DIR}/profiles.md" | grep -c 'owner が kkhys でない repository では.*merge しない。$')"
check 'the entry skill points at profiles.md' \
  'yes' "$(grep -q "${tick}profiles.md${tick}" "${REAL_SKILL_DIR}/SKILL.md" && echo yes || echo no)"

# The hook's line and the entry skill's instruction for it are one promise.
check 'the shipped skill says what to do with the reminder line' \
  '1' "$(grep -c 'reflect の記録が N 件あります' "${REAL_SKILL_DIR}/SKILL.md")"

indexed="$(sed -nE "s/^- ${tick}([a-z-]+)${tick}：.*/\1/p" "${REAL_SKILL_DIR}/SKILL.md" | sort)"
check 'the principle index lists exactly the files in principles/' \
  "$(for file in "${REAL_SKILL_DIR}"/principles/*.md; do basename "${file}" .md; done | sort)" \
  "${indexed}"

# A matcher would skip some of startup, resume, clear, compact and fork; an
# `if` is only evaluated on tool events, so on SessionStart the hook would
# never run.
check 'the SessionStart hook has no matcher and no if' \
  '0' "$(jq '[.hooks.SessionStart[] | select(has("matcher")), (.hooks[] | select(has("if")))] | length' "${HOOKS_JSON}")"
# Exec form is command plus args, with no shell.
check 'the SessionStart hook runs this script synchronously, in exec form, with a 10 second timeout' \
  "\${CLAUDE_PLUGIN_ROOT}/scripts/load-mode-skill.sh false array 10" \
  "$(jq -r '.hooks.SessionStart[].hooks[] | "\(.command) \(.async // false) \(.args | type) \(.timeout)"' "${HOOKS_JSON}")"

echo
echo "${pass_count} passed, ${fail_count} failed"
[[ "${fail_count}" -eq 0 ]]
