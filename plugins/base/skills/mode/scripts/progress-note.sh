#!/usr/bin/env bash
set -euo pipefail

# Overwrite the progress note of a repository and branch: the state a session
# needs after a compaction, a pause or a restart, kept outside the
# conversation.
#
# Usage: progress-note.sh [--branch <name>] [--request <text>]
#                         [--end full|draft|commit] [--stage <text>]
#                         [--done <text>] [--next <text>]
#                         [--added <text>] [--gotcha <text>]
#        progress-note.sh [--branch <name>] --clear
#
# The headings and their order are fixed here, so the note has one shape
# whatever the session writes into it. A section whose flag is left out keeps
# what the note already says, which makes a call at each stage boundary one
# short command. --request, --stage, --done and --next replace their section;
# --added and --gotcha add a line to theirs, once, because a second instruction
# or a second pitfall does not cancel the first. "PR と head" is read from git
# and gh on every call, never passed in: it is the part that goes stale.
#
# --end is where the request stops: full (the playbook runs to its end), draft
# (a draft PR is left as a draft) or commit (no PR). It is decided once, from
# the user's own words, and shipping.md reads it back instead of judging the
# wording of the request a second time; so the first --request must bring it,
# and another value replaces it only together with --added, the instruction
# that moved the end.
#
# The note belongs to a branch. --branch names it when the session is not on
# it: a PR reviewed or watched from the default branch, or a branch that was
# merged and left. The note is replaced through a temporary file, and a note
# longer than 22 lines is refused.

readonly MAX_LINES=22
readonly HEADINGS=('依頼' '終わる場所' '途中で足された指示' '今の段' '済んだことと証拠' '次の一手' 'PR と head' '落とし穴')
readonly EMPTY='なし'

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR

usage() {
  printf 'usage: progress-note.sh [--branch B] [--request T] [--end full|draft|commit] [--stage T] [--done T] [--next T] [--added T] [--gotcha T] | [--branch B] --clear\n' >&2
  exit 1
}

branch=""
clear=0
given=(0 0 0 0 0 0 0 0)
input=('' '' '' '' '' '' '' '')
while (($# > 0)); do
  case "$1" in
    --clear) clear=1; shift; continue ;;
    --branch)
      (($# >= 2)) || usage
      branch="$2"
      shift 2
      continue
      ;;
    --request) index=0 ;;
    --end)
      [[ "${2:-}" == full || "${2:-}" == draft || "${2:-}" == commit ]] || usage
      index=1
      ;;
    --added) index=2 ;;
    --stage) index=3 ;;
    --done) index=4 ;;
    --next) index=5 ;;
    --gotcha) index=7 ;;
    *) usage ;;
  esac
  (($# >= 2)) || usage
  # A line that starts with # would read back as a heading and cut the section.
  value="$2"
  [[ "${value}" != '#'* ]] || value="\\${value}"
  given[index]=1
  input[index]="${value//$'\n#'/$'\n\\#'}"
  shift 2
done

[[ -n "${branch}" ]] || branch="$(git branch --show-current)"
note="$(bash "${SCRIPT_DIR}/run-paths.sh" note "${branch}")"
readonly branch note

if ((clear)); then
  if [[ -e "${note}" ]]; then
    rm -f -- "${note}"
    printf 'removed %s\n' "${note}"
  else
    printf 'no note at %s\n' "${note}"
  fi
  exit 0
fi

section() {
  [[ -r "${note}" ]] || return 0
  awk -v heading="## $1" '
    $0 == heading { on = 1; next }
    /^## / { on = 0 }
    on { print }
  ' "${note}"
}

kept_end="$(section "${HEADINGS[1]}")"
if ((given[1] && given[2] == 0)) && [[ -n "${kept_end}" && "${kept_end}" != "${EMPTY}" && "${kept_end}" != "${input[1]}" ]]; then
  printf 'progress-note.sh: the note says the request ends at %s; --end %s replaces it only together with --added, the instruction of the user that moved the end. For a new request on this branch, remove the note with --clear first\n' \
    "${kept_end}" "${input[1]}" >&2
  exit 1
fi

values=()
for i in "${!HEADINGS[@]}"; do
  kept="$(section "${HEADINGS[i]}")"
  [[ "${kept}" != "${EMPTY}" ]] || kept=""
  if ((given[i] == 0)); then
    values+=("${kept}")
  elif ((i != 2 && i != 7)) || [[ -z "${kept}" ]]; then
    values+=("${input[i]}")
  elif [[ $'\n'"${kept}"$'\n' == *$'\n'"${input[i]}"$'\n'* ]]; then
    values+=("${kept}")
  else
    values+=("${kept}"$'\n'"${input[i]}")
  fi
done

if ((given[0])) && [[ -z "${values[1]}" ]]; then
  printf "progress-note.sh: the first --request needs --end full|draft|commit: full when the playbook runs to its end, draft when the request ends at a draft PR, commit when no PR is wanted. Take it from the user's own words, not from a question you asked\n" >&2
  exit 1
fi

head="$(git rev-parse --short --verify --quiet "${branch}" \
  || git rev-parse --short --verify --quiet "origin/${branch}" \
  || printf '%s' "${EMPTY}")"
# gh may be missing, logged out or offline; the note is still worth writing.
# A fork can open a PR from a branch of the same name; that one is not ours.
if url="$(gh pr list --head "${branch}" --state open --json url,isCrossRepository \
  --jq 'map(select(.isCrossRepository | not)) | .[0].url // empty' 2> /dev/null)"; then
  pr="${url:-${EMPTY}}"
else
  pr="確認できなかった"
fi
values[6]="PR: ${pr}、head: ${head}"

name="$(basename -- "${note}" .md)"
mkdir -p "${note%/*}"
tmp="$(mktemp "${note%/*}/.${name}.XXXXXX")"
trap 'rm -f -- "${tmp}"' EXIT

{
  printf '# %s %s\n' "$(bash "${SCRIPT_DIR}/run-paths.sh" repository)" "${branch}"
  for i in "${!HEADINGS[@]}"; do
    printf '## %s\n%s\n' "${HEADINGS[i]}" "${values[i]:-${EMPTY}}"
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
