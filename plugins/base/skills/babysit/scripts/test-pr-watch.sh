#!/usr/bin/env bash
set -euo pipefail

# Offline tests for pr-watch.sh: the snapshot.jq derivation layer (terminal
# state, the ready milestone, blockers, actions), state persistence, the gh
# version gate, and --wait against a gh stub (woken by an event, by the
# listener's timeout, and by the interval when events are not usable).
#
# The snapshot rules decide when babysitting stops, so a regression here either
# strands a watcher forever or hands a PR back as "mergeable" while it still has
# failing checks. State persistence guards the rerun and Copilot round budgets:
# if it silently resets, a broken CI loop runs unbounded. The --wait tests guard
# the watch itself: it must outlive a green PR and end on a merge or a close.

TEST_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly TEST_DIR

# Defines the functions without running main(), thanks to the source guard.
# shellcheck source=./pr-watch.sh disable=SC1091  # CI runs shellcheck without -x
. "${TEST_DIR}/pr-watch.sh"

pass_count=0
fail_count=0

base_pr() {
  cat <<'EOF'
{
  "number": 1,
  "url": "https://github.com/o/r/pull/1",
  "title": "[main] feat: add thing",
  "state": "OPEN",
  "isDraft": false,
  "mergeable": "MERGEABLE",
  "mergeStateStatus": "CLEAN",
  "reviewDecision": null,
  "baseRefName": "main",
  "headRefName": "feature/x",
  "headRefOid": "sha-new",
  "author": { "login": "kkhys" },
  "reviewRequests": { "nodes": [] },
  "reviews": { "nodes": [] },
  "reviewThreads": { "nodes": [] },
  "commits": {
    "nodes": [
      {
        "commit": {
          "oid": "sha-new",
          "statusCheckRollup": {
            "state": "SUCCESS",
            "contexts": {
              "nodes": [
                {
                  "__typename": "CheckRun",
                  "name": "Validate manifests",
                  "status": "COMPLETED",
                  "conclusion": "SUCCESS",
                  "detailsUrl": "https://example.test/1",
                  "checkSuite": {
                    "workflowRun": { "databaseId": 100, "workflow": { "name": "validate" } }
                  }
                }
              ]
            }
          }
        }
      }
    ]
  }
}
EOF
}

# Build a snapshot from a pullRequest fixture, optionally with prior state.
snapshot() {
  local pr_json="$1"
  local prior_json="${2:-}"
  local raw
  [[ -n "${prior_json}" ]] || prior_json='{}'
  raw="$(jq -n --argjson pr "${pr_json}" '{data: {repository: {pullRequest: $pr}}}')"
  jq \
    -L "${LIB_DIR}" \
    --argjson prior "${prior_json}" \
    --argjson local '{"current_branch":"feature/x","head_sha":"sha-new","dirty":false,"unpushed_commits":0}' \
    --arg now "2026-08-04T00:00:00Z" \
    --argjson now_epoch 1000000 \
    --argjson budget 3 \
    --argjson cap 5 \
    --argjson stall 900 \
    --argjson grace 120 \
    --from-file "${SNAPSHOT_JQ}" <<< "${raw}"
}

check() {
  local label="$1" expected="$2" actual="$3"
  if [[ "${expected}" == "${actual}" ]]; then
    printf 'ok   %s\n' "${label}"
    pass_count=$((pass_count + 1))
  else
    printf 'FAIL %s\n       expected: %s\n       actual:   %s\n' \
      "${label}" "${expected}" "${actual}" >&2
    fail_count=$((fail_count + 1))
  fi
}

# Assert on a jq expression evaluated against the snapshot.
expect() {
  local label="$1" pr_json="$2" filter="$3" expected="$4" prior_json="${5:-}"
  local actual
  actual="$(snapshot "${pr_json}" "${prior_json}" | jq -c "${filter}")"
  check "${label}" "${expected}" "${actual}"
}

failing_check() {
  cat <<'EOF'
{
  "__typename": "CheckRun",
  "name": "ShellCheck",
  "status": "COMPLETED",
  "conclusion": "FAILURE",
  "detailsUrl": "https://example.test/2",
  "checkSuite": { "workflowRun": { "databaseId": 100, "workflow": { "name": "validate" } } }
}
EOF
}

pending_check() {
  cat <<'EOF'
{
  "__typename": "CheckRun",
  "name": "Slow test",
  "status": "IN_PROGRESS",
  "conclusion": null,
  "detailsUrl": "https://example.test/3",
  "checkSuite": { "workflowRun": { "databaseId": 101, "workflow": { "name": "validate" } } }
}
EOF
}

copilot_thread() {
  local review_state="${1:-SUBMITTED}"
  jq -n --arg state "${review_state}" '{
    id: "THREAD_1",
    isResolved: false,
    isOutdated: false,
    path: "plugins/base/scripts/x.sh",
    line: 12,
    startLine: null,
    comments: {
      nodes: [
        {
          author: { login: "copilot-pull-request-reviewer", __typename: "Bot" },
          authorAssociation: "NONE",
          body: "Quote this variable.",
          url: "https://example.test/c1",
          createdAt: "2026-08-04T00:00:00Z",
          pullRequestReview: { state: $state }
        }
      ]
    }
  }'
}

BASE="$(base_pr)"
readonly BASE

# --- terminal state ----------------------------------------------------------

# Green is a milestone, not the end: the watch goes on until a merge or a close.
expect 'green + clean + MERGEABLE is ready, reported once, and not terminal' \
  "${BASE}" '[.terminal, .ready, .actions]' '[null,"mergeable",["report_ready"]]'

expect 'a ready state already reported for this SHA goes back to waiting' \
  "${BASE}" '[.ready, .actions]' '["mergeable",["wait"]]' '{"ready_sha":"sha-new"}'

expect 'becoming ready again on a new SHA is reported again' \
  "${BASE}" '.actions' '["report_ready"]' '{"ready_sha":"sha-old"}'

expect 'BLOCKED on approval alone still counts as mergeable' \
  "$(jq '.mergeStateStatus = "BLOCKED" | .reviewDecision = "REVIEW_REQUIRED"' <<< "${BASE}")" \
  '.ready' '"mergeable"'

# Regression: an event wakes the watcher seconds after a push, before any check
# has registered, and the empty head used to be reported as green.
expect 'a head whose checks have not registered yet is not ready' \
  "$(jq '.commits.nodes[0].commit.statusCheckRollup = null' <<< "${BASE}")" \
  '[.ci.total, .ci.is_green, .checks_settled, .ready, .actions]' '[0,true,false,null,["wait"]]' \
  '{"head_seen":{"sha":"sha-new","at":999990}}'

expect 'a PR with no checks configured is ready once the head has aged' \
  "$(jq '.commits.nodes[0].commit.statusCheckRollup = null' <<< "${BASE}")" \
  '[.ci.total, .checks_settled, .ready, .changed]' '[0,true,"mergeable",["checks_settled"]]' \
  "$(snapshot "$(jq '.commits.nodes[0].commit.statusCheckRollup = null' <<< "${BASE}")" \
    | jq -c '{fingerprint, head_seen: {sha: "sha-new", at: 999000}}')"

expect 'draft PR with nothing outstanding reaches its own ready state' \
  "$(jq '.isDraft = true | .mergeStateStatus = "DRAFT"' <<< "${BASE}")" \
  '[.terminal, .ready, .actions]' '[null,"draft_review_clean",["report_ready"]]'

