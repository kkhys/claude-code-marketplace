#!/usr/bin/env bash
set -euo pipefail

# Post a PENDING review to a GitHub PR.
# Usage: post-pr-review.sh <payload.json>
#
# Payload: { body: string, attribution?: "badge",
#            comments: [{ path, line, body, side?, start_line?, start_side? }] }
# Review is always created in PENDING state (event field is intentionally omitted).
#
# The summary and every comment go through scripts/lib/review-format.py first:
# it adds the blank lines the format asks for and refuses the whole review when
# a text is too long or breaks a rule of the look, naming the text.
#
# The review summary and every comment are prefixed with an attribution marker
# (scripts/lib/attribution.jq) so the PR author can tell agent-authored feedback
# from a human reviewer's. It is applied here rather than left to the caller so
# it cannot be forgotten. With `attribution: "badge"` the badges name the agent
# instead, which only holds when the summary and every comment carry one;
# otherwise the marker is used as before.

readonly PAYLOAD_FILE="${1:?Usage: post-pr-review.sh <payload.json>}"

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
LIB_DIR="$(cd -- "${SCRIPT_DIR}/../../../scripts/lib" && pwd)"
readonly LIB_DIR

if [[ ! -f "${PAYLOAD_FILE}" ]]; then
  echo "Error: Payload file not found: ${PAYLOAD_FILE}" >&2
  exit 1
fi

if ! jq empty "${PAYLOAD_FILE}" 2>/dev/null; then
  echo "Error: Invalid JSON in payload file" >&2
  exit 1
fi

if [[ "$(jq '.comments | type' "${PAYLOAD_FILE}")" != '"array"' ]]; then
  echo "Error: Payload must contain a 'comments' array" >&2
  exit 1
fi

# Validate every comment before posting: GitHub rejects the whole review on a
# single malformed entry, and its API error does not say which one.
INVALID="$(jq '[.comments[]
  | select((.path | type) != "string" or .path == ""
           or (.line | type) != "number"
           or (.body | type) != "string" or .body == "")] | length' "${PAYLOAD_FILE}")"
readonly INVALID

if [[ "${INVALID}" -ne 0 ]]; then
  echo "Error: ${INVALID} of $(jq '.comments | length' "${PAYLOAD_FILE}") comments lack a non-empty path, numeric line, and non-empty body" >&2
  exit 1
fi

COMMENT_COUNT="$(jq '.comments | length' "${PAYLOAD_FILE}")"
readonly COMMENT_COUNT

if ! CHECKED="$(python3 "${LIB_DIR}/review-format.py" review "${PAYLOAD_FILE}")"; then
  echo "Error: the review breaks the review format (listed above); nothing was posted. Cut or fold the text and run again" >&2
  exit 1
fi
readonly CHECKED

BY_BADGE="$(jq '.attribution == "badge" and .badged' <<< "${CHECKED}")"
readonly BY_BADGE
if [[ "${BY_BADGE}" == "false" && "$(jq -r '.attribution // ""' <<< "${CHECKED}")" == "badge" ]]; then
  echo "Notice: attribution \"badge\" needs a badge in the summary and in every comment; the marker is used instead" >&2
fi

# shellcheck source=../../../scripts/lib/gh-context.sh disable=SC1091  # CI runs shellcheck without -x
source "${LIB_DIR}/gh-context.sh"
gh_context

# Build API request body (event omitted = PENDING)
# shellcheck disable=SC2016  # $commit_id and $by_badge are jq variables, not shell ones
REQUEST_BODY="$(jq -L "${LIB_DIR}" --arg commit_id "${HEAD_OID}" --argjson by_badge "${BY_BADGE}" '
include "attribution";
def signed: if $by_badge then . else attribute end;
{
  commit_id: $commit_id,
  body: (.body | signed),
  comments: [.comments[] | {
    path: .path,
    line: .line,
    side: (.side // "RIGHT"),
    body: (.body | signed)
  } + (if .start_line then {start_line: .start_line, start_side: (.start_side // "RIGHT")} else {} end)]
}' <<< "${CHECKED}")"
readonly REQUEST_BODY

# Create PENDING review via REST API.
# Assignment and declaration are kept separate so that a gh failure is not
# masked by readonly's own exit status. Only stdout is captured — gh's stderr
# (including its error message) passes through to the caller.
if ! RESPONSE="$(gh api \
  "repos/${OWNER}/${REPO}/pulls/${PR_NUMBER}/reviews" \
  --method POST \
  --input - <<< "${REQUEST_BODY}")"; then
  echo "Error: Failed to create review" >&2
  if [[ -n "${RESPONSE}" ]]; then
    echo "${RESPONSE}" >&2
  fi
  exit 1
fi
readonly RESPONSE

REVIEW_ID="$(echo "${RESPONSE}" | jq -r '.id')"
readonly REVIEW_ID

echo "PENDING review created successfully."
echo "  Review ID: ${REVIEW_ID}"
echo "  Comments: ${COMMENT_COUNT}"
echo "  PR: ${PR_URL}"
echo "  Commit: ${HEAD_OID:0:7}"
