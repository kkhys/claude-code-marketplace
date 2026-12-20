#!/usr/bin/env bash
set -euo pipefail

# Run one headless session (claude -p) on a plugin's working tree, sealed off
# from the user's own state, and say which head of the plugin it checked.
#
# Usage: headless-run.sh run --dir <directory> --out <directory> --prompt-file <file>
#                            [--plugin-dir <directory>] [--gh-handler <executable>] [--tool <name>]...
#                            [--timeout <seconds>] [-- <claude argument>...]
#        headless-run.sh status <out directory>...
#
# run starts the session in --dir with the prompt on stdin and writes into
# --out, which must be new or empty, outside the plugin, and in a directory
# that exists:
#   stream.jsonl  the session's stream-json output
#   stderr.log    its stderr
#   gh-calls.log  one line per gh call the session made, shell-quoted
#   summary       plugin=<its directory>, head=<SHA it was at, with -dirty when it
#                 had uncommitted changes>, ended=result|timeout|exited.
#                 result says the session answered, not that it succeeded:
#                 the event's subtype and is_error are in the stream
#   state/ tmp/   the session's XDG_STATE_HOME and TMPDIR, so its progress
#                 notes, reflect lines and watcher state never reach the
#                 user's, or another run's
#   bin/          the session's PATH with the system directories: the gh stub
#                 and links to bash, git, jq, python3 and each --tool. Nothing
#                 else the caller has installed is visible, the real gh and
#                 other agents' CLIs included. Hooks of the user's other
#                 plugins run under this PATH too: name what they need with
#                 --tool (node, for one)
# The gh stub records a call and fails. --gh-handler passes the call on to an
# executable that answers it: a fixture, or "$(command -v gh)" for the real gh.
# The plugin is the one this script lives in unless --plugin-dir names another
# (a variant, or the control checkout).
#
# A session never exits while a background command it started is alive, a PR
# watch for one. So run stops the session, its process group and every process
# still under it as soon as the result event is in the stream, or after
# --timeout. A process that left both the group and the tree is not found.
#
# status prints, like the last line of run, one line per out directory:
#   <current|stale> <ended> <head> <directory>   (tab-separated)
# A run is current only when the plugin is still at the head it recorded and
# has no uncommitted change, then or now. Exit 1 when any is stale.
#
# Exit: 0 the result event was seen, 1 usage or setup, 2 no result event.

readonly DEFAULT_TIMEOUT=3600
readonly SYSTEM_PATH='/usr/bin:/bin:/usr/sbin:/sbin'
readonly DEFAULT_TOOLS=(bash git jq python3)

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR

usage() {
  printf '%s\n' \
    'usage: headless-run.sh run --dir D --out D --prompt-file F [--plugin-dir D] [--gh-handler X] [--tool NAME]... [--timeout SECONDS] [-- CLAUDE_ARGUMENT...]' \
    '       headless-run.sh status OUT...' >&2
  exit 1
}

die() {
  printf 'headless-run.sh: %s\n' "$*" >&2
  exit 1
}

absolute() {
  (cd -- "$1" 2> /dev/null && pwd) || die "no directory at $1"
}

absolute_file() {
  printf '%s/%s' "$(absolute "$(dirname -- "$1")")" "$(basename -- "$1")"
}

# The event is the line whose top-level type is result. type is not its first
# key, and other events quote or nest the same words, so grep only narrows the
# lines and jq decides. fromjson? skips a last line that is still being written.
has_result() {
  grep '"type":"result"' "$1/stream.jsonl" 2> /dev/null \
    | jq -R -e 'fromjson? | select(.type == "result")' > /dev/null 2>&1
}

plugin_revision() {
  local dir="$1" sha changes
  sha="$(git -C "${dir}" rev-parse HEAD 2> /dev/null)" \
    || die "${dir} is not in a git repository; a run must be tied to a head"
  changes="$(git -C "${dir}" status --porcelain -- . 2>&1)" \
    || die "cannot read the state of ${dir}: ${changes}"
  [[ -z "${changes}" ]] || sha+='-dirty'
  printf '%s' "${sha}"
}

summary_value() {
  sed -n "s/^$2=//p" "$1/summary" 2> /dev/null | head -n 1
}

status_line() {
  local out="$1" plugin recorded ended state=stale
  plugin="$(summary_value "${out}" plugin)"
  recorded="$(summary_value "${out}" head)"
  ended="$(summary_value "${out}" ended)"
  if [[ -n "${ended}" && "${recorded}" != *-dirty && -d "${plugin}" \
    && "$(plugin_revision "${plugin}")" == "${recorded}" ]]; then
    state=current
  fi
  printf '%s\t%s\t%s\t%s\n' "${state}" "${ended:-unknown}" "${recorded:-unknown}" "${out}"
  [[ "${state}" == current ]]
}

descendants() {
  local child
  for child in $(pgrep -P "$1" 2> /dev/null || true); do
    descendants "${child}"
    printf '%s\n' "${child}"
  done
}