expect 'UNKNOWN mergeability keeps the watcher polling' \
  "$(jq '.mergeable = "UNKNOWN" | .mergeStateStatus = "UNKNOWN"' <<< "${BASE}")" \
  '[.ready, .actions]' '[null,["wait"]]'

expect 'merged PR stops immediately' \
  "$(jq '.state = "MERGED"' <<< "${BASE}")" \
  '[.terminal, .ready, .actions]' '["merged",null,["stop_pr_merged"]]'

expect 'closed PR stops immediately' \
  "$(jq '.state = "CLOSED"' <<< "${BASE}")" \
  '[.terminal, .ready, .actions]' '["closed",null,["stop_pr_closed"]]'

# --- CI ----------------------------------------------------------------------

expect 'a terminal failure suggests diagnosis and a budgeted rerun' \
  "$(jq --argjson c "$(failing_check)" \
    '.commits.nodes[0].commit.statusCheckRollup.contexts.nodes += [$c]' <<< "${BASE}")" \
  '[.ci.failed, .ci.failed_run_ids, .terminal, .actions]' \
  '[1,[100],null,["diagnose_ci_failure","retry_failed_checks"]]'

expect 'a failure with checks still pending is diagnosed but not rerun' \
  "$(jq --argjson f "$(failing_check)" --argjson p "$(pending_check)" \
    '.commits.nodes[0].commit.statusCheckRollup.contexts.nodes += [$f, $p]' <<< "${BASE}")" \
  '.actions' '["diagnose_ci_failure"]'

expect 'an exhausted rerun budget becomes a blocker instead of another rerun' \
  "$(jq --argjson c "$(failing_check)" \
    '.commits.nodes[0].commit.statusCheckRollup.contexts.nodes += [$c]' <<< "${BASE}")" \
  '[.blockers, .actions]' '[["retry_budget_exhausted"],["diagnose_ci_failure"]]' \
  '{"retries":{"sha-new":3}}'

expect 'SKIPPED and NEUTRAL conclusions do not count as failures' \
  "$(jq '.commits.nodes[0].commit.statusCheckRollup.contexts.nodes[0].conclusion = "SKIPPED"' <<< "${BASE}")" \
  '[.ci.skipped, .ci.failed, .ci.is_green]' '[1,0,true]'

expect 'a failing legacy status context is bucketed as a failure' \
  "$(jq '.commits.nodes[0].commit.statusCheckRollup.contexts.nodes += [{"__typename":"StatusContext","context":"ci/legacy","state":"FAILURE","targetUrl":"https://example.test/4"}]' <<< "${BASE}")" \
  '[.ci.failed, .ci.failed_run_ids]' '[1,[]]'

# --- review threads ----------------------------------------------------------

expect 'an unresolved thread blocks the terminal and asks to be processed' \
  "$(jq --argjson t "$(copilot_thread)" '.reviewThreads.nodes += [$t]' <<< "${BASE}")" \
  '[.reviews.unresolved_thread_count, .ready, .actions]' \
  '[1,null,["process_review_comment"]]'

expect 'comments belonging to a PENDING review are not surfaced' \
  "$(jq --argjson t "$(copilot_thread PENDING)" '.reviewThreads.nodes += [$t]' <<< "${BASE}")" \
  '[.reviews.unresolved_thread_count, .ready]' '[0,"mergeable"]'

expect 'already-seen threads are excluded from new_thread_ids' \
  "$(jq --argjson t "$(copilot_thread)" '.reviewThreads.nodes += [$t]' <<< "${BASE}")" \
  '.new_thread_ids' '[]' '{"known_thread_ids":["THREAD_1"]}'

expect 'a resolved thread is ignored' \
  "$(jq --argjson t "$(copilot_thread)" '.reviewThreads.nodes += [($t | .isResolved = true)]' <<< "${BASE}")" \
  '[.reviews.unresolved_thread_count, .ready]' '[0,"mergeable"]'

# A replied thread is resolved, not answered again; the watcher reads the
# marker or the badge that took its place, and only from someone it trusts.
reply_thread() {
  jq --arg association "$1" --arg body "$2" '.comments.nodes += [{
    author: { login: "kkhys" }, authorAssociation: $association, body: $body,
    url: "https://example.test/c2", createdAt: "2026-08-04T00:05:00Z",
    pullRequestReview: { state: "SUBMITTED" }
  }]' <<< "$(copilot_thread)"
}
readonly FIXED_BADGE='![Claude Code fixed](https://img.shields.io/badge/Claude_Code-fixed-2ea44f?style=flat-square)'

expect 'a thread ending in a reply that opens with the Claude Code badge is replied' \
  "$(jq --argjson t "$(reply_thread OWNER "${FIXED_BADGE}"$'\n\n修正しました。')" '.reviewThreads.nodes += [$t]' <<< "${BASE}")" \
  '.reviews.threads[0].replied' 'true'

expect 'an aside line before the badge does not hide the reply' \
  "$(jq --argjson t "$(reply_thread OWNER $'(aside)\n\n'"${FIXED_BADGE}"$'\n\n修正しました。')" '.reviewThreads.nodes += [$t]' <<< "${BASE}")" \
  '.reviews.threads[0].replied' 'true'

expect 'the badge typed by someone without write access does not mark a thread replied' \
  "$(jq --argjson t "$(reply_thread NONE "${FIXED_BADGE}"$'\n\n修正しました。')" '.reviewThreads.nodes += [$t]' <<< "${BASE}")" \
  '.reviews.threads[0].replied' 'false'

# Regression: a partial GraphQL response (null pullRequest) used to crash the
# derivation with "Cannot iterate over null" and kill the watch loop.
expect 'a null pullRequest yields an empty snapshot instead of a jq crash' \
  'null' '[.pr.number, .reviews.unresolved_thread_count, .actions]' '[null,0,["wait"]]'

# --- Copilot review loop -----------------------------------------------------

expect 'a Copilot review on an older SHA triggers a re-request' \
  "$(jq '.reviews.nodes += [{"state":"COMMENTED","submittedAt":"2026-08-04T00:00:00Z","author":{"login":"copilot-pull-request-reviewer","__typename":"Bot"},"commit":{"oid":"sha-old"}}]' <<< "${BASE}")" \
  '[.copilot.participant, .copilot.reviewed_head_sha, .ready, .actions]' \
  '[true,false,null,["request_copilot_review"]]'
expect 'nothing blocks a request for a head Copilot has not reviewed' \
  "$(jq '.reviews.nodes += [{"state":"COMMENTED","submittedAt":"2026-08-04T00:00:00Z","author":{"login":"copilot-pull-request-reviewer","__typename":"Bot"},"commit":{"oid":"sha-old"}}]' <<< "${BASE}")" \
  '.copilot.request_blocked_by' 'null'

expect 'an in-flight Copilot request waits instead of re-requesting' \
  "$(jq '.reviewRequests.nodes += [{"requestedReviewer":{"__typename":"Bot","login":"copilot-pull-request-reviewer"}}]' <<< "${BASE}")" \
  '[.copilot.review_pending, .copilot.request_blocked_by, .ready, .actions]' '[true,"pending",null,["wait"]]'

expect 'a Copilot review on the head SHA with no comments closes the loop' \
  "$(jq '.reviews.nodes += [{"state":"COMMENTED","submittedAt":"2026-08-04T00:00:00Z","author":{"login":"copilot-pull-request-reviewer","__typename":"Bot"},"commit":{"oid":"sha-new"}}]' <<< "${BASE}")" \
  '[.copilot.reviewed_head_sha, .ready]' '[true,"mergeable"]'

