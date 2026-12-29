# Shape a reviewThreads connection (see review-threads.graphql) into the
# unresolved-thread list every PR skill consumes. One definition keeps the
# PENDING-draft filter, the deleted-user fallback, and the trust and reply
# flags identical between the babysit watcher and
# read-unresolved-pr-comments.sh.
#
# jq module: load with `jq -L <lib dir> 'include "unresolved-threads"; ...'`.
# Null-tolerant: a partial GraphQL response yields [] rather than an error.

include "attribution";

# Review bots an agent may take requests from. A comment is otherwise followed
# only when its author can write to the repository: anyone can comment on a
# public PR, and a comment is a request to change code.
def trusted_bots: ["copilot", "copilot-pull-request-reviewer"];

# Of the associations only OWNER means write access. MEMBER is anyone in the organization
# and COLLABORATOR anyone invited, read-only roles included, so for those the
# permission itself counts: complete_review_threads in review-threads.sh reads
# it into authorPermission, and without that field they are not trusted.
def is_trusted:
  .authorAssociation == "OWNER"
  or (.authorPermission == "admin" or .authorPermission == "write")
  # The type too: a user can carry a name that looks like the bot's.
  or (.author.__typename == "Bot"
      and (((.author.login // "") | ascii_downcase | rtrimstr("[bot]")) as $login
           | trusted_bots | index($login) != null));

# An agent's reply opens with the marker (older replies) or with a Claude Code
# badge of a reply kind, which replaced it; an "(aside)" line may stand before
# the badge. A review comment carries a Claude Code badge too (needs fix,
# optional), and that is a finding, not an answer. review-format.py leaves the
# marker off a reply only when it opens with this same pattern.
# Yields the kind of the reply ("marker" for the older form), or null.
def agent_reply_kind:
  if startswith(marker) then "marker"
  else ([ split("\n")[] | select(test("^\\s*$") | not) ]
        | (if .[0] == "(aside)" then .[1] else .[0] end) // ""
        | (capture("^!\\[[^\\]]*\\]\\(https://img\\.shields\\.io/badge/Claude_Code-(?<kind>fixed|no_change|deferred|question)-").kind
           // null))
  end;

def is_agent_reply: agent_reply_kind != null;

# GraphQL drops the "[bot]" that REST needs; without it the lookup answers for
# the user who happens to have the bot's name.
def rest_login:
  (.author.login // "") + (if .author.__typename == "Bot" then "[bot]" else "" end);

# Comments attached to a PENDING review are not published yet; acting on them
# would leak an unsent draft review.
def is_published: (.pullRequestReview.state // "SUBMITTED") != "PENDING";

def logins_to_look_up:
  [ ((.nodes) // [])[]
    | select(.isResolved == false)
    | ((.comments.nodes) // [])[]
    | select(is_published)
    | select(.authorAssociation == "MEMBER" or .authorAssociation == "COLLABORATOR")
    | rest_login | select(. != "") ] | unique;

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
                    | select(is_published)
                    | {
                        author: (.author.login // "ghost"),
                        is_bot: (.author.__typename == "Bot"),
                        association: .authorAssociation,
                        trusted: is_trusted,
                        own: (.viewerDidAuthor == true),
                        body: .body,
                        url: .url,
                        created_at: .createdAt
                      } ]
      }
    | select((.comments | length) > 0)
    # The agent's reply is the last word until the reviewer writes again. The
    # marker or the badge alone is not enough: an outsider could type either to
    # hide a thread.
    # The viewer's own reply counts even where their permission is unreadable.
    # A reply answers something, so the comment that opens a thread never counts.
    | .replied = ((.comments | length) > 1
                  and (.comments[-1] | (.trusted or .own) and ((.body // "") | is_agent_reply)))
    # deferred and question leave the thread to the reviewer; only a caller
    # that knows the kind can tell which answered threads it may resolve.
    | .reply_kind = (if .replied then (.comments[-1].body | agent_reply_kind) else null end) ];