# The group reaches a process whose parent is gone, the tree one that was
# started in a group of its own.
stop_session() {
  local pid="$1" target targets=("-$1") waited=0
  while IFS= read -r target; do
    targets+=("${target}")
  done < <(descendants "${pid}")
  kill -TERM -- "${targets[@]}" 2> /dev/null || true
  while kill -0 "${pid}" 2> /dev/null && ((waited < 50)); do
    sleep 0.1
    waited=$((waited + 1))
  done
  kill -KILL -- "${targets[@]}" 2> /dev/null || true
}

run() {
  local dir="" out="" prompt="" plugin="${SCRIPT_DIR}/../../.." gh_target="" timeout="${DEFAULT_TIMEOUT}"
  local tools=("${DEFAULT_TOOLS[@]}") claude_args=()
  while (($# > 0)); do
    if [[ "$1" == -- ]]; then
      shift
      claude_args=("$@")
      break
    fi
    (($# >= 2)) || usage
    case "$1" in
      --dir) dir="$2" ;;
      --out) out="$2" ;;
      --prompt-file) prompt="$2" ;;
      --plugin-dir) plugin="$2" ;;
      --gh-handler) gh_target="$2" ;;
      --tool) tools+=("$2") ;;
      --timeout) timeout="$2" ;;
      *) usage ;;
    esac
    shift 2
  done
  [[ -n "${dir}" && -n "${out}" && -n "${prompt}" ]] || usage
  [[ "${timeout}" =~ ^[0-9]+$ ]] || die "--timeout takes seconds, got ${timeout}"
  timeout=$((10#${timeout}))
  [[ -r "${prompt}" ]] || die "cannot read the prompt file ${prompt}"
  prompt="$(absolute_file "${prompt}")"
  if [[ -n "${gh_target}" ]]; then
    [[ -x "${gh_target}" ]] || die "${gh_target} is not executable"
    gh_target="$(absolute_file "${gh_target}")"
  fi
  dir="$(absolute "${dir}")"
  plugin="$(absolute "${plugin}")"

  local claude head tool path links=()
  claude="$(command -v claude)" || die 'no claude on PATH'
  head="$(plugin_revision "${plugin}")"
  for tool in "${tools[@]}"; do
    [[ "${tool##*/}" != gh ]] || die 'gh is always the stub; pass the real one to --gh-handler'
    path="$(command -v "${tool}")" || die "no ${tool} on PATH"
    [[ "${path}" == /* ]] || die "${tool} is not a program on PATH"
    links+=("${path}")
  done
  out="$(absolute_file "${out}")"
  [[ "${out}/" != "${plugin}/"* ]] || die "${out} is inside the plugin; a run there makes the plugin dirty"

  mkdir -p "${out}"
  [[ -z "$(ls -A "${out}")" ]] || die "${out} is not empty; every run gets a directory of its own"
  mkdir "${out}/bin" "${out}/state" "${out}/tmp"
  : > "${out}/gh-calls.log"
  [[ -z "${gh_target}" ]] || printf '%s\n' "${gh_target}" > "${out}/gh-target"
  cat > "${out}/bin/gh" <<'EOF'
#!/bin/bash
run="$(cd -- "$(dirname -- "$0")/.." && pwd)"
line="$(printf '%q ' "$@")"
printf '%s\n' "${line% }" >> "${run}/gh-calls.log"
if [[ -r "${run}/gh-target" ]]; then
  exec "$(< "${run}/gh-target")" "$@"
fi
echo 'gh: not available in this run' >&2
exit 1
EOF
  chmod +x "${out}/bin/gh"
  for path in "${links[@]}"; do
    ln -sf "${path}" "${out}/bin/${path##*/}"
  done

  printf 'plugin=%s\nhead=%s\n' "${plugin}" "${head}" > "${out}/summary"

  local pid ended deadline=$((SECONDS + timeout))
  # Job control gives the session a process group of its own to stop.
  set -m
  (
    cd "${dir}"
    exec env PATH="${out}/bin:${SYSTEM_PATH}" XDG_STATE_HOME="${out}/state" TMPDIR="${out}/tmp" \
      "${claude}" -p --plugin-dir "${plugin}" --output-format stream-json --verbose \
      ${claude_args[@]+"${claude_args[@]}"} < "${prompt}" > "${out}/stream.jsonl" 2> "${out}/stderr.log"
  ) &
  pid=$!
  trap 'stop_session "${pid}"' EXIT
  set +m
  # Disowned so that the shell prints no job notice when the session is killed.
  disown "${pid}"

  while kill -0 "${pid}" 2> /dev/null && ! has_result "${out}" && ((SECONDS < deadline)); do
    sleep 0.5
  done
  if has_result "${out}"; then
    ended=result
  elif kill -0 "${pid}" 2> /dev/null; then
    ended=timeout
  else
    ended=exited
  fi
  stop_session "${pid}"
  trap - EXIT

  printf 'ended=%s\n' "${ended}" >> "${out}/summary"
  status_line "${out}" || true
  [[ "${ended}" == result ]] || exit 2
}

case "${1:-}" in
  run)
    shift
    run "$@"
    ;;
  status)
    shift
    (($# > 0)) || usage
    stale=0
    for out in "$@"; do
      status_line "${out}" || stale=1
    done
    exit "${stale}"
    ;;
  *) usage ;;
esac
