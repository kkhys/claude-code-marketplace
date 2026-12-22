#!/usr/bin/env bash
set -euo pipefail

# Publish one pull request artifact under a fixed name, so that a rerun, a
# resumed session or a second request leaves the same artifact behind.
#
# Usage: publish-artifact.sh <pr-url> <name> <body-file> [--commit <sha>] [--attach <file>]...
#        publish-artifact.sh --check <pr-url> <name>
#
# Prints one line, <status> TAB <number> TAB <url>, where status is created,
# updated or unchanged. --check prints <number> TAB <commit> TAB <url> of the
# viewer's artifact of that name, or nothing when there is none.
#
# Exit 1: the input is refused; fix it and run again.
# Exit 2: nothing can be published here (the gh pr-artifact extension is
#         missing, the feature is off, no access, an upload failed). The
#         caller falls back to the pull request body.
#
# The version is tied to the commit that was verified: --commit, else the
# pull request's head. A body file ending in .html or .htm is published as
# embedded_html, any other as Markdown. The body goes out with exactly one
# trailing newline, because one byte of difference is a new version.
#
# Before writing, the viewer's artifact of that name is read. When its commit
# is the same and its body was published from the same input, nothing is
# sent. The published body differs from the input wherever a file was
# uploaded, and every upload gets a new URL, so the two are not compared
# directly: the body ends in a comment that carries the hash of the input.

readonly NAMES=(verification in-pictures ui-diff decisions review-verification)
readonly ATTRIBUTION_BADGE='![Claude Code generated](https://img.shields.io/badge/Claude_Code-generated-8250df?style=flat-square)'
# A page loads nothing from outside, so it draws the same chip itself.
readonly ATTRIBUTION_CHIP='<p style="display:flex;margin:0 0 16px;font:11px/20px Verdana,Geneva,sans-serif;color:#fff"><span style="padding:0 6px;background:#555">Claude Code</span> <span style="padding:0 6px;background:#8250df">generated</span></p>'
readonly MARK='publish-artifact:'

usage() {
  printf 'usage: publish-artifact.sh <pr-url> <name> <body-file> [--commit <sha>] [--attach <file>]...\n' >&2
  printf '       publish-artifact.sh --check <pr-url> <name>\n' >&2
  exit 1
}

refuse() {
  printf 'publish-artifact.sh: %s\n' "$1" >&2
  exit 1
}

# awk, not parameter expansion: cutting a page of several MB at a string that
# is far away or absent takes bash minutes.
chip_opens_body() {
  [[ "$1" == *"${ATTRIBUTION_CHIP}"* ]] || return 1
  CHIP="${ATTRIBUTION_CHIP}" LC_ALL=C awk '
    {
      at = index($0, ENVIRON["CHIP"])
      if (!at) { before = before $0 "\n"; next }
      before = before substr($0, 1, at - 1)
      gsub(/<!--([^-]|-[^-]|--[^>])*-->/, "", before)
      ok = before !~ /<!--/ && before ~ /<body([ \t\r\n][^>]*)?>[ \t\r\n]*$/
      exit
    }
    END { exit !ok }
  ' <<< "$1"
}

cannot() {
  printf 'publish-artifact.sh: cannot publish: %s\n' "$1" >&2
  exit 2
}

check_only=0
if [[ "${1:-}" == --check ]]; then
  check_only=1
  shift
  [[ "$#" -eq 2 ]] || usage
else
  [[ "$#" -ge 3 ]] || usage
fi

