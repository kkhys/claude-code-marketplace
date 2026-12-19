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
#
# After a compaction (the hook's input says source: compact) one line follows
# the body: what to read again before going on. Compaction keeps a summary, not
# the rules or the playbook the session was in, and a remembered PR state or
# SHA may be stale. The progress note is named only when it exists for the
# branch the session is on.
#
# The last line, when present, counts the entries playbooks/reflect.md has
# appended to the reflect log. The log is a local file a cloud schedule cannot
# read, so this hook is what prompts the summary.

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
# MODE_SKILL_DIR is the test seam.
readonly SKILL_DIR="${MODE_SKILL_DIR:-${SCRIPT_DIR}/../skills/mode}"
readonly SKILL_FILE="${SKILL_DIR}/SKILL.md"
readonly REFLECT_DIR="${XDG_STATE_HOME:-${HOME:-}/.local/state}/base-mode"
# Starting values: remind at this many entries, or once the last summary is
# this many days old and at least one entry is waiting.
readonly REFLECT_MAX_ENTRIES=10
readonly REFLECT_MAX_DAYS=7

fail() {
  echo "[load-mode-skill.sh] $*; the mode skill is not loaded in this session" >&2
  exit 1
}

# Prints the reminder line or nothing. An unreadable log or date is no reminder,
# never a failed hook.
reflect_reminder() {
  local log="${REFLECT_DIR}/reflect.md" count last cutoff
  [[ -r "${log}" ]] || return 0
  count="$(grep -c '^- ' "${log}" || true)"
  ((count > 0)) || return 0
  if ((count < REFLECT_MAX_ENTRIES)); then
    last="$(head -n 1 "${REFLECT_DIR}/last-summary" 2> /dev/null || true)"
    # Never summarized: the oldest entry starts the clock. Entries are appended,
    # so the first dated line is the oldest.
    [[ "${last}" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] \
      || last="$(grep -m 1 -oE '^- [0-9]{4}-[0-9]{2}-[0-9]{2}' "${log}" | cut -c 3- || true)"
    [[ -n "${last}" ]] || return 0
    # BSD date first (macOS), then GNU date (CI).
    cutoff="$(date -v-"${REFLECT_MAX_DAYS}"d +%F 2> /dev/null \
      || date -d "${REFLECT_MAX_DAYS} days ago" +%F 2> /dev/null)" || return 0
    [[ ! "${last}" > "${cutoff}" ]] || return 0
  fi
  printf '\nreflect の記録が %s 件あります。\n' "${count}"
}

# Prints the line or nothing. No note, or no repository, only shortens it.
compact_reminder() {
  local input="" note=""
  # A terminal has no hook input to read, and cat would wait on it.
  [[ -t 0 ]] || input="$(cat)"
  [[ "${input}" =~ \"source\"[[:space:]]*:[[:space:]]*\"compact\" ]] || return 0
  note="$(bash "${SKILL_DIR}/scripts/run-paths.sh" note 2> /dev/null)" || note=""
  # shellcheck disable=SC2016  # the backticks are markdown, not a substitution
  printf '\n圧縮のあとです。続ける前に `rules.md` と、進めていた手順書を読み直す。'
  [[ -z "${note}" || ! -f "${note}" ]] || printf '進行メモ %s を読む。' "${note}"
  printf 'PR の状態、head の SHA、CI、review thread、owner は、覚えている値を使わず gh と git で読み直す。\n'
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
compact_reminder || true
reflect_reminder || true