expect 'the Copilot round cap becomes a blocker' \
  "$(jq '.reviews.nodes += [{"state":"COMMENTED","submittedAt":"2026-08-04T00:00:00Z","author":{"login":"copilot-pull-request-reviewer","__typename":"Bot"},"commit":{"oid":"sha-old"}}]' <<< "${BASE}")" \
  '[.blockers, .actions, .copilot.request_blocked_by]' '[["copilot_round_cap"],["wait"],"cap"]' \
  '{"copilot_rounds":5}'

# A request that never yields a review changes nothing, so the watcher has
# nothing to detect and would poll until the user gave up.
expect 'a Copilot request that produced no review becomes a blocker' \
  "$(jq '.reviewRequests.nodes += [{"requestedReviewer":{"__typename":"Bot","login":"copilot-pull-request-reviewer"}}]' <<< "${BASE}")" \
  '[.copilot.request_age_seconds, .blockers]' '[1000,["copilot_review_stalled"]]' \
  '{"copilot_requested_at":999000}'

expect 'a request still inside the stall window is not a blocker' \
  "$(jq '.reviewRequests.nodes += [{"requestedReviewer":{"__typename":"Bot","login":"copilot-pull-request-reviewer"}}]' <<< "${BASE}")" \
  '[.copilot.request_age_seconds, .blockers, .actions]' '[300,[],["wait"]]' \
  '{"copilot_requested_at":999700}'

expect 'a state file predating the timestamp field never false-positives' \
  "$(jq '.reviewRequests.nodes += [{"requestedReviewer":{"__typename":"Bot","login":"copilot-pull-request-reviewer"}}]' <<< "${BASE}")" \
  '[.copilot.request_age_seconds, .blockers]' '[null,[]]' \
  '{"copilot_rounds":1}'

expect 'age is not reported once the review has landed' \
  "${BASE}" '.copilot.request_age_seconds' 'null' '{"copilot_requested_at":999000}'

expect 'Copilot threads are counted separately from other reviewers' \
  "$(jq --argjson t "$(copilot_thread)" '.reviewThreads.nodes += [$t] | .reviews.nodes += [{"state":"COMMENTED","submittedAt":"2026-08-04T00:00:00Z","author":{"login":"copilot-pull-request-reviewer","__typename":"Bot"},"commit":{"oid":"sha-new"}}]' <<< "${BASE}")" \
  '[.copilot.unresolved_thread_count, .copilot.unresolved_thread_ids]' '[1,["THREAD_1"]]'

# --- mergeability ------------------------------------------------------------

expect 'a conflicting PR is a blocker, not something to auto-resolve' \
  "$(jq '.mergeable = "CONFLICTING" | .mergeStateStatus = "DIRTY"' <<< "${BASE}")" \
  '[.blockers, .actions, .ready]' \
  '[["merge_conflict"],["resolve_merge_conflict"],null]'

expect 'a behind-base PR asks for a branch update' \
  "$(jq '.mergeStateStatus = "BEHIND"' <<< "${BASE}")" \
  '[.actions, .ready]' '[["update_branch"],null]'

# --- change detection --------------------------------------------------------

expect 'a fresh state file reports the initial snapshot' \
  "${BASE}" '.changed' '["initial"]'

FINGERPRINT="$(snapshot "${BASE}" | jq -c '{fingerprint}')"
readonly FINGERPRINT

# Regression: jq's `//` treats `false` as absent, which reported every boolean
# fingerprint field as changed on every poll and defeated the long-poll.
expect 'an unchanged snapshot reports no changes, including false booleans' \
  "${BASE}" '.changed' '[]' "${FINGERPRINT}"

expect 'a new head SHA is reported as changed' \
  "$(jq '.headRefOid = "sha-newer" | .commits.nodes[0].commit.oid = "sha-newer"' <<< "${BASE}")" \
  '.changed' '["head_sha"]' "${FINGERPRINT}"

expect 'a new review thread is reported as changed' \
  "$(jq --argjson t "$(copilot_thread)" '.reviewThreads.nodes += [$t]' <<< "${BASE}")" \
  '[.changed, .new_thread_ids]' '[["threads"],["THREAD_1"]]' "${FINGERPRINT}"

# --- payload size ------------------------------------------------------------

expect 'only pending check names are carried, not every check' \
  "$(jq --argjson p "$(pending_check)" \
    '.commits.nodes[0].commit.statusCheckRollup.contexts.nodes += [$p]' <<< "${BASE}")" \
  '[.ci.pending_checks, (.ci | has("checks"))]' '[["Slow test"],false]'

expect 'superseded reviews from the same author are dropped' \
  "$(jq '.reviews.nodes += [
      {"state":"COMMENTED","submittedAt":"2026-08-01T00:00:00Z","author":{"login":"alice"},"commit":{"oid":"sha-old"}},
      {"state":"APPROVED","submittedAt":"2026-08-02T00:00:00Z","author":{"login":"alice"},"commit":{"oid":"sha-new"}}
    ]' <<< "${BASE}")" \
  '[(.reviews.submitted | length), .reviews.submitted[0].state]' '[1,"APPROVED"]'

# --- Copilot identity --------------------------------------------------------

expect 'the Copilot coding agent is not mistaken for the review bot' \
  "$(jq '.reviews.nodes += [{"state":"COMMENTED","submittedAt":"2026-08-04T00:00:00Z","author":{"login":"copilot-swe-agent","__typename":"Bot"},"commit":{"oid":"sha-old"}}]' <<< "${BASE}")" \
  '[.copilot.participant, .ready]' '[false,"mergeable"]'

expect 'the bare "Copilot" login counts as the review bot' \
  "$(jq '.reviews.nodes += [{"state":"COMMENTED","submittedAt":"2026-08-04T00:00:00Z","author":{"login":"Copilot","__typename":"Bot"},"commit":{"oid":"sha-old"}}]' <<< "${BASE}")" \
  '[.copilot.participant, .actions]' '[true,["request_copilot_review"]]'

# Anyone can review a public PR, under a name that looks like the bot's.
expect 'a user named like the review bot does not stand in for its review' \
  "$(jq '.reviews.nodes += [
      {"state":"COMMENTED","submittedAt":"2026-08-04T00:00:00Z","author":{"login":"copilot-pull-request-reviewer","__typename":"Bot"},"commit":{"oid":"sha-old"}},
      {"state":"COMMENTED","submittedAt":"2026-08-04T01:00:00Z","author":{"login":"copilot-pull-request-reviewer1","__typename":"User"},"commit":{"oid":"sha-new"}}
    ]' <<< "${BASE}")" \
  '[.copilot.reviewed_head_sha, .ready, .actions]' '[false,null,["request_copilot_review"]]'

expect 'a thread or a request of a user named like the review bot is not Copilot' \
  "$(jq --argjson t "$(copilot_thread)" '
      ($t | .comments.nodes[0].author = {login: "copilot-pull-request-reviewer1", __typename: "User"}) as $t
      | .reviewThreads.nodes += [$t]
      | .reviewRequests.nodes += [{requestedReviewer: {__typename: "User", login: "copilot-pull-request-reviewer1"}}]' <<< "${BASE}")" \
  '[.copilot.participant, .copilot.review_pending, .copilot.unresolved_thread_count, .reviews.unresolved_thread_count, .reviews.requested_reviewers]' \
  '[false,false,0,1,["copilot-pull-request-reviewer1"]]'

