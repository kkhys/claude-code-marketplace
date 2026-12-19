#!/usr/bin/env bash
set -euo pipefail

# Print the fixed path of one piece of a run's state, so the name is never
# composed by hand and a rerun, or a session after compaction, lands on the
# same file.
#
# Usage: run-paths.sh note [<branch>] | log [<branch>] | transcript | repository
#   note        progress note of the repository and branch (.md)
#   log         show-me-your-work decision log of the same run (.tsv)
#               <branch> names another branch than the current one: a PR
#               reviewed or watched from the default branch, a merged branch
#   transcript  this session's conversation history (.jsonl); exit 1 when the
#               session id is unknown or the file does not exist
#   repository  owner/repository of the origin remote, or the directory name
#
# note and log live under $XDG_STATE_HOME/base-mode/runs/ and are named
# <owner>-<repository>-<branch>-<checksum>; nothing is created here.

usage() {
  printf 'usage: run-paths.sh note [<branch>] | log [<branch>] | transcript | repository\n' >&2
  exit 1
}

[[ "$#" -eq 1 || ("$#" -eq 2 && ("$1" == note || "$1" == log)) ]] || usage

# Only the two matched segments are ever printed: a URL can carry credentials.
repository() {
  local url top
  url="$(git remote get-url origin 2> /dev/null || true)"
  while [[ "${url}" == */ ]]; do url="${url%/}"; done
  url="${url%.git}"
  if [[ "${url}" =~ [:/]([^/:@]+)/([^/:@]+)$ ]]; then
    printf '%s/%s' "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}"
    return 0
  fi
  top="$(git rev-parse --show-toplevel 2> /dev/null)" || {
    printf 'run-paths.sh: not inside a git repository\n' >&2
    return 1
  }
  basename -- "${top}"
}

run_name() {
  local repo branch
  repo="$(repository)" || return 1
  branch="${1:-$(git branch --show-current 2> /dev/null)}"
  [[ -n "${branch}" ]] || {
    printf 'run-paths.sh: no current branch (detached HEAD); name one as the second argument\n' >&2
    return 1
  }
  # The readable part is lossy: feat/x and feat-x, or two branches that differ
  # only in non-ASCII characters, would share a file. The checksum of the exact
  # names keeps them apart.
  printf '%s-%s' "${repo}" "${branch}" | tr -c 'A-Za-z0-9._-' '-'
  printf -- '-%s' "$(printf '%s %s' "${repo}" "${branch}" | cksum | cut -d ' ' -f 1)"
}

readonly RUNS_DIR="${XDG_STATE_HOME:-${HOME}/.local/state}/base-mode/runs"

case "$1" in
  note | log)
    # Assigned first: a failure inside $(...) in printf's arguments would be lost.
    name="$(run_name "${2:-}")"
    [[ "$1" == note ]] && extension=md || extension=tsv
    printf '%s/%s.%s\n' "${RUNS_DIR}" "${name}" "${extension}"
    ;;
  repository)
    name="$(repository)"
    printf '%s\n' "${name}"
    ;;
  transcript)
    # The file is named by the session id, so the glob matches this session
    # only and never opens another project's history.
    id="${CLAUDE_CODE_SESSION_ID:-}"
    [[ "${id}" =~ ^[A-Za-z0-9-]+$ ]] || { printf 'run-paths.sh: CLAUDE_CODE_SESSION_ID is not set\n' >&2; exit 1; }
    for file in "${CLAUDE_CONFIG_DIR:-${HOME}/.claude}"/projects/*/"${id}.jsonl"; do
      if [[ -f "${file}" ]]; then
        printf '%s\n' "${file}"
        exit 0
      fi
    done
    printf 'run-paths.sh: no transcript for session %s\n' "${id}" >&2
    exit 1
    ;;
  *) usage ;;
esac
