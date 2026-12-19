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
readonly MAX_BODY_LINES=80

WORK="$(mktemp -d)"
readonly WORK
trap 'rm -rf "${WORK}"' EXIT

pass_count=0
fail_count=0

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
run_hook() {
  local status=0
  MODE_SKILL_DIR="$1" bash "${SCRIPT}" 2> "${WORK}/stderr" || status=$?
  echo "${status}" > "${WORK}/status"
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

# The shipped skill, through the shipped script.
out="$(bash "${SCRIPT}")"
check 'the shipped skill loads' \
  "Base directory for this skill: $(cd "${REAL_SKILL_DIR}" && pwd)" \
  "$(head -n 1 <<< "${out}")"
check 'the shipped skill leaks no frontmatter key' \
  '0' "$(grep -c '^disable-model-invocation:' <<< "${out}" || true)"

chars="$(utf16_length <<< "${out}")"
check "the shipped skill plus its path fits ${MAX_CHARS} characters (is ${chars})" \
  'yes' "$( ((chars <= MAX_CHARS)) && echo yes || echo no)"

body_lines="$(tail -n +3 <<< "${out}" | wc -l | tr -d ' ')"
check "the shipped skill body fits ${MAX_BODY_LINES} lines (is ${body_lines})" \
  'yes' "$( ((body_lines <= MAX_BODY_LINES)) && echo yes || echo no)"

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
