#!/usr/bin/env bash

# What a single GraphQL read of a pull request leaves out: the pages after the
# first 100 items, and whether the author of a comment can write to the
# repository. Shared by pr-watch.sh and read-unresolved-pr-comments.sh.
#
# Every function prints the completed response and returns 1 when a part cannot
# be read: a partial answer would pass for "nothing failed, nothing open".
#
# Sourced library: sets no shell options — callers own set -euo pipefail.

REVIEW_THREADS_LIB="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly REVIEW_THREADS_LIB

# append_remaining_pages <response> <connection> <connection in a page> <query> [gh api flags...]
# The connections are jq paths; the query pages on $endCursor.
append_remaining_pages() {
  local response="$1" connection="$2" page_connection="$3" query="$4" cursor pages
  shift 4
  cursor="$(jq -r "${connection} | select(.pageInfo.hasNextPage) | .pageInfo.endCursor" <<< "${response}")" \
    || return 1
  if [[ -z "${cursor}" ]]; then
    printf '%s\n' "${response}"
    return 0
  fi
  pages="$(gh api graphql --paginate --slurp "$@" -f endCursor="${cursor}" -f query="${query}")" || return 1
  printf '%s\n' "${response}" "${pages}" | jq -s "
    (.[1] | map(${page_connection}.nodes // error(\"a further page came back without data\")) | add) as \$rest
    | .[0] | ${connection}.nodes += \$rest"
}

# collaborator_permission <owner> <repo> <login>
# Prints admin, write, read, or none. Only an account that can write may read
# this; for any other the answer is unknown, which is not write access.
collaborator_permission() {
  local answer
  if answer="$(gh api "repos/$1/$2/collaborators/$3/permission" --jq '.permission' 2>&1)"; then
    printf '%s' "${answer}"
  elif [[ "${answer}" == *"Must have push access"* || "${answer}" == *"(HTTP 404)"* ]]; then
    printf 'none'
  else
    printf 'Error: could not read the permission of %s: %s\n' "$3" "${answer}" >&2
    return 1
  fi
}

# complete_review_threads <response> <owner> <repo> <number>
complete_review_threads() {
  local response="$1" owner="$2" repo="$3" number="$4" query logins login permission permissions='{}'
  local threads='.data.repository.pullRequest.reviewThreads'
  # shellcheck disable=SC2016  # GraphQL variables, not shell ones
  query='query($owner: String!, $repo: String!, $number: Int!, $endCursor: String) {
    repository(owner: $owner, name: $repo) { pullRequest(number: $number) {
      '"$(cat "${REVIEW_THREADS_LIB}/review-threads.graphql")"'
    } }
  }'
  response="$(append_remaining_pages "${response}" "${threads}" "${threads}" \
    "${query}" -f owner="${owner}" -f repo="${repo}" -F number="${number}")" || return 1

  logins="$(jq -r -L "${REVIEW_THREADS_LIB}" 'include "unresolved-threads";
    .data.repository.pullRequest.reviewThreads | logins_to_look_up[]' <<< "${response}")" || return 1
  while IFS= read -r login; do
    [[ -n "${login}" ]] || continue
    permission="$(collaborator_permission "${owner}" "${repo}" "${login}")" || return 1
    permissions="$(jq -c --arg login "${login}" --arg permission "${permission}" \
      '.[$login] = $permission' <<< "${permissions}")" || return 1
  done <<< "${logins}"
  jq -L "${REVIEW_THREADS_LIB}" --argjson permissions "${permissions}" 'include "unresolved-threads";
    (.data.repository.pullRequest.reviewThreads.nodes // empty | .[].comments.nodes[])
      |= (.authorPermission = $permissions[rest_login])' <<< "${response}"
}
