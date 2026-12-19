#!/usr/bin/env bash
set -euo pipefail

# Check a PR body written without a repository template: only the six
# headings of playbooks/opening-a-pr.md, in their order, each at most once,
# within 40 lines. The wording under a heading is the model's and varies from
# run to run; the headings and the length are what must not.
#
# Usage: check-pr-body.sh <file>
# Exit 0 when the body passes, 1 with one line per violation otherwise.

readonly MAX_LINES=40
readonly HEADINGS=('## Why' '## What changed' '## Scope' '## Tradeoffs' '## Blast Radius' '## Verification')

if [[ "$#" -ne 1 || ! -r "$1" ]]; then
  printf 'usage: check-pr-body.sh <file>\n' >&2
  exit 1
fi

problems=()
lines="$(awk 'END { print NR }' "$1")"
((lines <= MAX_LINES)) || problems+=("${lines} lines, the limit is ${MAX_LINES}")

last=-1
fence=""
while IFS= read -r line || [[ -n "${line}" ]]; do
  line="${line%$'\r'}"
  # A fence closes on the same character, at least as long as it opened.
  if [[ "${line}" =~ ^[[:space:]]{0,3}(\`{3,}|~{3,}) ]]; then
    marker="${BASH_REMATCH[1]}"
    if [[ -z "${fence}" ]]; then
      fence="${marker}"
    elif [[ "${marker:0:1}" == "${fence:0:1}" && "${#marker}" -ge "${#fence}" ]]; then
      fence=""
    fi
    continue
  fi
  [[ -z "${fence}" ]] || continue
  [[ "${line}" =~ ^#{1,6}[[:space:]] ]] || continue
  index=-1
  for i in "${!HEADINGS[@]}"; do
    [[ "${line}" == "${HEADINGS[i]}" ]] && index="${i}"
  done
  if ((index < 0)); then
    problems+=("heading not in the fixed list: ${line}")
  elif ((index <= last)); then
    problems+=("heading repeated or out of order: ${line}")
  else
    last="${index}"
  fi
done < "$1"
((last >= 0)) || problems+=("no heading from the fixed list (${HEADINGS[0]} … ${HEADINGS[5]})")

if ((${#problems[@]} > 0)); then
  printf 'check-pr-body.sh: %s\n' "${problems[@]}" >&2
  exit 1
fi
