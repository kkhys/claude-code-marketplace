#!/usr/bin/env bash
set -euo pipefail

# Offline tests for the entry skill's scripts: log.sh, run-paths.sh and
# check-pr-body.sh.
#
# These three hold what must not change between two runs of the same request:
# the decision log never loses a row, the progress note and the log of a run
# always land on the same path, and a PR body keeps its headings and length.
# A regression here shows up as a second file, a rewritten history or a PR
# whose shape depends on the session that wrote it.

TEST_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly TEST_DIR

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

status_of() {
  local status=0
  "$@" > "${WORK}/stdout" 2> "${WORK}/stderr" || status=$?
  printf '%s' "${status}"
}

# --- log.sh ------------------------------------------------------------------

log="${WORK}/nested/dir/decisions.tsv"
bash "${TEST_DIR}/log.sh" "${log}" frame 'counted the work' 'size first' 'commit 3a9f1c2' 'open'
check 'the first row creates the directory and writes the header once' \
  $'ts\tphase\tdecision\twhy\tevidence\tresult' "$(head -n 1 "${log}")"
check 'a row has six tab-separated cells' '6' "$(tail -n 1 "${log}" | awk -F '\t' '{ print NF }')"
check 'ts is an ISO 8601 UTC timestamp' \
  '1' "$(tail -n 1 "${log}" | cut -f 1 | grep -cE '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$')"

before="$(cat "${log}")"
bash "${TEST_DIR}/log.sh" "${log}" widget $'two\tcells\nand a line' 'why' 'evidence' 'reverted'
check 'a second row leaves every earlier byte in place' "${before}" "$(head -n 2 "${log}")"
check 'the header is not written a second time' '1' "$(grep -c '^ts	phase' "${log}")"
check 'tabs and newlines inside a cell become spaces' \
  'two cells and a line' "$(tail -n 1 "${log}" | cut -f 3)"
check 'the log has one line per row plus the header' '3' "$(awk 'END { print NR }' "${log}")"

bash "${TEST_DIR}/log.sh" "${log}" audit '=cmd()' '+1' '-x' '@y'
check 'a cell a spreadsheet would run as a formula gets a leading quote' \
  "'=cmd()	'+1	'-x	'@y" "$(tail -n 1 "${log}" | cut -f 3-6)"

bash "${TEST_DIR}/log.sh" "${log}" audit $'\t=cmd()' '"=cmd()"' ' "+1' 'a = b'
check 'a formula behind leading spaces or a double quote is quoted too, and plain text is not' \
  "' =cmd()	'\"=cmd()\"	' \"+1	a = b" "$(tail -n 1 "${log}" | cut -f 3-6)"

check 'five arguments are refused' '1' "$(status_of bash "${TEST_DIR}/log.sh" "${log}" a b c d)"
check 'a refused call writes nothing' '5' "$(awk 'END { print NR }' "${log}")"

# --- run-paths.sh ------------------------------------------------------------

repo="${WORK}/repo"
git init -q -b main "${repo}"
git -C "${repo}" -c user.name=t -c user.email=t@example.test commit -q --allow-empty -m init
git -C "${repo}" remote add origin git@github.com:acme-corp/duration-kit.git
git -C "${repo}" checkout -q -b feature/add-thing

paths() {
  (cd "${repo}" && XDG_STATE_HOME="${WORK}/state" CLAUDE_CONFIG_DIR="${WORK}/claude" \
    CLAUDE_CODE_SESSION_ID="${SESSION:-}" bash "${TEST_DIR}/run-paths.sh" "$@")
}

check 'the note is named by owner, repository and branch, with / turned into -' \
  "${WORK}/state/base-mode/runs/acme-corp-duration-kit-feature-add-thing.md" "$(paths note)"
check 'the log sits beside the note under the same name' \
  "${WORK}/state/base-mode/runs/acme-corp-duration-kit-feature-add-thing.tsv" "$(paths log)"
