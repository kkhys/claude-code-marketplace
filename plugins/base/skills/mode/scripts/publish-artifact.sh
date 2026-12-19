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
# is the same and its body is the same, nothing is sent. Uploaded files get a
# new URL on every upload, so the two bodies are compared with each upload
# and each local reference replaced by one token.

readonly NAMES=(verification in-pictures ui-diff decisions review-verification)
readonly ATTRIBUTION='Claude Code が作成しました。'
readonly TOKEN='ATTACHMENT'
# shellcheck disable=SC2016 # $token is a jq variable, not a shell one
readonly NORMALIZE='
  def norm:
    gsub("https://github\\.com/user-attachments/assets/[0-9A-Fa-f-]+"; $token)
    | gsub("!\\[\\]\\(" + $token + "\\)"; $token)
    | sub("\\n+$"; "");'

usage() {
  printf 'usage: publish-artifact.sh <pr-url> <name> <body-file> [--commit <sha>] [--attach <file>]...\n' >&2
  printf '       publish-artifact.sh --check <pr-url> <name>\n' >&2
  exit 1
}

refuse() {
  printf 'publish-artifact.sh: %s\n' "$1" >&2
  exit 1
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
readonly api="repos/${BASH_REMATCH[1]}/${BASH_REMATCH[2]}/pulls/${BASH_REMATCH[3]}/artifacts"

known=0
for candidate in "${NAMES[@]}"; do
  [[ "${candidate}" == "${name}" ]] && known=1
done
((known)) || refuse "the name must be one of: ${NAMES[*]}"

# Names can repeat across creators, and a PUT by name only ever touches the
# caller's own artifact, so the one to compare with is the viewer's.
existing() {
  local login pages
  login="$(gh api user --jq .login 2> /dev/null)" || cannot 'gh is not logged in'
  pages="$(gh api "${api}?commit_oid=all&per_page=100" --paginate 2> /dev/null)" \
    || cannot "the artifacts of ${url} cannot be read (the feature is off, or no access)"
  jq -s --arg name "${name}" --arg login "${login}" \
    'add // [] | map(select(.name == $name and .creator.login == $login)) | .[0] // empty' <<< "${pages}"
}

current="$(existing)"

if ((check_only)); then
  [[ -z "${current}" ]] \
    || jq -r --arg url "${url}" '[.number, .commit_oid // "", "\($url)/artifacts/\(.number)"] | @tsv' <<< "${current}"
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
  [[ "${body%%$'\n'*}" == "> ${ATTRIBUTION}" ]] \
    || refuse "the first line must be: > ${ATTRIBUTION}"
else
  [[ "${body}" == *"${ATTRIBUTION}"* ]] || refuse "the page must show the line: ${ATTRIBUTION}"
  # The preview pane warns that it runs the page's code; a page without any
  # script is one a reviewer can open without reading its source first.
  ! grep -qi '<script' <<< "${body}" || refuse 'an HTML artifact carries no <script>'
  ((${#attachments[@]} == 0)) || refuse 'an HTML artifact takes no attachments; embed images as data: URLs'
fi

temp_path="$(grep -nE '/var/folders/|/private/tmp/|(^|[^A-Za-z0-9_.-])/tmp/' <<< "${body}" | head -n 1 || true)"
[[ -z "${temp_path}" ]] \
  || refuse "a temporary path changes on every run and makes a new version; remove it (line ${temp_path%%:*})"

# What the body looks like once every upload is a URL: the form to compare.
comparable="${body}"
attach_flags=()
for file in ${attachments[@]+"${attachments[@]}"}; do
  [[ "${file}" == "${body_dir}/"* ]] || refuse "the attachment must sit beside the body file: ${file}"
  relative="${file#"${body_dir}/"}"
  [[ "${body}" == *"](./${relative})"* || "${body}" == *"](${relative})"* ]] \
    || refuse "the body does not reference ./${relative}; write it as ![alt](./${relative})"
  dotted="](./${relative})"
  bare="](${relative})"
  replaced="](${TOKEN})"
  comparable="${comparable//"${dotted}"/${replaced}}"
  comparable="${comparable//"${bare}"/${replaced}}"
  attach_flags+=(--attach "${file}")
done

if [[ -z "${commit}" ]]; then
  commit="$(gh pr view "${url}" --json headRefOid --jq .headRefOid 2> /dev/null)" \
    || cannot "the head of ${url} cannot be read"
fi
[[ "${commit}" =~ ^[0-9a-f]{40}$ ]] || refuse "the commit must be a full SHA: ${commit}"
readonly commit

if [[ -n "${current}" ]]; then
  current_type="$(jq -r .type <<< "${current}")"
  [[ "${current_type}" == "${type}" ]] \
    || refuse "the ${name} artifact on this pull request is ${current_type}, and a type cannot change; publish it as ${current_type}"
  same="$(jq -r --arg local "${comparable}" --arg commit "${commit}" --arg token "${TOKEN}" "${NORMALIZE}"'
    (.commit_oid == $commit) and ((.body | norm) == ($local | norm))' <<< "${current}")"
  if [[ "${same}" == true ]]; then
    number="$(jq -r .number <<< "${current}")"
    printf 'unchanged\t%s\t%s/artifacts/%s\n' "${number}" "${url}" "${number}"
    exit 0
  fi
  status=updated
else
  status=created
fi

# A cloud thread cannot use the extension and its uploads are refused, so a
# text artifact goes through REST there. On a local machine the extension is
# the one way in: without it the evidence goes to the pull request body.
if [[ "${CLAUDE_CODE_REMOTE:-}" != true ]]; then
  gh pr-artifact --help > /dev/null 2>&1 || cannot 'the gh pr-artifact extension is not installed'
  # The body goes in on stdin, so the references resolve from the directory
  # the command runs in.
  record="$(cd -- "${body_dir}" && printf '%s\n' "${body}" \
    | gh pr-artifact publish "${url}" --name "${name}" --type "${type}" --commit "${commit}" \
      --body-file - ${attach_flags[@]+"${attach_flags[@]}"})" \
    || cannot "gh pr-artifact publish failed${record:+: ${record}}"
  IFS=$'\t' read -r _ number _ _ reason <<< "${record}"
  [[ "${number}" =~ ^[0-9]+$ && -z "${reason}" ]] || cannot "gh pr-artifact publish answered: ${record}"
else
  ((${#attachments[@]} == 0)) || cannot 'a cloud thread cannot upload attachments'
  number="$(jq -n --arg body "${body}"$'\n' --arg type "${type}" --arg commit "${commit}" \
    '{body: $body, type: $type, commit_oid: $commit}' \
    | gh api -X PUT "${api}/${name}" --input - --jq .number 2> /dev/null)" \
    || cannot "PUT ${api}/${name} was refused"
fi

printf '%s\t%s\t%s/artifacts/%s\n' "${status}" "${number}" "${url}" "${number}"
