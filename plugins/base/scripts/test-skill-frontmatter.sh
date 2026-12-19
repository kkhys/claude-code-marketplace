#!/usr/bin/env bash
set -euo pipefail

# Offline tests for the frontmatter of every skill and agent, and for the
# SessionStart hook's entry.
#
# The user never types a skill's name, so a description is the only thing that
# fires a skill, and a wrong key fails without any error: a skill with
# disable-model-invocation can no longer be called or preloaded, a model named
# in a skill is ignored when Claude calls it, an agent field a plugin does not
# support is dropped at load.

TEST_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly TEST_DIR
readonly PLUGIN_DIR="${TEST_DIR}/.."
readonly SKILLS_DIR="${PLUGIN_DIR}/skills"
readonly MANIFEST="${PLUGIN_DIR}/.claude-plugin/plugin.json"
readonly HOOKS_JSON="${PLUGIN_DIR}/hooks/hooks.json"
# Claude Code cuts description + when_to_use at this many characters.
readonly MAX_DESCRIPTION_CHARS=1536
# Names Claude Code already uses for its own skills and commands.
readonly BUILTIN_NAMES='code-review review run simplify security-review verify init loop ship steward'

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

# Prints the frontmatter of a markdown file, without the two --- lines.
frontmatter() {
  awk 'NR == 1 && /^---$/ { on = 1; next } on && /^---$/ { exit } on' "$1"
}

# Prints a scalar key of a frontmatter on one line, folded (>-) values joined.
scalar() {
  awk -v key="$2" '
    found && /^  / { sub(/^ +/, ""); value = value (value == "" ? "" : " ") $0; next }
    found { exit }
    index($0, key ":") == 1 {
      found = 1
      value = substr($0, length(key) + 2)
      sub(/^ +/, "", value)
      if (value == ">-" || value == ">" || value == "|") value = ""
    }
    END { print value }
  ' <<< "$1"
}

# Prints the items of a YAML list key of a frontmatter, one per line.
list() {
  awk -v key="$2" '
    found && /^  - / { sub(/^  - /, ""); print; next }
    found { exit }
    $0 == key ":" { found = 1 }
  ' <<< "$1"
}

utf16_length() {
  python3 -c 'import sys; print(len(sys.stdin.buffer.read().decode("utf-8").rstrip("\n").encode("utf-16-le")) // 2)'
}

skill_count=0
for file in "${SKILLS_DIR}"/*/SKILL.md; do
  skill_count=$((skill_count + 1))
  dir="$(basename "$(dirname "${file}")")"
  front="$(frontmatter "${file}")"
  name="$(scalar "${front}" name)"

  check "${dir}: the name is the directory" "${dir}" "${name}"
  check "${dir}: the name is one or two lowercase words" \
    'yes' "$([[ "${name}" =~ ^[a-z]+(-[a-z]+)?$ ]] && echo yes || echo no)"
  check "${dir}: the name does not open with an -ing word" \
    'no' "$([[ "${name%%-*}" == *ing ]] && echo yes || echo no)"
  check "${dir}: the name is not one Claude Code uses" \
    'no' "$(grep -qw -- "${name}" <<< "${BUILTIN_NAMES}" && echo yes || echo no)"
  check "${dir}: a description is there" \
    'yes' "$([[ -n "$(scalar "${front}" description)" ]] && echo yes || echo no)"

  chars="$(printf '%s%s' "$(scalar "${front}" description)" "$(scalar "${front}" when_to_use)" | utf16_length)"
  check "${dir}: description and when_to_use fit ${MAX_DESCRIPTION_CHARS} characters (is ${chars})" \
    'yes' "$( ((chars <= MAX_DESCRIPTION_CHARS)) && echo yes || echo no)"

  # A model in a skill works only when the user types /name; a role that needs
  # its own model is an agent.
  check "${dir}: no model, effort, fork or user-invocable key" \
    '' "$(grep -E '^(model|effort|context|agent|background|user-invocable):' <<< "${front}" || true)"
  check "${dir}: allowed-tools pre-approves no unrestricted Bash" \
    '' "$(list "${front}" allowed-tools | grep -E '^Bash(\(\*\))?$' || true)"

  # The hook loads mode; any other skill with the key could be neither called
  # by the entry skill's table nor preloaded by an agent.
  expected_key="$([[ "${dir}" == 'mode' ]] && echo 1 || echo 0)"
  check "${dir}: disable-model-invocation is set on mode alone" \
    "${expected_key}" "$(grep -c '^disable-model-invocation: true$' <<< "${front}" || true)"
done
check 'there are skills to check' 'yes' "$( ((skill_count >= 5)) && echo yes || echo no)"

agent_count=0
while read -r path; do
  agent_count=$((agent_count + 1))
  file="${PLUGIN_DIR}/${path#./}"
  front="$(frontmatter "${file}")"
  name="$(scalar "${front}" name)"

  check "${name}: the agent has a turn limit" \
    '1' "$(grep -cE '^maxTurns: [0-9]+$' <<< "${front}" || true)"
  check "${name}: the agent lists its tools" \
    'yes' "$([[ -n "$(list "${front}" tools)" ]] && echo yes || echo no)"
  check "${name}: no key a plugin agent does not support" \
    '' "$(grep -E '^(hooks|mcpServers|permissionMode):' <<< "${front}" || true)"

  expected_model="$([[ "${name}" == 'verifier' ]] && echo 2 || echo 0)"
  check "${name}: only the verifier names a model and an effort" \
    "${expected_model}" "$(grep -cE '^(model|effort):' <<< "${front}" || true)"

  while read -r skill; do
    [[ -n "${skill}" ]] || continue
    check "${name}: the preloaded skill ${skill} exists and can be preloaded" \
      'yes 0' "$([[ -f "${SKILLS_DIR}/${skill}/SKILL.md" ]] && echo yes || echo no) $(grep -c '^disable-model-invocation: true$' "${SKILLS_DIR}/${skill}/SKILL.md" 2> /dev/null || true)"
  done <<< "$(list "${front}" skills)"
done < <(jq -r '.agents[]' "${MANIFEST}")
check 'there are agents to check' 'yes' "$( ((agent_count >= 3)) && echo yes || echo no)"

check 'the comment reviewer can read and edit, and has no shell' \
  'Edit Glob Grep Read' \
  "$(list "$(frontmatter "${SKILLS_DIR}/mode/agents/comment-reviewer.md")" tools | sort | tr '\n' ' ' | sed 's/ $//')"
check 'the QA recorder cannot ask the user or start an agent' \
  '' "$(list "$(frontmatter "${SKILLS_DIR}/pr-qa/agents/qa-recorder.md")" tools | grep -E '^(Agent|AskUserQuestion)$' || true)"

# Exec form: command and args, no shell. Ten seconds is the budget of a hook
# that runs at every session start.
check 'the SessionStart hook is a command in exec form with a 10 second timeout' \
  'command array 10' \
  "$(jq -r '.hooks.SessionStart[].hooks[] | "\(.type) \(.args | type) \(.timeout)"' "${HOOKS_JSON}")"

echo
echo "${pass_count} passed, ${fail_count} failed"
[[ "${fail_count}" -eq 0 ]]