check 'asking twice prints the same path' "$(paths note)" "$(paths note)"
check 'asking for a path creates nothing' 'no' "$([[ -e "${WORK}/state" ]] && echo yes || echo no)"

git -C "${repo}" remote set-url origin https://github.com/kkhys/claude-code-marketplace
check 'an https origin without .git gives the same shape' \
  "${WORK}/state/base-mode/runs/kkhys-claude-code-marketplace-feature-add-thing.md" "$(paths note)"

git -C "${repo}" worktree add -q "${WORK}/tree" -b fix/other 2> /dev/null
check 'a worktree shares the repository part and differs by branch' \
  "${WORK}/state/base-mode/runs/kkhys-claude-code-marketplace-fix-other.md" \
  "$(cd "${WORK}/tree" && XDG_STATE_HOME="${WORK}/state" bash "${TEST_DIR}/run-paths.sh" note)"

git -C "${repo}" remote remove origin
check 'without origin the directory name stands in for the repository' \
  "${WORK}/state/base-mode/runs/repo-feature-add-thing.md" "$(paths note)"

git -C "${repo}" checkout -q --detach
check 'a detached HEAD has no note' '1' "$(status_of paths note)"
check 'outside a repository there is no note' \
  '1' "$(cd "${WORK}" && status_of env XDG_STATE_HOME="${WORK}/state" bash "${TEST_DIR}/run-paths.sh" note)"
check 'an unknown name is refused' '1' "$(status_of paths notes)"

mkdir -p "${WORK}/claude/projects/-Users-me-proj" "${WORK}/claude/projects/-Users-me-other"
: > "${WORK}/claude/projects/-Users-me-proj/abc-123.jsonl"
: > "${WORK}/claude/projects/-Users-me-other/zzz-999.jsonl"
check 'the transcript is the file named by this session id' \
  "${WORK}/claude/projects/-Users-me-proj/abc-123.jsonl" "$(SESSION=abc-123 paths transcript)"
check 'a session without a file has no transcript' '1' "$(SESSION=nope status_of paths transcript)"
check 'no session id, no transcript' '1' "$(SESSION='' status_of paths transcript)"
check 'a session id cannot widen the glob' '1' "$(SESSION='*' status_of paths transcript)"

# --- check-pr-body.sh --------------------------------------------------------

body() {
  cat > "${WORK}/body.md"
  status_of bash "${TEST_DIR}/check-pr-body.sh" "${WORK}/body.md"
}

check 'the six headings in order pass' '0' "$(body <<'BODY'
## Why

依頼の目的。

## What changed

- a

## Scope

## Tradeoffs

## Blast Radius

## Verification

```
$ make test
## not a heading, inside a fence
```
BODY
)"
check 'dropped headings still pass' '0' "$(body <<'BODY'
## Why

x

## Verification

y
BODY
)"
check 'a heading outside the list fails' '1' "$(body <<'BODY'
## Why

## Summary
BODY
)"
check 'the failure names the heading' '1' "$(grep -c 'not in the fixed list: ## Summary' "${WORK}/stderr")"
check 'a heading with other capitals fails' '1' "$(body <<'BODY'
## Why

## What Changed
BODY
)"
check 'headings out of order fail' '1' "$(body <<'BODY'
## Verification

## Why
BODY
)"
check 'a repeated heading fails' '1' "$(body <<'BODY'
## Why

## Why
BODY
)"
check 'a body without any heading fails' '1' "$(body <<< 'just text')"
check '40 lines pass' '0' "$({ echo '## Why'; yes x | head -n 39; } | body)"
check '41 lines fail' '1' "$({ echo '## Why'; yes x | head -n 40; } | body)"
check 'a missing file is a usage error' \
  '1' "$(status_of bash "${TEST_DIR}/check-pr-body.sh" "${WORK}/absent.md")"

echo
echo "${pass_count} passed, ${fail_count} failed"
[[ "${fail_count}" -eq 0 ]]