expect 'the last Copilot review is the latest one, whatever the order of the answer' \
  "$(jq '.reviews.nodes += [
      {"state":"COMMENTED","submittedAt":"2026-08-05T00:00:00Z","author":{"login":"copilot-pull-request-reviewer","__typename":"Bot"},"commit":{"oid":"sha-new"}},
      {"state":"COMMENTED","submittedAt":"2026-08-04T00:00:00Z","author":{"login":"copilot-pull-request-reviewer","__typename":"Bot"},"commit":{"oid":"sha-old"}}
    ]' <<< "${BASE}")" \
  '.copilot.reviewed_head_sha' 'true'

# --- failed job log trimming -------------------------------------------------

# Shape taken from a real ShellCheck job failure: the useful lines sit above a
# long post-job cleanup section, and every line carries an ISO timestamp.
job_log_fixture() {
  cat <<'EOF'
2026-08-04T03:09:26.4891885Z      ^-----^ SC2086 (info): Double quote to prevent globbing.
2026-08-04T03:09:26.4933700Z ##[error]Process completed with exit code 1.
2026-08-04T03:09:26.5092425Z Node 20 is being deprecated.
2026-08-04T03:09:26.5094264Z Post job cleanup.
2026-08-04T03:09:26.6075121Z [command]/usr/bin/git version
2026-08-04T03:09:26.7409014Z Cleaning up orphan processes
EOF
}

# shellcheck disable=SC2034  # read by trim_job_log from the sourced script
log_lines=50
check 'timestamps and the post-job cleanup section are dropped' \
  '     ^-----^ SC2086 (info): Double quote to prevent globbing.
##[error]Process completed with exit code 1.
Node 20 is being deprecated.' \
  "$(job_log_fixture | trim_job_log)"

check 'the grouped form of the cleanup marker is also cut' \
  'boom' \
  "$(printf '2026-08-04T03:09:26.1Z boom\n2026-08-04T03:09:26.2Z ##[group]Post job cleanup\n2026-08-04T03:09:26.3Z noise\n' | trim_job_log)"

# shellcheck disable=SC2034  # read by trim_job_log from the sourced script
log_lines=2
check 'the tail limit still applies after trimming' \
  '##[error]Process completed with exit code 1.
Node 20 is being deprecated.' \
  "$(job_log_fixture | trim_job_log)"

# --- version gate ------------------------------------------------------------

check 'gh 2.96.0 satisfies the 2.88.0 Copilot requirement' \
  '1' "$(version_ge 2.96.0 2.88.0)"
check 'gh 2.87.9 does not satisfy it' \
  '0' "$(version_ge 2.87.9 2.88.0)"
check 'a shorter version string is padded, not rejected' \
  '1' "$(version_ge 2.88 2.88.0)"
check 'versions compare numerically, not lexically' \
  '1' "$(version_ge 10.0.0 9.9.9)"

# --- state persistence -------------------------------------------------------

STATE_TMP="$(mktemp)"
readonly STATE_TMP
trap 'rm -rf "${STATE_TMP}"' EXIT
# shellcheck disable=SC2034  # read by save_state from the sourced script
state_file="${STATE_TMP}"

# save_state reads $prior and $state_file as globals, mirroring the real run.
save_and_read() {
  local snapshot="$1" retry_delta="${2:-0}" copilot_delta="${3:-0}"
  save_state "${snapshot}" "${retry_delta}" "${copilot_delta}"
  cat "${STATE_TMP}"
}

SNAP_A="$(snapshot "$(jq --argjson t "$(copilot_thread)" '.reviewThreads.nodes += [$t]' <<< "${BASE}")")"
readonly SNAP_A

prior='{}'
prior="$(save_and_read "${SNAP_A}" 1 0)"
check 'the first rerun is recorded against the head SHA' \
  '{"sha-new":1}' "$(jq -c '.retries' <<< "${prior}")"

prior="$(save_and_read "${SNAP_A}" 1 1)"
check 'budget counters accumulate instead of overwriting' \
  '[{"sha-new":2},1]' "$(jq -c '[.retries, .copilot_rounds]' <<< "${prior}")"

# Regression guard: a plain --once must not look like a budget reset.
prior="$(save_and_read "${SNAP_A}")"
check 'a snapshot with no action preserves the counters' \
  '[{"sha-new":2},1]' "$(jq -c '[.retries, .copilot_rounds]' <<< "${prior}")"

check 'threads seen once stay known' \
  '["THREAD_1"]' "$(jq -c '.known_thread_ids' <<< "${prior}")"

# The stall blocker is only as good as this timestamp surviving plain polls.
check 'requesting a review stamps the request time' \
  'number' "$(jq -r '.copilot_requested_at | type' <<< "${prior}")"

REQUESTED_AT="$(jq -r '.copilot_requested_at' <<< "${prior}")"
readonly REQUESTED_AT
prior="$(save_and_read "${SNAP_A}")"
check 'a snapshot with no action preserves the request time' \
  "${REQUESTED_AT}" "$(jq -r '.copilot_requested_at' <<< "${prior}")"

SNAP_B="$(snapshot "$(jq '.headRefOid = "sha-2" | .commits.nodes[0].commit.oid = "sha-2"' <<< "${BASE}")")"
readonly SNAP_B
prior="$(save_and_read "${SNAP_B}" 1 0)"
SEEN_B="$(jq -c '.head_seen' <<< "${prior}")"
readonly SEEN_B
sleep 1
prior="$(save_and_read "${SNAP_B}")"
check 'a new head SHA starts its own rerun budget' \
  '{"sha-2":1,"sha-new":2}' "$(jq -cS '.retries' <<< "${prior}")"
check 'known threads survive a SHA change' \
  '["THREAD_1"]' "$(jq -c '.known_thread_ids' <<< "${prior}")"

check 'the time a head was first seen is kept across polls of the same SHA' \
  'true' "$(jq -c --argjson before "${SEEN_B}" '.head_seen == $before and .head_seen.sha == "sha-2"' <<< "${prior}")"

# report_ready fires once per arrival only if the SHA it fired for is kept.
check 'a ready snapshot records the SHA it was ready on' \
  '"sha-2"' "$(jq -c '.ready_sha' <<< "${prior}")"
prior="$(save_and_read "${SNAP_A}")"
check 'leaving the ready state clears it, so the next arrival is reported' \
  'null' "$(jq -c '.ready_sha' <<< "${prior}")"

# --- target resolution -------------------------------------------------------

# shellcheck disable=SC2034  # read by resolve_target from the sourced script
check 'a PR URL yields the resource URL that events subscribe to' \
  'https://github.com/o/r/pull/12' \
  "$(pr_arg='https://github.com/o/r/pull/12/files'; state_file=x; resolve_target; printf '%s' "${pr_url}")"

# shellcheck disable=SC2030,SC2031,SC2034  # read by resolve_target from the sourced script
check 'the state file lives under the state home, not in a shared temporary directory' \
  '/state/base-mode/babysit/o-r-12.json /home/u/.local/state/base-mode/babysit/o-r-12.json' \
  "$(pr_arg='https://github.com/o/r/pull/12'
     unset TMPDIR
     state_file=''; XDG_STATE_HOME=/state; resolve_target; printf '%s ' "${state_file}"
     state_file=''; unset XDG_STATE_HOME; HOME=/home/u; resolve_target; printf '%s' "${state_file}")"

