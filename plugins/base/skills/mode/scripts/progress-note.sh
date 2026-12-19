#!/usr/bin/env bash
set -euo pipefail

# Overwrite the progress note of the current repository and branch: the state
# a session needs after a compaction, a pause or a restart, kept outside the
# conversation.
#
# Usage: progress-note.sh [--request <text>] [--added <text>] [--stage <text>]
#                         [--done <text>] [--next <text>] [--gotcha <text>]
#        progress-note.sh --clear
#
# The headings and their order are fixed here, so the note has one shape
# whatever the session writes into it. A section whose flag is left out keeps
# what the note already says, which makes a call at each stage boundary one
# short command. "PR と head" is read from git and gh on every call, never
# passed in: it is the part that goes stale. The note is replaced through a
# temporary file, and a note longer than 20 lines is refused.

readonly MAX_LINES=20
readonly HEADINGS=('依頼' '途中で足された指示' '今の段' '済んだことと証拠' '次の一手' 'PR と head' '落とし穴')

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR

usage() {
  printf 'usage: progress-note.sh [--request T] [--added T] [--stage T] [--done T] [--next T] [--gotcha T] | --clear\n' >&2
  exit 1
}

note="$(bash "${SCRIPT_DIR}/run-paths.sh" note)"
branch="$(git branch --show-current)"
readonly note branch

section() {
  [[ -r "${note}" ]] || return 0
  awk -v heading="## $1" '
    $0 == heading { on = 1; next }
    /^## / { on = 0 }
    on { print }
  ' "${note}"
}

values=()
for heading in "${HEADINGS[@]}"; do
  values+=("$(section "${heading}")")
done

clear=0
while (($# > 0)); do
  case "$1" in
    --clear) clear=1; shift; continue ;;
    --request) index=0 ;;
    --added) index=1 ;;
    --stage) index=2 ;;
    --done) index=3 ;;
    --next) index=4 ;;
    --gotcha) index=6 ;;
    *) usage ;;
  esac
  (($# >= 2)) || usage
  # A line that starts with # would read back as a heading and cut the section.
  value="$2"
  [[ "${value}" != '#'* ]] || value="\\${value}"
  values[index]="${value//$'\n#'/$'\n\\#'}"
  shift 2
done

if ((clear)); then
  rm -f -- "${note}"
  printf 'removed %s\n' "${note}"
  exit 0
fi

head="$(git rev-parse --short HEAD 2> /dev/null || printf 'なし')"
# gh may be missing, logged out or offline; the note is still worth writing.
# A fork can open a PR from a branch of the same name; that one is not ours.
if url="$(gh pr list --head "${branch}" --state open --json url,isCrossRepository \
  --jq 'map(select(.isCrossRepository | not)) | .[0].url // empty' 2> /dev/null)"; then
  pr="${url:-なし}"
else
  pr="確認できなかった"
fi
values[5]="PR: ${pr}、head: ${head}"

name="$(basename -- "${note}" .md)"
mkdir -p "${note%/*}"
tmp="$(mktemp "${note%/*}/.${name}.XXXXXX")"
trap 'rm -f -- "${tmp}"' EXIT

{
  printf '# %s %s\n' "$(bash "${SCRIPT_DIR}/run-paths.sh" repository)" "${branch}"
  for i in "${!HEADINGS[@]}"; do
    printf '## %s\n%s\n' "${HEADINGS[i]}" "${values[i]:-なし}"
  done
} > "${tmp}"

lines="$(awk 'END { print NR }' "${tmp}")"
if ((lines > MAX_LINES)); then
  printf 'progress-note.sh: %s lines, the limit is %s; shorten a section (point at a file instead of pasting it)\n' \
    "${lines}" "${MAX_LINES}" >&2
  exit 1
fi

mv -- "${tmp}" "${note}"
printf '%s\n' "${note}"
