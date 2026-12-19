# Shape a reviewThreads connection (see review-threads.graphql) into the
# unresolved-thread list every PR skill consumes. One definition keeps the
# PENDING-draft filter, the deleted-user fallback, and the trust and reply
# flags identical between the babysitting-pr watcher and
# read-unresolved-pr-comments.sh.
#
# jq module: load with `jq -L <lib dir> 'include "unresolved-threads"; ...'`.
# Null-tolerant: a partial GraphQL response yields [] rather than an error.

include "attribution";

# Review bots an agent may take requests from. A comment is otherwise followed
# only when its author can write to the repository: anyone can comment on a
# public PR, and a comment is a request to change code.
def trusted_bots: ["copilot", "copilot-pull-request-reviewer"];

def is_trusted:
  (.authorAssociation as $association
   | ["OWNER", "MEMBER", "COLLABORATOR"] | index($association) != null)
  or (((.author.login // "") | ascii_downcase | rtrimstr("[bot]")) as $login
      | trusted_bots | index($login) != null);

def unresolved_threads:
  [ ((.nodes) // [])[]
    | select(.isResolved == false)
    | {
        thread_id: .id,
        path: .path,
        line: .line,
        start_line: .startLine,
        is_outdated: .isOutdated,
        comments: [ ((.comments.nodes) // [])[]
                    # Comments attached to a PENDING review are not published
                    # yet; acting on them would leak an unsent draft review.
                    | select((.pullRequestReview.state // "SUBMITTED") != "PENDING")
                    | {
                        author: (.author.login // "ghost"),
                        association: .authorAssociation,
                        trusted: is_trusted,
                        body: .body,
                        url: .url,
                        created_at: .createdAt
                      } ]
      }
    | select((.comments | length) > 0)
    # The agent's reply is the last word until the reviewer writes again. The
    # marker alone is not enough: an outsider could type it to hide a thread.
    | .replied = (.comments[-1] | .trusted and ((.body // "") | startswith(marker))) ];