# --- --wait ------------------------------------------------------------------

# gh stub: every snapshot read returns the next fixture (the last one repeats),
# and `gh event listen` exits at once with the code under test. Calls are
# logged, which is how the tests tell an event wake-up from a poll.
WAIT_DIR="$(mktemp -d)"
readonly WAIT_DIR
trap 'rm -rf "${STATE_TMP}" "${WAIT_DIR}"' EXIT
mkdir -p "${WAIT_DIR}/bin"
cat > "${WAIT_DIR}/bin/gh" <<'EOF'
#!/usr/bin/env bash
dir="${GH_STUB_DIR:?}"
printf '%s %s %s\n' "${1:-}" "${2:-}" "${3:-}" >> "${dir}/calls.log"
case "${1:-} ${2:-}" in
  "--version "*) printf 'gh version %s (2026-12-10)\n' "${GH_STUB_VERSION:-2.107.0}" ;;
  "repo view") printf 'o/r\n' ;;
  # gh 2.105+ follows a successful `pr view` with a hint for agents on stderr.
  "pr view")
    printf '12\n'
    printf 'hint: if you need to wait for this pull request, use gh event listen\n' >&2
    ;;
  # The pages after the first, in the shape of --paginate --slurp: an array of
  # whole responses.
  "api graphql")
    if [[ "$*" == *--paginate* ]]; then
      case "$*" in
        *statusCheckRollup*) pages=checks ;;
        *"reviews(first"*) pages=reviews ;;
        *"node(id"*) pages=comments ;;
        *) pages=threads ;;
      esac
      printf '%s\n' "$*" | tr '\n' ' ' >> "${dir}/page-calls.log"
      # A thread with a file of its own gets that one.
      for own in "${dir}"/pages-comments-*.json; do
        id="${own##*/pages-comments-}"
        [[ "$*" == *"id=${id%.json} "* ]] && cat "${own}" && exit 0
      done
      cat "${dir}/pages-${pages}.json" 2> /dev/null && exit 0
      printf 'gh: HTTP 502\n' >&2
      exit 1
    fi
    printf '%s\n' "$*" > "${dir}/query.log"
    n=$(($(cat "${dir}/reads" 2> /dev/null || printf '0') + 1))
    printf '%s' "${n}" > "${dir}/reads"
    fixture="${dir}/read-${n}.json"
    [[ -f "${fixture}" ]] || fixture="${dir}/read-last.json"
    if [[ "$(cat "${fixture}")" == "fail" ]]; then
      printf 'gh: connection reset\n' >&2
      exit 1
    fi
    cat "${fixture}"
    ;;
  "api repos/"*"/permission")
    case "$2" in
      */writer/*)
        printf '* Request to https://api.github.com\n' >&2
        printf 'write\n'
        ;;
      */boss/*) printf 'admin\n' ;;
      */helper/*) printf 'write\n' ;;
      */gone/*) printf 'gh: Not Found (HTTP 404)\n' >&2; exit 1 ;;
      */reader/*) printf 'read\n' ;;
      */helper\[bot\]/*) printf 'none\n' ;;
      */hidden/*) printf 'gh: Must have push access to view collaborator permission. (HTTP 403)\n' >&2; exit 1 ;;
      *) printf 'gh: Server Error (HTTP 500)\n' >&2; exit 1 ;;
    esac
    ;;
  # The Copilot review request that carries an effort; refused on demand.
  "api --method")
    printf '%s\n' "$*" >> "${dir}/effort-calls.log"
    if [[ "${GH_STUB_EFFORT_RC:-0}" != "0" ]]; then
      printf '{"message":"Review effort is not available","failure_reason":"INVALID_REVIEW_EFFORT"}\n'
      printf 'gh: Review effort is not available (HTTP 422)\n' >&2
      exit 1
    fi
    printf '{"node_id":"N","state":"PENDING"}\n'
    ;;
  "pr edit") ;;
  "event subscription")
    if [[ "$3" == "create" ]]; then
      printf '{"id":"sub_1","expiresAt":"2099-01-01T00:00:00.123456789Z"}\n'
    fi
    ;;
  "event listen")
    printf 'Listening for events.\n' >&2
    if [[ -n "${GH_STUB_LISTEN_SLEEP:-}" ]]; then
      printf '%s' "$$" > "${dir}/listener.pid"
      exec sleep "${GH_STUB_LISTEN_SLEEP}"
    fi
    exit "${GH_STUB_LISTEN_RC:-0}"
    ;;
  *) printf 'gh stub: unexpected call: %s\n' "$*" >&2; exit 64 ;;
esac
EOF
chmod +x "${WAIT_DIR}/bin/gh"
readonly STUB_PATH="${WAIT_DIR}/bin:${PATH}"

# Start from a state that has already seen (and reported) the green BASE, so
# the first read is "nothing changed" and the watcher has to wait.
wait_setup() {
  local i=0 pr_json
  rm -f "${WAIT_DIR}"/read-*.json "${WAIT_DIR}/reads" "${WAIT_DIR}/calls.log" "${WAIT_DIR}/page-calls.log"
  for pr_json in "$@"; do
    i=$((i + 1))
    if [[ "${pr_json}" == "fail" ]]; then
      printf 'fail' > "${WAIT_DIR}/read-${i}.json"
      continue
    fi
    jq -n --argjson pr "${pr_json}" '{data: {repository: {pullRequest: $pr}}}' \
      > "${WAIT_DIR}/read-${i}.json"
  done
  cp "${WAIT_DIR}/read-${i}.json" "${WAIT_DIR}/read-last.json"
  snapshot "${BASE}" | jq '{fingerprint, ready_sha: .pr.head_sha}' > "${WAIT_DIR}/state.json"
}

# Run --wait over the given snapshots; stdout and stderr land in WAIT_DIR. The
# subshell gives each run its own copy of the script's globals, with the pauses
# that only matter against the real API set to zero.
# shellcheck disable=SC2030,SC2034  # read by action_wait from the sourced script
run_wait() {
  wait_setup "$@"
  (
    PATH="${STUB_PATH}"
    export GH_STUB_DIR="${WAIT_DIR}"
    owner=o repo=r pr_number=1 pr_url='https://github.com/o/r/pull/1'
    state_file="${WAIT_DIR}/state.json"
    interval=0 settle_secs=0 attach_wait=2 timeout_secs="${WAIT_TIMEOUT:-30}"
    load_state
    action_wait
  ) > "${WAIT_DIR}/out.json" 2> "${WAIT_DIR}/err.txt"
}

calls() {
  grep -c "^$1" "${WAIT_DIR}/calls.log" 2> /dev/null || true
}

# shellcheck disable=SC2030,SC2031,SC2034  # read by resolve_target from the sourced script
check 'the current branch resolves to its PR despite the hint gh prints on stderr' \
  'https://github.com/o/r/pull/12' \
  "$(PATH="${STUB_PATH}"; export GH_STUB_DIR="${WAIT_DIR}"; pr_arg=auto; state_file=x
     resolve_target 2> /dev/null; printf '%s' "${pr_url}")"

NEW_SHA="$(jq '.headRefOid = "sha-newer" | .commits.nodes[0].commit.oid = "sha-newer"' <<< "${BASE}")"
readonly NEW_SHA

GH_STUB_LISTEN_RC=0 run_wait "${BASE}" "${NEW_SHA}"
check 'an event (exit 0) wakes the watcher, and the snapshot names the change' \
  '[["head_sha"],false]' "$(jq -c '[.changed, .timed_out]' "${WAIT_DIR}/out.json")"
check 'the watcher slept on a listener, not on the interval' \
  '2 listens, 2 reads, stderr: ' \
  "$(calls 'event listen') listens, $(cat "${WAIT_DIR}/reads") reads, stderr: $(cat "${WAIT_DIR}/err.txt")"
check 'the subscription is deleted on the way out' \
  '1 created, 1 deleted' \
  "$(calls 'event subscription create') created, $(calls 'event subscription delete') deleted"

# Plain PR comments send no event; the listener's timeout is what reads them.
GH_STUB_LISTEN_RC=8 run_wait "${BASE}" "${NEW_SHA}"
check 'the listener timeout (exit 8) also leads to a fresh snapshot' \
  '[["head_sha"],false], 2 listens, stderr: ' \
  "$(jq -c '[.changed, .timed_out]' "${WAIT_DIR}/out.json"), $(calls 'event listen') listens, stderr: $(cat "${WAIT_DIR}/err.txt")"

GH_STUB_LISTEN_RC=1 run_wait "${BASE}" "${BASE}" "${NEW_SHA}"
check 'a failed listener (exit 1) falls back to polling and the watch goes on' \
  '[["head_sha"],false], 1 listens, 3 reads' \
  "$(jq -c '[.changed, .timed_out]' "${WAIT_DIR}/out.json"), $(calls 'event listen') listens, $(cat "${WAIT_DIR}/reads") reads"
check 'the fallback is explained on stderr in exactly one line' \
  '1 polling every 0s instead of gh event listen: gh event listen exited 1' \
  "$(wc -l < "${WAIT_DIR}/err.txt" | tr -d ' ') $(sed -e 's/^pr-watch: //' -e 's/ (.*//' "${WAIT_DIR}/err.txt")"

