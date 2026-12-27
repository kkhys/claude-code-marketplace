#!/usr/bin/env bash

# What a single GraphQL read of a pull request leaves out: the pages after the
# first (checks, threads, comments, reviews), and whether the author of a comment can write to the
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

# pull_request_page_query <selection>: a query for one connection of a pull request.
pull_request_page_query() {
  # shellcheck disable=SC2016  # GraphQL variables, not shell ones
  printf 'query($owner: String!, $repo: String!, $number: Int!, $endCursor: String) {
    repository(owner: $owner, name: $repo) { pullRequest(number: $number) { %s } }
  }' "$1"
}

# complete_review_threads <response> <owner> <repo> <number>
complete_review_threads() {
  local response="$1" owner="$2" repo="$3" number="$4"
  local threads='.data.repository.pullRequest.reviewThreads'
  local fragment query long index id logins login permission permissions='{}'
  fragment="$(cat "${REVIEW_THREADS_LIB}/review-comment.graphql")"
  query="$(pull_request_page_query "$(cat "${REVIEW_THREADS_LIB}/review-threads.graphql")")"
  response="$(append_remaining_pages "${response}" "${threads}" "${threads}" "${query} ${fragment}" \
    -f owner="${owner}" -f repo="${repo}" -F number="${number}")" || return 1

  # The last comment decides whether a thread is answered, so a long thread is
  # read to its end as well.
  # shellcheck disable=SC2016  # GraphQL variables, not shell ones
  query='query($id: ID!, $endCursor: String) { node(id: $id) { ... on PullRequestReviewThread {
    comments(first: 100, after: $endCursor) { pageInfo { hasNextPage endCursor } nodes { ...reviewComment } }
  } } }'
  long="$(jq -r "${threads}.nodes // [] | to_entries[]
    | select(.value.isResolved == false and .value.comments.pageInfo.hasNextPage)
    | \"\(.key) \(.value.id)\"" <<< "${response}")" || return 1
  while read -r index id; do
    [[ -n "${id}" ]] || continue
    response="$(append_remaining_pages "${response}" "${threads}.nodes[${index}].comments" \
      '.data.node.comments' "${query} ${fragment}" -f id="${id}")" || return 1
  done <<< "${long}"

  logins="$(jq -r -L "${REVIEW_THREADS_LIB}" "include \"unresolved-threads\";
    ${threads} | logins_to_look_up[]" <<< "${response}")" || return 1
  while IFS= read -r login; do
    [[ -n "${login}" ]] || continue
    permission="$(collaborator_permission "${owner}" "${repo}" "${login}")" || return 1
    permissions="$(jq -c --arg login "${login}" --arg permission "${permission}" \
      '.[$login] = $permission' <<< "${permissions}")" || return 1
  done <<< "${logins}"
  jq -L "${REVIEW_THREADS_LIB}" --argjson permissions "${permissions}" "include \"unresolved-threads\";
    (${threads}.nodes // empty | .[].comments.nodes[])
      |= (.authorPermission = \$permissions[rest_login])" <<< "${response}"
}