readonly url="${1%/}" name="$2"
[[ "${url}" =~ ^https://github\.com/([^/]+)/([^/]+)/pull/([0-9]+)$ ]] \
  || refuse "not a pull request URL: $1"
readonly pull="repos/${BASH_REMATCH[1]}/${BASH_REMATCH[2]}/pulls/${BASH_REMATCH[3]}"
[[ " ${NAMES[*]} " == *" ${name} "* ]] || refuse "the name must be one of: ${NAMES[*]}"

# The forms in which the body names an attachment. One that is still in a
# published body is an upload that failed: the extension saves the artifact
# anyway and leaves the reference as it was.
local_references=()

# Names can repeat across creators, and a PUT by name only ever touches the
# caller's own artifact, so the one to compare with is the viewer's. Versions
# of an earlier commit leave the default list, hence commit_oid=all.
viewer_artifact_fields() {
  local login pages
  login="$(gh api user --jq .login 2> /dev/null)" || cannot 'gh is not logged in'
  pages="$(gh api "${pull}/artifacts?commit_oid=all&per_page=100" --paginate 2> /dev/null)" \
    || cannot "the artifacts of ${url} cannot be read (the feature is off, or no access)"
  jq -rs --arg name "${name}" --arg login "${login}" --arg mark "${MARK}" '
    add // [] | map(select(.name == $name and .creator.login == $login)) | .[0] // empty
    | (.body // "") as $body
    | {number, type, commit: (.commit_oid // "-"),
       input_hash: (($body | capture("<!-- " + $mark + " (?<hash>[0-9a-f]+) -->\\s*$").hash) // "-"),
       uploads: (if any($ARGS.positional[]; . as $reference | $body | contains($reference)) then "incomplete" else "complete" end)}
    | [.number, .type, .commit, .input_hash, .uploads] | @tsv' \
    --args ${local_references[@]+"${local_references[@]}"} <<< "${pages}"
}

if ((check_only)); then
  current="$(viewer_artifact_fields)"
  if [[ -n "${current}" ]]; then
    # Tab is IFS whitespace: read would fold the tabs around an empty column
    # into one and shift every column after it, so every row is cut on \x1f.
    IFS=$'\x1f' read -r number _type current_commit _input_hash _uploads <<< "${current//$'\t'/$'\x1f'}"
    printf '%s\t%s\t%s/artifacts/%s\n' "${number}" "${current_commit/#-/}" "${url}" "${number}"
  fi
  exit 0
fi

readonly body_file="$3"
shift 3
[[ -r "${body_file}" ]] || refuse "cannot read ${body_file}"
body_dir="$(cd -- "$(dirname -- "${body_file}")" && pwd -P)"
readonly body_dir

commit=""
attachments=()
while (($# > 0)); do
  (($# >= 2)) || usage
  case "$1" in
    --commit) commit="$2" ;;
    --attach)
      [[ -f "$2" ]] || refuse "cannot read the attachment $2"
      attachments+=("$(cd -- "$(dirname -- "$2")" && pwd -P)/$(basename -- "$2")")
      ;;
    *) usage ;;
  esac
  shift 2
done

case "${body_file}" in
  *.html | *.htm) type=embedded_html ;;
  *) type=generic ;;
esac
readonly type

# $(...) drops every trailing newline; exactly one is put back when sending.
body="$(cat -- "${body_file}")"
readonly body
[[ -n "${body//[[:space:]]/}" ]] || refuse "${body_file} is empty"

if [[ "${type}" == generic ]]; then
  [[ "${body}" == "${ATTRIBUTION_BADGE}"$'\n\n'* ]] \
    || refuse "the body must open with the badge alone on its first line and a blank second line; make the first line: ${ATTRIBUTION_BADGE}"
else
  chip_opens_body "${body}" \
    || refuse "the page does not open its <body> with the chip; make it the first element of the body: ${ATTRIBUTION_CHIP}"
  # A lint that keeps our own pages free of code, not a filter against a
  # hostile page: whoever writes the page also publishes it, and the tab runs
  # a preview in its own sandbox after a warning. A Content-Security-Policy
  # <meta> is not enforced there (an inline handler still ran), so the page is
  # read instead. The read is of the value that is sent, not of the file: bash
  # drops a NUL, so a tag split by one in the file would be whole in the body.
  # Embedded images are left out, because base64 can spell /on…= by chance.
  scanned="$(LC_ALL=C sed -E 's/(src=")data:image\/[a-z+]+;base64,[A-Za-z0-9+\/=]*"/\1"/g' <<< "${body}")" \
    || refuse "${body_file} cannot be read as a page"
  found=0
  LC_ALL=C grep -qiE '<script|[[:space:]/"'"'"']on[a-z]+[[:space:]]*=|javascript:' <<< "${scanned}" || found=$?
  ((found == 1)) || refuse 'an HTML artifact carries no script: no <script>, no on...= handler, no javascript: URL'
  ((${#attachments[@]} == 0)) || refuse 'an HTML artifact takes no attachments; embed images as data: URLs'
fi

# A reference is resolved from the body's directory, and an attachment the
# body does not reference would be appended wherever the extension puts it.
attach_flags=()
for file in ${attachments[@]+"${attachments[@]}"}; do
  [[ "${file}" == "${body_dir}/"* ]] || refuse "the attachment must sit beside the body file: ${file}"
  relative="${file#"${body_dir}/"}"
  [[ "${body}" == *"](./${relative})"* || "${body}" == *"](${relative})"* ]] \
    || refuse "the body does not reference ./${relative}; write it as ![alt](./${relative})"
  local_references+=("](./${relative})" "](${relative})")
  attach_flags+=(--attach "${file}")
done

[[ -z "${commit}" || "${commit}" =~ ^[0-9a-f]{40}$ ]] || refuse "the commit must be a full SHA: ${commit}"
if [[ -z "${commit}" ]]; then
  # REST, not `gh pr view`: a cloud thread is refused GraphQL.
  commit="$(gh api "${pull}" --jq .head.sha 2> /dev/null)" || cannot "the head of ${url} cannot be read"
fi
readonly commit

# The input is the body and the bytes of every attachment: a screenshot taken
# again under the same name is a different input.
input_hash="$({
  printf '%s\n' "${body}"
  for file in ${attachments[@]+"${attachments[@]}"}; do
    printf '%s %s\n' "${file#"${body_dir}/"}" "$(git hash-object -- "${file}")"
  done
} | git hash-object --stdin)"
readonly input_hash

status=created
current="$(viewer_artifact_fields)"
if [[ -n "${current}" ]]; then
  IFS=$'\x1f' read -r number current_type current_commit current_input_hash current_uploads <<< "${current//$'\t'/$'\x1f'}"
  [[ "${current_type}" == "${type}" ]] \
    || refuse "the ${name} artifact on this pull request is ${current_type}, and a type cannot change; publish it as ${current_type}"
  if [[ "${current_commit}" == "${commit}" && "${current_input_hash}" == "${input_hash}" && "${current_uploads}" == complete ]]; then
    printf 'unchanged\t%s\t%s/artifacts/%s\n' "${number}" "${url}" "${number}"
    exit 0
  fi
  status=updated
fi

signed() {
  printf '%s\n\n<!-- %s %s -->\n' "${body}" "${MARK}" "${input_hash}"
}

# A cloud thread cannot use the extension and its uploads are refused, so a
# text artifact goes through REST there.
if [[ "${CLAUDE_CODE_REMOTE:-}" != true ]]; then
  gh pr-artifact --help > /dev/null 2>&1 || cannot 'the gh pr-artifact extension is not installed'
  # The body goes in on stdin, so the references resolve from the directory
  # the command runs in.
  record="$(cd -- "${body_dir}" && signed \
    | gh pr-artifact publish "${url}" --name "${name}" --type "${type}" --commit "${commit}" \
      --body-file - ${attach_flags[@]+"${attach_flags[@]}"})" \
    || cannot "gh pr-artifact publish failed${record:+: ${record}}"
  IFS=$'\x1f' read -r _ number _ _ reason <<< "${record//$'\t'/$'\x1f'}"
  [[ "${number}" =~ ^[0-9]+$ && -z "${reason}" ]] || cannot "gh pr-artifact publish answered: ${record}"
else
  ((${#attachments[@]} == 0)) || cannot 'a cloud thread cannot upload attachments'
  # --rawfile, not --arg: an HTML page is larger than one argument may be.
  number="$(jq -n --rawfile body <(signed) --arg type "${type}" --arg commit "${commit}" \
    '{body: $body, type: $type, commit_oid: $commit}' \
    | gh api -X PUT "${pull}/artifacts/${name}" --input - --jq .number 2> /dev/null)" \
    || cannot "PUT ${pull}/artifacts/${name} was refused"
fi

printf '%s\t%s\t%s/artifacts/%s\n' "${status}" "${number}" "${url}" "${number}"