GH_STUB_VERSION=2.104.0 run_wait "${BASE}" "${BASE}" "${NEW_SHA}"
check 'a gh without gh event polls from the start and never calls it' \
  '[["head_sha"],false], 0 event calls, 3 reads' \
  "$(jq -c '[.changed, .timed_out]' "${WAIT_DIR}/out.json"), $(calls 'event') event calls, $(cat "${WAIT_DIR}/reads") reads"
check 'the missing command is explained on stderr in exactly one line' \
  '1 polling every 0s instead of gh event listen: gh 2.104.0 has no gh event' \
  "$(wc -l < "${WAIT_DIR}/err.txt" | tr -d ' ') $(sed -e 's/^pr-watch: //' -e 's/ (.*//' "${WAIT_DIR}/err.txt")"

# The end of the watch. BASE is green and already reported: reads 1 and 2 give
# the watcher every reason the old rules had to stop.
run_wait "${BASE}" "${BASE}" "$(jq '.state = "MERGED"' <<< "${BASE}")"
check 'a green PR does not end the watch; the merge does, once a second read agrees' \
  '["merged",["stop_pr_merged"]], 4 reads' \
  "$(jq -c '[.terminal, .actions]' "${WAIT_DIR}/out.json"), $(cat "${WAIT_DIR}/reads") reads"

run_wait "${BASE}" "${BASE}" "$(jq '.state = "CLOSED"' <<< "${BASE}")"
check 'a close ends the watch' \
  '["closed",["stop_pr_closed"]], 3 reads' \
  "$(jq -c '[.terminal, .actions]' "${WAIT_DIR}/out.json"), $(cat "${WAIT_DIR}/reads") reads"

run_wait "${BASE}" "$(jq '.state = "MERGED"' <<< "${BASE}")" "${BASE}" "$(jq '.state = "CLOSED"' <<< "${BASE}")"
check 'a merge the second read does not confirm is not reported' \
  '["closed"], 4 reads' \
  "$(jq -c '[.terminal]' "${WAIT_DIR}/out.json"), $(cat "${WAIT_DIR}/reads") reads"

run_wait "${BASE}" fail fail "$(jq '.state = "MERGED"' <<< "${BASE}")"
check 'a read that fails twice in a row does not end the watch' \
  '["merged"], 5 reads' \
  "$(jq -c '[.terminal]' "${WAIT_DIR}/out.json"), $(cat "${WAIT_DIR}/reads") reads"

WAIT_RC=0
run_wait "${BASE}" fail || WAIT_RC=$?
check 'the third failed read in a row ends it with an error and no snapshot' \
  'exit 1, 4 reads, 0 bytes, 1 deleted' \
  "exit ${WAIT_RC}, $(cat "${WAIT_DIR}/reads") reads, $(wc -c < "${WAIT_DIR}/out.json" | tr -d ' ') bytes, $(calls 'event subscription delete') deleted"

WAIT_TIMEOUT=1 GH_STUB_LISTEN_RC=8 run_wait "${BASE}"
check 'no change before the deadline returns timed_out, still not terminal' \
  '[true,null,[]]' "$(jq -c '[.timed_out, .terminal, .changed]' "${WAIT_DIR}/out.json")"

# It runs the script itself: called from here, a function would lose set -e,
# and with it the exit code of a failed read.
run_once() {
  wait_setup "$1"
  PATH="${STUB_PATH}" GH_STUB_DIR="${WAIT_DIR}" bash "${TEST_DIR}/pr-watch.sh" \
    --pr 'https://github.com/o/r/pull/1' --once --state-file "${WAIT_DIR}/state.json" \
    > "${WAIT_DIR}/out.json" 2> "${WAIT_DIR}/err.txt"
}

readonly MORE='{"hasNextPage":true,"endCursor":"CURSOR_1"}'
MORE_CHECKS="$(jq --argjson more "${MORE}" \
  '.commits.nodes[0].commit.statusCheckRollup.contexts.pageInfo = $more' <<< "${BASE}")"
readonly MORE_CHECKS
MORE_THREADS="$(jq --argjson more "${MORE}" '.reviewThreads.pageInfo = $more' <<< "${BASE}")"
readonly MORE_THREADS

jq -n --argjson f "$(failing_check)" --argjson p "$(pending_check)" '[[$f], [$p]]
  | map({data: {repository: {object: {statusCheckRollup: {contexts: {nodes: .}}}}}})' \
  > "${WAIT_DIR}/pages-checks.json"
run_once "${MORE_CHECKS}"
check 'checks past the first page count: a failure there is not green' \
  '[3,1,1,false,null]' \
  "$(jq -c '[.ci.total, .ci.failed, .ci.pending, .ci.is_green, .ready]' "${WAIT_DIR}/out.json")"
check 'the further checks are read from the same commit, after the last cursor' \
  '1 1' \
  "$(grep -c 'oid=sha-new' "${WAIT_DIR}/page-calls.log") $(grep -c 'endCursor=CURSOR_1' "${WAIT_DIR}/page-calls.log")"

jq -n --argjson t "$(copilot_thread)" \
  '[{data: {repository: {pullRequest: {reviewThreads: {nodes: [$t]}}}}}]' \
  > "${WAIT_DIR}/pages-threads.json"
run_once "${MORE_THREADS}"
check 'an unresolved thread past the first page is reported' \
  '[1,null,["process_review_comment"]]' \
  "$(jq -c '[.reviews.unresolved_thread_count, .ready, .actions]' "${WAIT_DIR}/out.json")"

