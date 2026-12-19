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
# The second argument is the XDG_STATE_HOME holding the reflect log; without it
# the hook sees an empty one, never the log of whoever runs the tests. The
# third is the hook input Claude Code sends on stdin.
run_hook() {
  local status=0
  MODE_SKILL_DIR="$1" XDG_STATE_HOME="${2:-${WORK}/no-state}" \
    bash "${SCRIPT}" 2> "${WORK}/stderr" <<< "${3:-{\}}" || status=$?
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

# The compaction line: only when the hook input says source: compact.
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

# The note is looked up for the repository and branch the hook runs in, by
# the real run-paths.sh, so the fixture skill directory links to it.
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
echo 'note' > "${state}/base-mode/runs/acme-corp-duration-kit-feature-x.md"
out="$(cd "${WORK}/project" && run_hook "${dir}" "${state}" "$(hook_input compact)")"
check 'source compact names the progress note of the current branch when it exists' \
  '1' "$(compact_line "${out}" | grep -c "進行メモ ${state}/base-mode/runs/acme-corp-duration-kit-feature-x.md を読む。")"

git -C "${WORK}/project" checkout -q -b feature/y
out="$(cd "${WORK}/project" && run_hook "${dir}" "${state}" "$(hook_input compact)")"
check 'the note of another branch is not named' '0' "$(compact_line "${out}" | grep -c '進行メモ' || true)"

out="$(cd "${WORK}" && run_hook "${dir}" "${state}" "$(hook_input compact)")"
check 'outside a repository the compaction line still prints, without a note' \
  '1 0' "$(compact_line "${out}" | grep -c '^圧縮のあとです。') $(cat "${WORK}/status")"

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
echo 'note' > "${state}/base-mode/runs/acme-corp-duration-kit-feature-a-branch-name-as-long-as-a-real-one-gets.md"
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
  grep -ohE "${tick}(playbooks|tools|principles|agents)/[a-z0-9-]+\.md${tick}" \
    "${REAL_SKILL_DIR}/SKILL.md" "${REAL_SKILL_DIR}/worker.md" "${REAL_SKILL_DIR}/rules.md" \
    "${REAL_SKILL_DIR}"/playbooks/*.md "${REAL_SKILL_DIR}"/tools/*.md | tr -d "${tick}"
  # The entry skill's own scripts, named bare or after the skill directory.
  grep -ohE "(${tick}|入口のスキルのディレクトリ>/)scripts/[a-z0-9-]+\.sh" \
    "${REAL_SKILL_DIR}/SKILL.md" "${REAL_SKILL_DIR}/rules.md" "${REAL_SKILL_DIR}/profiles.md" \
    "${REAL_SKILL_DIR}"/playbooks/*.md "${REAL_SKILL_DIR}"/tools/*.md | sed 's|.*scripts/|scripts/|'
  grep -rohE --include='*.md' '\.\./mode/(playbooks|tools|principles)/[a-z0-9-]+\.md' \
    "${REAL_SKILL_DIR}/.." | sed 's|^\.\./mode/||'
} | sort -u \
  | while read -r path; do [[ -f "${REAL_SKILL_DIR}/${path}" ]] || echo "${path}"; done)"
check 'every playbook, tool, principle and script that a skill points at exists' '' "${missing}"

# The entry skill is the only pointer to a playbook or a tool: one it does not
# list is never read.
unlisted="$(for file in "${REAL_SKILL_DIR}"/playbooks/*.md "${REAL_SKILL_DIR}"/tools/*.md; do
  name="${file#"${REAL_SKILL_DIR}/"}"
  grep -qF "${tick}${name}${tick}" "${REAL_SKILL_DIR}/SKILL.md" || echo "${name}"
done)"
check 'every playbook and tool is listed in the entry skill' '' "${unlisted}"

# rules.md is read by a step of the entry skill and again after a compaction;
# the hook's compaction line and that step are one promise.
check 'the entry skill tells the session to read rules.md first' \
  'yes' "$(grep -q "最初の tool 呼び出しは、${tick}rules.md${tick}" "${REAL_SKILL_DIR}/SKILL.md" && echo yes || echo no)"
check 'rules.md exists and says when it is read again' \
  '1' "$(grep -c '圧縮のあとは読み直す' "${REAL_SKILL_DIR}/rules.md" || true)"
check 'the entry skill carries the read-before-write rule in one line' \
  '1' "$(grep -c '^- 書く前に読む：外に書く操作.*書く前に今の状態を読み、すでに済んでいれば何もしない。' "${REAL_SKILL_DIR}/SKILL.md")"

# After a compaction only the head of a playbook may be left, so a playbook
# that ends in a draft PR states the stop line before its first step, in the
# same words everywhere.
stop_line='止まる線：merge、draft から ready への切り替え、force-push、merge conflict の解消、データの削除、repository の外の人への連絡、product や設計の判断は、依頼が名指ししていない限り、止まってユーザーに聞く。'
no_stop_line="$(for file in "${REAL_SKILL_DIR}"/playbooks/*.md; do
  grep -q 'draft PR' "${file}" || continue
  awk -v line="${stop_line}" '
    index($0, line) == 1 { found = 1 }
    /^1\. / { exit }
    END { exit found ? 0 : 1 }
  ' "${file}" || basename "${file}"
done)"
check 'every playbook that opens a draft PR states the stop line before its first step' '' "${no_stop_line}"
# The gate is the one step both models never skip, so the progress note is
# written there, before the two cleanups, in every playbook that has a gate.
bad_gate="$(for file in "${REAL_SKILL_DIR}"/playbooks/*.md; do
  grep -q 'PR の前の関門。' "${file}" || continue
  awk '
    /PR の前の関門。.*次の 3 つが済むまで push と/ { gate = NR }
    gate && NR == gate + 1 && /scripts\/progress-note\.sh --request/ { a = 1 }
    gate && NR == gate + 2 && /simplify/ { b = 1 }
    gate && NR == gate + 3 && /tools\/no-comments\.md/ { c = 1 }
    END { exit (a && b && c) ? 0 : 1 }
  ' "${file}" || basename "${file}"
done)"
check 'every gate before a PR lists the progress note, simplify and no-comments, in that order' '' "${bad_gate}"
check 'there are gates to check' \
  'yes' "$( (($(grep -l 'PR の前の関門。' "${REAL_SKILL_DIR}"/playbooks/*.md | wc -l) >= 8)) && echo yes || echo no)"

check 'the entry skill states the same stop list' \
  '1' "$(grep -c 'merge、draft から ready への切り替え、force-push、merge conflict の解消、データの削除、repository の外の人への連絡、product や設計の判断。$' "${REAL_SKILL_DIR}/SKILL.md")"

# profiles.md lists every threshold with the documents that use it. A number
# changed in one place only would make two sessions decide differently.
stale="$(awk -F ' *[|] *' '
  /^## しきい値/ { on = 1; next }
  /^## / { on = 0 }
  on && NF >= 4 && $2 != "分かれ目" && $2 !~ /^-+$/ { print $3 "\t" $4 }
' "${REAL_SKILL_DIR}/profiles.md" | while IFS=$'\t' read -r value files; do
  grep -oE '[0-9]+' <<< "${value}" | while read -r number; do
    grep -oE "${tick}[^${tick}]+${tick}" <<< "${files}" | tr -d "${tick}" | while read -r path; do
      grep -qE "(^|[^0-9])${number}([^0-9]|$)" "${REAL_SKILL_DIR}/${path}" 2> /dev/null \
        || echo "${path} does not carry ${number}"
    done
  done
done)"
check 'every threshold in profiles.md appears in the documents that use it' '' "${stale}"
check 'profiles.md has a threshold table with rows' \
  'yes' "$( (($(awk '/^## しきい値/ { on = 1; next } /^## / { on = 0 } on && /^[|] / { n++ } END { print n + 0 }' "${REAL_SKILL_DIR}/profiles.md") >= 5)) && echo yes || echo no)"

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

# The hook loads the skill, so auto-invocation would load it a second time.
check 'the shipped skill is not model-invocable' \
  '1' "$(grep -c '^disable-model-invocation: true$' "${REAL_SKILL_DIR}/SKILL.md")"

# A matcher would skip some of startup, resume, clear, compact and fork; an
# `if` is only evaluated on tool events, so on SessionStart the hook would
# never run.
check 'the SessionStart hook has no matcher and no if' \
  '0' "$(jq '[.hooks.SessionStart[] | select(has("matcher")), (.hooks[] | select(has("if")))] | length' "${HOOKS_JSON}")"
check 'the SessionStart hook runs this script synchronously' \
  "\${CLAUDE_PLUGIN_ROOT}/scripts/load-mode-skill.sh false" \
  "$(jq -r '.hooks.SessionStart[].hooks[] | "\(.command) \(.async // false)"' "${HOOKS_JSON}")"

echo
echo "${pass_count} passed, ${fail_count} failed"
[[ "${fail_count}" -eq 0 ]]
