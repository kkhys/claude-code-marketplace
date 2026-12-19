#!/usr/bin/env bash

# Shared GitHub context resolution for the PR skill scripts.
#
# Source this file, then call gh_context to set OWNER, REPO, PR_NUMBER, PR_URL,
# and HEAD_OID for the current branch's open pull request. Centralized so every
# script fails with the same actionable message instead of gh's raw stderr.
#
# Sourced library: sets no shell options — callers own set -euo pipefail.

# shellcheck disable=SC2034  # the variables are this function's output, consumed by the sourcing script
gh_context() {
  local owner_repo pr_json
  # stderr stays out of the captured value: gh writes more than errors there
  # (upgrade notices, and from 2.105 a hint for agents after a successful
  # `gh pr view`). A failed call is repeated only to quote its reason.
  if ! owner_repo="$(gh repo view --json nameWithOwner --jq '.nameWithOwner' 2> /dev/null)"; then
    echo "Error: not inside a GitHub repository ($(gh repo view --json nameWithOwner 2>&1 | head -n 1))" >&2
    return 1
  fi
  OWNER="${owner_repo%%/*}"
  REPO="${owner_repo##*/}"
  if ! pr_json="$(gh pr view --json number,url,headRefOid 2> /dev/null)"; then
    echo "Error: no pull request found for the current branch ($(gh pr view --json number 2>&1 | head -n 1))" >&2
    return 1
  fi
  PR_NUMBER="$(jq -r '.number' <<< "${pr_json}")"
  PR_URL="$(jq -r '.url' <<< "${pr_json}")"
  HEAD_OID="$(jq -r '.headRefOid' <<< "${pr_json}")"
}