jq -n '[{data: {repository: {pullRequest: {reviews: {nodes: [
  {state: "COMMENTED", submittedAt: "2026-08-05T00:00:00Z",
   author: {login: "copilot-pull-request-reviewer", __typename: "Bot"}, commit: {oid: "sha-old"}}]}}}}}]' \
  > "${WAIT_DIR}/pages-reviews.json"
MORE_REVIEWS="$(jq --argjson more "${MORE}" '.reviews.pageInfo = $more' <<< "${BASE}")"
readonly MORE_REVIEWS
run_once "${MORE_REVIEWS}"
check 'a Copilot review past the first page still counts' \
  '[true,false,null]' \
  "$(jq -c '[.copilot.participant, .copilot.reviewed_head_sha, .ready]' "${WAIT_DIR}/out.json")"

jq -n '[{data: {node: {comments: {nodes: [
  {author: {login: "kkhys", __typename: "User"}, authorAssociation: "OWNER", body: "Still broken.",
   url: "u", createdAt: "2026-08-05T00:00:00Z", pullRequestReview: {state: "COMMENTED"}}]}}}}]' \
  > "${WAIT_DIR}/pages-comments.json"
MORE_COMMENTS="$(jq --argjson more "${MORE}" --argjson t "$(reply_thread OWNER "${FIXED_BADGE}"$'\n\n修正しました。')" \
  '.reviewThreads.nodes += [$t | .comments.pageInfo = $more]' <<< "${BASE}")"
readonly MORE_COMMENTS
run_once "${MORE_COMMENTS}"
check 'a comment past the first page of a thread reopens an answered one' \
  '[3,false]' "$(jq -c '.reviews.threads[0] | [(.comments | length), .replied]' "${WAIT_DIR}/out.json")"

for page in checks:"${MORE_CHECKS}" reviews:"${MORE_REVIEWS}" threads:"${MORE_THREADS}" comments:"${MORE_COMMENTS}"; do
  name="${page%%:*}"
  rm "${WAIT_DIR}/pages-${name}.json"
  ONCE_RC=0
  run_once "${page#*:}" || ONCE_RC=$?
  check "a failed read of the further ${name} fails the snapshot" \
    'exit 1, 0 bytes' "exit ${ONCE_RC}, $(wc -c < "${WAIT_DIR}/out.json" | tr -d ' ') bytes"

  printf '[{"data":{"repository":null,"node":null}}]' > "${WAIT_DIR}/pages-${name}.json"
  ONCE_RC=0
  run_once "${page#*:}" || ONCE_RC=$?
  check "a page of ${name} without data fails the snapshot too" \
    'exit 1, 0 bytes' "exit ${ONCE_RC}, $(wc -c < "${WAIT_DIR}/out.json" | tr -d ' ') bytes"
done

# The stub answers whatever is asked, so what the queries ask for is held here:
# without pageInfo or the cursor the first page would pass for the whole.
run_once "${BASE}"
check 'every connection asks whether there is more, and comments ask for the type of account' \
  '4 1 1' \
  "$(grep -c 'pageInfo { hasNextPage endCursor }' "${WAIT_DIR}/query.log") $(grep -c 'author { login __typename }$' <(sed -n '/^fragment reviewComment/,$p' "${WAIT_DIR}/query.log")) $(grep -c '^fragment reviewComment' "${WAIT_DIR}/query.log")"
for page in checks:"${MORE_CHECKS}" reviews:"${MORE_REVIEWS}" threads:"${MORE_THREADS}" comments:"${MORE_COMMENTS}"; do
  run_once "${page#*:}" || true
  # shellcheck disable=SC2016  # a GraphQL variable, not a shell one
  check "the further ${page%%:*} are asked for after the cursor" \
    '1' "$(grep -c 'after: $endCursor' "${WAIT_DIR}/page-calls.log")"
done

for id in T_A T_B; do
  jq -n --arg body "${id}" '[{data: {node: {comments: {nodes: [
    {author: {login: "kkhys", __typename: "User"}, authorAssociation: "OWNER", body: $body,
     url: "u", createdAt: "2026-08-05T00:00:00Z", pullRequestReview: {state: "COMMENTED"}}]}}}}]' \
    > "${WAIT_DIR}/pages-comments-${id}.json"
done
run_once "$(jq --argjson more "${MORE}" --argjson t "$(copilot_thread)" \
  '.reviewThreads.nodes = [($t | .id = "T_0"),
    ("T_A", "T_B" | . as $id | $t | .id = $id | .comments.pageInfo = $more)]' <<< "${BASE}")"
check 'each long thread gets its own further comments' \
  '[["T_0",1,"Quote this variable."],["T_A",2,"T_A"],["T_B",2,"T_B"]]' \
  "$(jq -c '[.reviews.threads[] | [.thread_id, (.comments | length), .comments[-1].body]]' "${WAIT_DIR}/out.json")"

# A pull request read to the end does not fit into an argument of jq.
wait_setup "${BASE}"
jq -n '"x" * 1200000' | jq --argjson pr "${BASE}" --argjson t "$(copilot_thread)" \
  '. as $body | {data: {repository: {pullRequest:
     ($pr | .reviewThreads.nodes = [$t | .comments.nodes[0].body = $body])}}}' > "${WAIT_DIR}/read-1.json"
cp "${WAIT_DIR}/read-1.json" "${WAIT_DIR}/read-last.json"
LARGE_RC=0
PATH="${STUB_PATH}" GH_STUB_DIR="${WAIT_DIR}" bash "${TEST_DIR}/pr-watch.sh" \
  --pr 'https://github.com/o/r/pull/1' --once --state-file "${WAIT_DIR}/state.json" \
  > "${WAIT_DIR}/out.json" 2> "${WAIT_DIR}/err.txt" || LARGE_RC=$?
check 'a response larger than an argument may be is read' \
  '0 1200000' "${LARGE_RC} $(jq '.reviews.threads[0].comments[0].body | length' "${WAIT_DIR}/out.json")"

thread_by() {
  jq --arg login "$1" --arg association "$2" --arg type "${3:-User}" \
    '.comments.nodes[0] |= (.author = {login: $login, __typename: $type} | .authorAssociation = $association)' \
    <<< "$(copilot_thread)"
}

trusted_by() {
  run_once "$(jq --argjson t "$(thread_by "$@")" '.reviewThreads.nodes += [$t]' <<< "${BASE}")" || return 1
  jq -c '.reviews.threads[0].comments[0].trusted' "${WAIT_DIR}/out.json"
}

# Regression: MEMBER says someone belongs to the organization and COLLABORATOR
# that they were invited, with whatever role; neither says they can write.
check 'a member or collaborator is trusted by the permission they hold' \
  'true true false false' \
  "$(trusted_by writer MEMBER) $(trusted_by writer COLLABORATOR) $(trusted_by reader MEMBER) $(trusted_by reader COLLABORATOR)"
check 'a bot is looked up as a bot, not as the user of the same name' \
  'false' "$(trusted_by helper COLLABORATOR Bot)"
check 'the review bot is trusted, a user with its name is not' \
  'true false' \
  "$(trusted_by copilot-pull-request-reviewer NONE Bot) $(trusted_by copilot-pull-request-reviewer NONE User)"
