#!/usr/bin/env bash
set -euo pipefail

# SessionStart hook: put the body of the mode skill into the session context,
# with the skill's absolute directory so the body can point at worker.md.
#
# Plain stdout, not JSON: on SessionStart Claude Code adds a hook's plain-text
# stdout to the context, so the body needs no escaping. The first line never
# starts with "{", which keeps the output on the plain-text path.
#
# The output is capped at 10,000 characters; past that Claude Code swaps it
# for a file path and a 2,000-character preview. The test holds the real
# skill to 9,000.
#
# A missing or empty skill must not cost the user the session: report on
# stderr and exit 1, which SessionStart treats as a non-blocking error.

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
# MODE_SKILL_DIR is the test seam.
readonly SKILL_DIR="${MODE_SKILL_DIR:-${SCRIPT_DIR}/../skills/mode}"
readonly SKILL_FILE="${SKILL_DIR}/SKILL.md"

fail() {
  echo "[load-mode-skill.sh] $*; the mode skill is not loaded in this session" >&2
  exit 1
}

[[ -r "${SKILL_FILE}" ]] || fail "cannot read ${SKILL_FILE}"

# Frontmatter is the block between a "---" on line 1 and the next "---".
# Blank lines before the first body line go with it.
body="$(awk '
  NR == 1 && $0 == "---" { in_frontmatter = 1; next }
  in_frontmatter { if ($0 == "---") in_frontmatter = 0; next }
  !started && $0 == "" { next }
  { started = 1; print }
' "${SKILL_FILE}")" || fail "cannot read ${SKILL_FILE}"

[[ -n "${body}" ]] || fail "${SKILL_FILE} has no body"

# Same header Claude Code puts above a skill it loads itself.
printf 'Base directory for this skill: %s\n\n%s\n' "$(cd -- "${SKILL_DIR}" && pwd)" "${body}"