run_once "$(jq --argjson t "$(copilot_thread)" '.reviewThreads.nodes = [$t | .comments.nodes = [
    ("boss", "gone", "helper", "helper[bot]", "reader", "writer") as $login | $t.comments.nodes[0]
    | .authorAssociation = "MEMBER"
    | .author = {login: ($login | rtrimstr("[bot]")),
                 __typename: (if ($login | endswith("[bot]")) then "Bot" else "User" end)}]]' <<< "${BASE}")"
check 'every author of a thread is looked up, each by their own permission' \
  '[true,false,true,false,false,true]' \
  "$(jq -c '[.reviews.threads[0].comments[].trusted]' "${WAIT_DIR}/out.json")"
check 'a permission this account may not read is not write access' \
  'false' "$(trusted_by hidden MEMBER)"
check 'an unreadable permission is said on stderr' \
  '1' "$(trusted_by hidden MEMBER > /dev/null; grep -c 'hidden' "${WAIT_DIR}/err.txt")"

# Without push access one's own permission is unreadable too; the thread must
# still count as answered, or it is answered again at every wake-up.
OWN_REPLY="$(jq '.comments.nodes[-1] |= (.author.login = "hidden" | .viewerDidAuthor = true)' \
  <<< "$(reply_thread MEMBER "${FIXED_BADGE}"$'\n\n修正しました。')")"
readonly OWN_REPLY
run_once "$(jq --argjson t "${OWN_REPLY}" '.reviewThreads.nodes += [$t]' <<< "${BASE}")"
check 'the viewer'"'"'s own reply answers a thread without push access' \
  '[false,true,"fixed"]' \
  "$(jq -c '.reviews.threads[0] | [.comments[-1].trusted, .replied, .reply_kind]' "${WAIT_DIR}/out.json")"

check 'the owner needs no lookup, and an outsider gets none' \
  'true false 0' "$(trusted_by kkhys OWNER) $(trusted_by writer NONE) $(calls 'api repos')"
check 'a lookup that breaks fails the snapshot instead of passing for a refusal' \
  'failed' "$(trusted_by broken MEMBER || printf 'failed')"

# --- Copilot review request ---------------------------------------------------

# shellcheck disable=SC2030,SC2031,SC2034  # read by action_request_copilot_review from the sourced script
run_request() {
  wait_setup "${2:-${BASE}}"
  rm -f "${WAIT_DIR}/effort-calls.log"
  (
    PATH="${STUB_PATH}"
    export GH_STUB_DIR="${WAIT_DIR}"
    owner=o repo=r pr_number=1 pr_url='https://github.com/o/r/pull/1'
    state_file="${WAIT_DIR}/state.json"
    copilot_effort="${1:-}"
    load_state
    action_request_copilot_review
  ) > "${WAIT_DIR}/out.json" 2> "${WAIT_DIR}/err.txt"
}

run_request adaptive
check 'an effort goes to the review request endpoint, and the plain request is not sent' \
  'api --method POST repos/o/r/pulls/1/copilot-code-review -f review_effort=adaptive, 0 plain' \
  "$(cat "${WAIT_DIR}/effort-calls.log"), $(calls 'pr edit') plain"
check 'the request reports the effort it used and counts one round' \
  '["adaptive",1,1]' \
  "$(jq -c --slurpfile state "${WAIT_DIR}/state.json" '[.effort, .rounds_used, $state[0].copilot_rounds]' "${WAIT_DIR}/out.json")"

GH_STUB_EFFORT_RC=1 run_request adaptive
check 'a refused effort falls back to the plain request, which still counts one round' \
  '[null,1], 1 plain' "$(jq -c '[.effort, .rounds_used]' "${WAIT_DIR}/out.json"), $(calls 'pr edit') plain"
check 'the refusal is explained on stderr in exactly one line' \
  '1 Notice: Copilot review effort adaptive was refused (gh: Review effort is not available (HTTP 422)); requesting with the default effort.' \
  "$(wc -l < "${WAIT_DIR}/err.txt" | tr -d ' ') $(cat "${WAIT_DIR}/err.txt")"

run_request
check 'without an effort only the plain request is sent' \
  '[null,1], 1 plain, 0 with effort' \
  "$(jq -c '[.effort, .rounds_used]' "${WAIT_DIR}/out.json"), $(calls 'pr edit') plain, $(calls 'api --method') with effort"

run_request adaptive "$(jq '.reviewRequests.nodes += [{"requestedReviewer":{"__typename":"Bot","login":"copilot-pull-request-reviewer"}}]' <<< "${BASE}")"
check 'a request already in flight is not sent again and counts no round' \
  '["pending",0,null,0], 0 with effort, 0 plain' \
  "$(jq -c --slurpfile state "${WAIT_DIR}/state.json" '[.skipped, .rounds_used, .effort, ($state[0].copilot_rounds // 0)]' "${WAIT_DIR}/out.json"), $(calls 'api --method') with effort, $(calls 'pr edit') plain"

run_request adaptive "$(jq '.reviews.nodes += [{"state":"COMMENTED","submittedAt":"2026-08-04T00:00:00Z","author":{"login":"copilot-pull-request-reviewer","__typename":"Bot"},"commit":{"oid":"sha-new"}}]' <<< "${BASE}")"
check 'a head Copilot already reviewed is not requested again' \
  '["reviewed",0], 0 with effort, 0 plain' \
  "$(jq -c '[.skipped, .rounds_used]' "${WAIT_DIR}/out.json"), $(calls 'api --method') with effort, $(calls 'pr edit') plain"

run_request adaptive "$(jq '.reviews.nodes += [{"state":"COMMENTED","submittedAt":"2026-08-04T00:00:00Z","author":{"login":"copilot-pull-request-reviewer","__typename":"Bot"},"commit":{"oid":"sha-old"}}]' <<< "${BASE}")"
check 'a review of an older head still gets a request for the new one' \
  '[null,1], 1 with effort' \
  "$(jq -c '[.skipped, .rounds_used]' "${WAIT_DIR}/out.json"), $(calls 'api --method') with effort"

# Stopping the watch (TaskStop sends TERM) must not leave a listener or a
# subscription behind: each account has a limited number of them.
# This one runs the script itself, so the signal reaches its own traps.
wait_setup "${BASE}"
PATH="${STUB_PATH}" GH_STUB_DIR="${WAIT_DIR}" GH_STUB_LISTEN_SLEEP=30 \
  bash "${TEST_DIR}/pr-watch.sh" --pr 'https://github.com/o/r/pull/1' --wait \
  --state-file "${WAIT_DIR}/state.json" > "${WAIT_DIR}/out.json" 2> "${WAIT_DIR}/err.txt" &
WAIT_PID=$!
for _ in $(seq 1 100); do
  [[ -s "${WAIT_DIR}/listener.pid" && -s "${WAIT_DIR}/reads" ]] && break
  sleep 0.1
done
sleep 0.5
kill -TERM "${WAIT_PID}"
wait "${WAIT_PID}" || true
LISTENER_LEFT=0
if kill -0 "$(cat "${WAIT_DIR}/listener.pid")" 2> /dev/null; then
  LISTENER_LEFT=1
fi
check 'TERM while waiting deletes the subscription and stops the listener' \
  '1 deleted, 0 listeners left' \
  "$(calls 'event subscription delete') deleted, ${LISTENER_LEFT} listeners left"

printf '\n%s passed, %s failed\n' "${pass_count}" "${fail_count}"
[[ "${fail_count}" -eq 0 ]]
