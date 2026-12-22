#!/usr/bin/env bash
set -euo pipefail

TEST_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly TEST_DIR

WORK="$(mktemp -d)"
readonly WORK
trap 'rm -rf "${WORK}"' EXIT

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

status_of() {
  local status=0
  "$@" > "${WORK}/stdout" 2> "${WORK}/stderr" || status=$?
  printf '%s' "${status}"
}

log="${WORK}/nested/dir/decisions.tsv"
bash "${TEST_DIR}/log.sh" "${log}" frame 'counted the work' 'size first' 'commit 3a9f1c2' 'open'
check 'the first row creates the directory and writes the header once' \
  $'ts\tphase\tdecision\twhy\tevidence\tresult' "$(head -n 1 "${log}")"
check 'a row has six tab-separated cells' '6' "$(tail -n 1 "${log}" | awk -F '\t' '{ print NF }')"
check 'ts is an ISO 8601 UTC timestamp' \
  '1' "$(tail -n 1 "${log}" | cut -f 1 | grep -cE '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$')"

before="$(cat "${log}")"
bash "${TEST_DIR}/log.sh" "${log}" widget $'two\tcells\nand a line' 'why' 'evidence' 'reverted'
check 'a second row leaves every earlier byte in place' "${before}" "$(head -n 2 "${log}")"
check 'the header is not written a second time' '1' "$(grep -c '^ts	phase' "${log}")"
check 'tabs and newlines inside a cell become spaces' \
  'two cells and a line' "$(tail -n 1 "${log}" | cut -f 3)"
check 'the log has one line per row plus the header' '3' "$(awk 'END { print NR }' "${log}")"

bash "${TEST_DIR}/log.sh" "${log}" audit '=cmd()' '+1' '-x' '@y'
check 'a cell a spreadsheet would run as a formula gets a leading quote' \
  "'=cmd()	'+1	'-x	'@y" "$(tail -n 1 "${log}" | cut -f 3-6)"

bash "${TEST_DIR}/log.sh" "${log}" audit $'\t=cmd()' '"=cmd()"' ' "+1' 'a = b'
check 'a formula behind leading spaces or a double quote is quoted too, and plain text is not' \
  "' =cmd()	'\"=cmd()\"	' \"+1	a = b" "$(tail -n 1 "${log}" | cut -f 3-6)"

check 'five arguments are refused' '1' "$(status_of bash "${TEST_DIR}/log.sh" "${log}" a b c d)"
check 'a refused call writes nothing' '5' "$(awk 'END { print NR }' "${log}")"

repo="${WORK}/repo"
git init -q -b main "${repo}"
git -C "${repo}" -c user.name=t -c user.email=t@example.test commit -q --allow-empty -m init
git -C "${repo}" remote add origin git@github.com:acme-corp/duration-kit.git
git -C "${repo}" checkout -q -b feature/add-thing

paths() {
  (cd "${repo}" && XDG_STATE_HOME="${WORK}/state" CLAUDE_CONFIG_DIR="${WORK}/claude" \
    CLAUDE_CODE_SESSION_ID="${SESSION:-}" bash "${TEST_DIR}/run-paths.sh" "$@")
}

# Prints a path with its checksum replaced by N, so a name can be compared.
readable() {
  sed -E 's/-[0-9]+\.(md|tsv)$/-N.\1/'
}

check 'the note is named by owner, repository and branch, with / turned into -, and a checksum' \
  "${WORK}/state/base-mode/runs/acme-corp-duration-kit-feature-add-thing-N.md" "$(paths note | readable)"
check 'the log sits beside the note under the same name' \
  "$(paths note | sed 's/\.md$//').tsv" "$(paths log)"
check 'asking twice prints the same path' "$(paths note)" "$(paths note)"
check 'asking for a path creates nothing' 'no' "$([[ -e "${WORK}/state" ]] && echo yes || echo no)"

git -C "${repo}" remote set-url origin https://github.com/kkhys/claude-code-marketplace
check 'an https origin without .git gives the same shape' \
  "${WORK}/state/base-mode/runs/kkhys-claude-code-marketplace-feature-add-thing-N.md" "$(paths note | readable)"

check 'repository prints owner and name' 'kkhys/claude-code-marketplace' "$(paths repository)"

git -C "${repo}" remote set-url origin 'https://user:s3cr3t-token@github.com/acme-corp/duration-kit.git/'
check 'credentials and a trailing slash in the URL never reach the name' \
  "acme-corp/duration-kit ${WORK}/state/base-mode/runs/acme-corp-duration-kit-feature-add-thing-N.md" \
  "$(paths repository) $(paths note | readable)"
git -C "${repo}" remote set-url origin 'https://user:s3cr3t-token@example.test/solo'
check 'a URL that does not end in owner/name falls back to the directory, not to the URL' \
  'repo' "$(paths repository)"
git -C "${repo}" remote set-url origin https://github.com/kkhys/claude-code-marketplace

git -C "${repo}" worktree add -q "${WORK}/tree" -b fix/other 2> /dev/null
check 'a worktree shares the repository part and differs by branch' \
  "${WORK}/state/base-mode/runs/kkhys-claude-code-marketplace-fix-other-N.md" \
  "$(cd "${WORK}/tree" && XDG_STATE_HOME="${WORK}/state" bash "${TEST_DIR}/run-paths.sh" note | readable)"

first="$(paths note)"
git -C "${repo}" checkout -q -b feature-add-thing
check 'two branches whose readable names are the same get different files' \
  "same readable, different path" \
  "$([[ "$(paths note | readable)" == "$(readable <<< "${first}")" ]] && echo same || echo different) readable, $([[ "$(paths note)" == "${first}" ]] && echo same || echo different) path"
git -C "${repo}" checkout -q -b 'fix/修正'
first="$(paths note)"
git -C "${repo}" checkout -q -b 'fix/変更'
check 'branches that differ only in non-ASCII characters get different files' \
  'different' "$([[ "$(paths note)" == "${first}" ]] && echo same || echo different)"
git -C "${repo}" checkout -q feature/add-thing

git -C "${repo}" remote remove origin
check 'without origin the directory name stands in for the repository' \
  "${WORK}/state/base-mode/runs/repo-feature-add-thing-N.md" "$(paths note | readable)"

git -C "${repo}" checkout -q --detach
check 'a detached HEAD has no note' '1' "$(status_of paths note)"
check 'a detached HEAD can name the branch the note belongs to' \
  "${WORK}/state/base-mode/runs/repo-feature-add-thing-N.md" "$(paths note feature/add-thing | readable)"
check 'outside a repository there is no note' \
  '1' "$(cd "${WORK}" && status_of env XDG_STATE_HOME="${WORK}/state" bash "${TEST_DIR}/run-paths.sh" note)"
check 'an unknown name is refused' '1' "$(status_of paths notes)"

mkdir -p "${WORK}/claude/projects/-Users-me-proj" "${WORK}/claude/projects/-Users-me-other"
: > "${WORK}/claude/projects/-Users-me-proj/abc-123.jsonl"
: > "${WORK}/claude/projects/-Users-me-other/zzz-999.jsonl"
check 'the transcript is the file named by this session id' \
  "${WORK}/claude/projects/-Users-me-proj/abc-123.jsonl" "$(SESSION=abc-123 paths transcript)"
check 'a session without a file has no transcript' '1' "$(SESSION=nope status_of paths transcript)"
check 'no session id, no transcript' '1' "$(SESSION='' status_of paths transcript)"
check 'a session id cannot widen the glob' '1' "$(SESSION='*' status_of paths transcript)"

git -C "${repo}" checkout -q feature/add-thing
git -C "${repo}" remote add origin git@github.com:acme-corp/duration-kit.git
mkdir -p "${WORK}/nogh"
printf '#!/usr/bin/env bash\nexit 1\n' > "${WORK}/nogh/gh"
chmod +x "${WORK}/nogh/gh"
note_path="$(cd "${repo}" && XDG_STATE_HOME="${WORK}/state2" bash "${TEST_DIR}/run-paths.sh" note)"
progress() {
  (cd "${repo}" && PATH="${GH_STUB:-${WORK}/nogh}:${PATH}" \
    XDG_STATE_HOME="${WORK}/state2" bash "${TEST_DIR}/progress-note.sh" "$@")
}
head_sha="$(git -C "${repo}" rev-parse --short HEAD)"

check 'a first --request without --end is refused, and writes no note' \
  "1 no" "$(status_of progress --request '「X を足して」' --stage 'feature.md 5') $([[ -e "${note_path}" ]] && echo yes || echo no)"
check 'an --end outside full, draft and commit is refused' \
  '1' "$(status_of progress --request '「X を足して」' --end merge)"
check 'the first call creates the note at the fixed path and prints it' \
  "${note_path}" "$(progress --request '「X を足して」' --end draft --stage 'feature.md 5' --next 'test を書く')"
check 'the note has the eight headings in order, under the repository and branch' \
  '# acme-corp/duration-kit feature/add-thing
## 依頼
## 終わる場所
## 途中で足された指示
## 今の段
## 済んだことと証拠
## 次の一手
## PR と head
## 落とし穴' "$(grep '^#' "${note_path}")"
check 'a section nobody set says なし, the head is read from git, and a gh that fails is not read as no PR' \
  "なし|PR: 確認できなかった、head: ${head_sha}" \
  "$(awk '/^## 落とし穴/ { getline; a = $0 } /^## PR と head/ { getline; b = $0 } END { print a "|" b }' "${note_path}")"

progress --stage 'feature.md 9' --done 'unittest 9 件 OK（out/test.log）' > /dev/null
end_of_request() { awk '/^## 終わる場所/ { getline; print }' "${note_path}"; }
check 'the end is kept by a later call, a --request and the same --end included' \
  'draft|draft' "$(end_of_request)|$(progress --request '「X を足して」' --end draft > /dev/null; end_of_request)"
check 'another --end alone is refused and changes nothing' \
  '1 draft' "$(status_of progress --end full) $(end_of_request)"
check 'the refusal says how a new request on the branch starts' \
  '1' "$(grep -c -- 'remove the note with --clear first' "${WORK}/stderr")"
check 'a later --request without --end keeps the end' \
  '0 draft' "$(status_of progress --request '「X を足して」') $(end_of_request)"
check 'a --gotcha is not the instruction that moves the end' \
  '1 draft' "$(status_of progress --gotcha 'x' --end full) $(end_of_request)"
check 'another --end replaces it together with the --added that moved the end' \
  'full' "$(progress --added 'test も書いて' --end full > /dev/null; end_of_request)"
check 'a later call replaces the sections it names and keeps the rest' \
  '「X を足して」|feature.md 9|unittest 9 件 OK（out/test.log）|test を書く' \
  "$(awk '/^## / { h = $0; next } { v[h] = $0 } END { print v["## 依頼"] "|" v["## 今の段"] "|" v["## 済んだことと証拠"] "|" v["## 次の一手"] }' "${note_path}")"
check 'the note is one file, with no temporary file left beside it' \
  '1' "$(find "${WORK}/state2/base-mode/runs" -type f | wc -l | tr -d ' ')"
before="$(cat "${note_path}")"
progress > /dev/null
check 'a call without flags changes nothing' "${before}" "$(cat "${note_path}")"
other_end() {
  local other_note
  other_note="$(progress --branch watch/other "$@" 2> /dev/null)" || return 0
  awk '/^## 終わる場所/ { getline; print }' "${other_note}"
}
check 'a note begun without a request has no end, and takes its first --end without --added' \
  'なし|commit' "$(other_end --stage 'babysit')|$(other_end --end commit)"
progress --branch watch/other --clear > /dev/null

mkdir -p "${WORK}/ghstub"
cat > "${WORK}/ghstub/gh" <<'STUB'
#!/usr/bin/env bash
while (($# > 0)); do [[ "$1" == --jq ]] && filter="$2"; shift; done
jq -r "${filter}" <<< '[{"url":"https://github.com/fork/duration-kit/pull/99","isCrossRepository":true},
  {"url":"https://github.com/acme-corp/duration-kit/pull/12","isCrossRepository":false}]'
STUB
chmod +x "${WORK}/ghstub/gh"
GH_STUB="${WORK}/ghstub" progress --gotcha 'seed が要る' > /dev/null
progress --gotcha 'port 3000 は使用中' --added 'test も書いて' > /dev/null
progress --gotcha 'seed が要る' --added 'README も直して' > /dev/null
check '--gotcha and --added add a line, once; a repeat adds nothing' \
  'seed が要る,port 3000 は使用中|test も書いて,README も直して' \
  "$(awk '/^## / { h = $0; next } { v[h] = (v[h] == "" ? "" : v[h] ",") $0 } END { print v["## 落とし穴"] "|" v["## 途中で足された指示"] }' "${note_path}")"
GH_STUB="${WORK}/ghstub" progress > /dev/null
check 'the open PR of the branch is read from gh on every call, and a fork PR of the same name is skipped' \
  "PR: https://github.com/acme-corp/duration-kit/pull/12、head: ${head_sha}|seed が要る" \
  "$(awk '/^## PR と head/ { getline; b = $0 } /^## 落とし穴/ { getline; a = $0 } END { print b "|" a }' "${note_path}")"
check 'a note of exactly 22 lines is written, and one of 23 is not' \
  '0 22 1' "$(status_of progress --done $'a\nb\nc\nd') $(awk 'END { print NR }' "${note_path}") $(status_of progress --done $'a\nb\nc\nd\ne')"

check 'a note past 22 lines is refused' \
  '1' "$(status_of progress --done "$(printf 'line\n%.0s' 1 2 3 4 5 6 7 8)")"
check 'a refused call leaves the note as it was' \
  '1' "$(grep -c 'seed が要る' "${note_path}")"
check 'an unknown flag is refused' '1' "$(status_of progress --stages x)"
check 'a flag without a value is refused' '1' "$(status_of progress --stage)"

progress --done $'ran the suite\n## 落とし穴\n# not a heading' > /dev/null
progress --next 'push' > /dev/null
check 'a value line that starts with # cannot cut a section or add a heading' \
  '3 lines, 8 headings' \
  "$(awk '/^## 済んだことと証拠/ { on = 1; next } /^## / { on = 0 } on { n++ } END { print n " lines," }' "${note_path}") $(grep -c '^## ' "${note_path}") headings"
progress --done 'unittest 9 件 OK' > /dev/null

printf '#!/usr/bin/env bash\necho\n' > "${WORK}/ghstub/gh"
GH_STUB="${WORK}/ghstub" progress > /dev/null
check 'a gh that answers with no PR is written as なし' \
  "PR: なし、head: ${head_sha}" "$(awk '/^## PR と head/ { getline; print }' "${note_path}")"

git -C "${repo}" checkout -q main 2> /dev/null || git -C "${repo}" checkout -q -b main
check '--clear from another branch says there is no note there, and removes nothing' \
  "no note at $(cd "${repo}" && XDG_STATE_HOME="${WORK}/state2" bash "${TEST_DIR}/run-paths.sh" note), there" \
  "$(progress --clear), $([[ -e "${note_path}" ]] && echo there || echo gone)"
check '--branch writes the note of a branch the session is not on' \
  "${note_path}|feature.md 12" \
  "$(progress --branch feature/add-thing --stage 'feature.md 12')|$(awk '/^## 今の段/ { getline; print }' "${note_path}")"
check 'the head in that note is the named branch, not the current one' \
  "PR: 確認できなかった、head: ${head_sha}" "$(awk '/^## PR と head/ { getline; print }' "${note_path}")"
check '--clear --branch removes the note of the named branch' \
  "removed ${note_path}, gone" \
  "$(progress --branch feature/add-thing --clear), $([[ -e "${note_path}" ]] && echo there || echo gone)"
check '--clear on a missing note is not an error' '0' "$(status_of progress --clear)"
git -C "${repo}" checkout -q feature/add-thing

body() {
  cat > "${WORK}/body.md"
  status_of bash "${TEST_DIR}/check-pr-body.sh" "${WORK}/body.md"
}

check 'the six headings in order pass' '0' "$(body <<'BODY'
## Why

依頼の目的。

## What changed

- a

## Scope

## Tradeoffs

## Blast Radius

## Verification

```
$ make test
## not a heading, inside a fence
```
BODY
)"
check 'dropped headings still pass' '0' "$(body <<'BODY'
## Why

x

## Verification

y
BODY
)"
check 'a heading outside the list fails' '1' "$(body <<'BODY'
## Why

## Summary
BODY
)"
check 'the failure names the heading' '1' "$(grep -c 'not in the fixed list: ## Summary' "${WORK}/stderr")"
check 'a heading with other capitals fails' '1' "$(body <<'BODY'
## Why

## What Changed
BODY
)"
check 'headings out of order fail' '1' "$(body <<'BODY'
## Verification

## Why
BODY
)"
check 'a repeated heading fails' '1' "$(body <<'BODY'
## Why

## Why
BODY
)"
check 'an indented fence, a ~~~ fence and a longer fence hide headings too' '0' "$(body <<'BODY'
## Why

  ```
## Summary
  ```

~~~
# a comment in shell output
~~~

````
```
## Why
```
````
BODY
)"
check 'a body with CRLF line ends passes' '0' "$(printf '## Why\r\n\r\nx\r\n## Verification\r\n' | body)"
check 'a body without any heading fails' '1' "$(body <<< 'just text')"
check '40 lines pass' '0' "$({ echo '## Why'; yes x | head -n 39; } | body)"
check '41 lines fail' '1' "$({ echo '## Why'; yes x | head -n 40; } | body)"
check 'a missing file is a usage error' \
  '1' "$(status_of bash "${TEST_DIR}/check-pr-body.sh" "${WORK}/absent.md")"

art="${WORK}/artifacts"
mkdir -p "${art}/bin" "${art}/files"
cat > "${art}/bin/gh" <<'STUB'
#!/usr/bin/env bash
state="${ARTIFACT_STATE:?}"
case "$1 $2" in
  'api user') echo viewer ;;
  'pr-artifact --help') [[ ! -e "${state}/no-extension" ]] ;;
  'pr-artifact publish')
    printf '%s\n' "$*" > "${state}/publish.args"
    cat > "${state}/publish.body"
    printf '%s\n' "${STUB_RECORD:-$'created\t7\tname\t-\t'}"
    ;;
  'api -X')
    printf '%s\n' "$4" > "${state}/put.path"
    cat > "${state}/put.json"
    echo 9
    ;;
  api\ repos/*/artifacts\?*)
    [[ ! -e "${state}/no-feature" ]] || exit 1
    cat "${state}/list.json"
    ;;
  api\ repos/*/pulls/12) echo "${STUB_HEAD}" ;;
  *) exit 64 ;;
esac
STUB
chmod +x "${art}/bin/gh"
readonly PR_URL='https://github.com/acme-corp/duration-kit/pull/12'
readonly ATTRIBUTION_BADGE='![Claude Code generated](https://img.shields.io/badge/Claude_Code-generated-8250df?style=flat-square)'
readonly ATTRIBUTION_CHIP='<p style="display:flex;margin:0 0 16px;font:11px/20px Verdana,Geneva,sans-serif;color:#fff"><span style="padding:0 6px;background:#555">Claude Code</span> <span style="padding:0 6px;background:#8250df">generated</span></p>'
readonly HEAD_SHA='1111111111111111111111111111111111111111'
readonly OTHER_SHA='2222222222222222222222222222222222222222'

publish() {
  PATH="${art}/bin:${PATH}" ARTIFACT_STATE="${art}" STUB_HEAD="${HEAD_SHA}" \
    bash "${TEST_DIR}/publish-artifact.sh" "$@"
}
stored() {
  local name="$1" creator="$2" commit="$3" type="$4" published_body="$5" input="${6:-$5}"
  jq -n --arg name "${name}" --arg login "${creator}" --arg commit "${commit}" --arg type "${type}" \
    --rawfile body <(printf '%s\n\n<!-- publish-artifact: %s -->\n' "${published_body}" "$(printf '%s\n' "${input}" | git hash-object --stdin)") \
    '[{number: 4, name: $name, type: $type, body: $body, commit_oid: $commit, creator: {login: $login}}]'
}
reset_artifacts() {
  rm -f "${art}"/publish.* "${art}"/put.* "${art}/no-extension" "${art}/no-feature"
  echo '[]' > "${art}/list.json"
}
wrote() {
  [[ -e "${art}/$1" ]] && echo yes || echo no
}
outcome() {
  status_of publish "${PR_URL}" "$@"
  printf ' %s' "$([[ -e "${art}/publish.args" || -e "${art}/put.json" ]] && echo sent || echo nothing)"
}

reset_artifacts
printf '%s\n\n## Summary\n\n- Result: 1 check 中 1 合格\n\n\n\n' "${ATTRIBUTION_BADGE}" > "${art}/files/verification.md"
verification="$(cat "${art}/files/verification.md")"
check 'a new artifact is created and its number and URL are printed' \
  $'created\t7\t'"${PR_URL}/artifacts/7" "$(publish "${PR_URL}" verification "${art}/files/verification.md")"
check 'the head is passed as the commit when none is named, with the fixed name and the Markdown type' \
  "pr-artifact publish ${PR_URL} --name verification --type generic --commit ${HEAD_SHA} --body-file -" \
  "$(cat "${art}/publish.args")"
check 'the body goes out with one trailing newline, a blank line and the comment that names its input' \
  "${verification}"$'\n\n'"<!-- publish-artifact: $(printf '%s\n' "${verification}" | git hash-object --stdin) -->" \
  "$(cat "${art}/publish.body")"
publish "${PR_URL}/" verification "${art}/files/verification.md" --commit "${OTHER_SHA}" > /dev/null
check '--commit names the verified commit, and a trailing slash on the URL is accepted' \
  '1' "$(grep -c -- "--commit ${OTHER_SHA}" "${art}/publish.args")"

reset_artifacts
stored verification viewer "${HEAD_SHA}" generic "${verification}" > "${art}/list.json"
check 'the same input on the same commit is not sent again' \
  $'unchanged\t4\t'"${PR_URL}/artifacts/4|no" \
  "$(publish "${PR_URL}" verification "${art}/files/verification.md")|$(wrote publish.args)"
check '--check prints the number, commit and URL of the viewer'"'"'s artifact' \
  $'4\t'"${HEAD_SHA}"$'\t'"${PR_URL}/artifacts/4" "$(publish --check "${PR_URL}" verification)"
check '--check prints nothing for a name nobody published' '|0' \
  "$(publish --check "${PR_URL}" decisions)|$?"
jq '.[0].type = null' "${art}/list.json" > "${art}/list.tmp" && mv "${art}/list.tmp" "${art}/list.json"
check '--check keeps the commit in its column when the type is empty' \
  "${HEAD_SHA}" "$(publish --check "${PR_URL}" verification | cut -f 2)"

stored verification viewer "${OTHER_SHA}" generic "${verification}" > "${art}/list.json"
check 'the same input on a new commit is an update' \
  $'updated\t7\t'"${PR_URL}/artifacts/7" "$(publish "${PR_URL}" verification "${art}/files/verification.md")"
stored verification viewer "${HEAD_SHA}" generic "${ATTRIBUTION_BADGE}"$'\n\nold' > "${art}/list.json"
check 'another input on the same commit is an update' \
  'updated' "$(publish "${PR_URL}" verification "${art}/files/verification.md" | cut -f 1)"
jq --arg body "${verification}" '.[0].body = $body' "${art}/list.json" > "${art}/list.tmp" && mv "${art}/list.tmp" "${art}/list.json"
check 'an artifact that was not published through the script is replaced' \
  'updated' "$(publish "${PR_URL}" verification "${art}/files/verification.md" | cut -f 1)"
jq '.[0].body = null' "${art}/list.json" > "${art}/list.tmp" && mv "${art}/list.tmp" "${art}/list.json"
check 'an artifact that comes back without a body is replaced, not an error' \
  'updated' "$(publish "${PR_URL}" verification "${art}/files/verification.md" | cut -f 1)"
stored verification someone-else "${HEAD_SHA}" generic "${verification}" > "${art}/list.json"
check 'an artifact of the same name by another creator is not the one to compare with' \
  'created' "$(publish "${PR_URL}" verification "${art}/files/verification.md" | cut -f 1)"

reset_artifacts
printf 'png' > "${art}/files/1-open.png"
printf 'mp4' > "${art}/files/qa.mp4"
printf '%s\n\n## Recording\n\n![](./qa.mp4)\n\n## Screenshots\n\n![1 open](./1-open.png)\n' "${ATTRIBUTION_BADGE}" > "${art}/files/media.md"
# What the script hashes for media.md and its two attachments, less the final newline.
media_input() {
  cat "${art}/files/media.md"
  printf '1-open.png %s\nqa.mp4 %s' "$(git hash-object "${art}/files/1-open.png")" "$(git hash-object "${art}/files/qa.mp4")"
}
stored verification viewer "${HEAD_SHA}" generic "${ATTRIBUTION_BADGE}"'

## Recording

https://github.com/user-attachments/assets/0a1b2c3d-0000-4000-8000-00000000aaaa

## Screenshots

![1 open](https://github.com/user-attachments/assets/0a1b2c3d-0000-4000-8000-00000000bbbb)' "$(media_input)" > "${art}/list.json"
check 'a body whose references became upload URLs is still the same input, so nothing is uploaded again' \
  'unchanged|no' \
  "$(cd "${art}/files" && publish "${PR_URL}" verification media.md --attach ./1-open.png --attach qa.mp4 | cut -f 1)|$(wrote publish.args)"
printf 'png taken again' > "${art}/files/1-open.png"
check 'a screenshot taken again under the same name is a new input' \
  'updated' "$(cd "${art}/files" && publish "${PR_URL}" verification media.md --attach ./1-open.png --attach qa.mp4 | cut -f 1)"
rm -f "${art}"/publish.*
stored verification viewer "${HEAD_SHA}" generic "${ATTRIBUTION_BADGE}"'

## Recording

![](./qa.mp4)

## Screenshots

![1 open](https://github.com/user-attachments/assets/0a1b2c3d-0000-4000-8000-00000000bbbb)' "$(media_input)" > "${art}/list.json"
check 'an artifact saved with a failed upload still names the local file, so the same input is sent again' \
  'updated' "$(cd "${art}/files" && publish "${PR_URL}" verification media.md --attach ./1-open.png --attach qa.mp4 | cut -f 1)"
echo '[]' > "${art}/list.json"
(cd "${art}/files" && publish "${PR_URL}" verification media.md --attach ./1-open.png --attach qa.mp4 > /dev/null)
check 'attachments are passed by absolute path' \
  "--attach $(cd "${art}/files" && pwd -P)/1-open.png --attach $(cd "${art}/files" && pwd -P)/qa.mp4" \
  "$(grep -o -- '--attach.*' "${art}/publish.args")"

reset_artifacts
touch "${art}/no-feature"
check 'a refused input is refused before anything is asked of GitHub' \
  '1' "$(status_of publish "${PR_URL}" report "${art}/files/verification.md")"
reset_artifacts
check 'a name outside the five is refused' '1 nothing' "$(outcome report "${art}/files/verification.md")"
check 'something that is not a pull request URL is refused' \
  '1' "$(status_of publish https://github.com/acme-corp/duration-kit/issues/12 verification "${art}/files/verification.md")"
printf '## Summary\n' > "${art}/files/unsigned.md"
check 'a Markdown body that does not open with the badge is refused' \
  '1 nothing' "$(outcome verification "${art}/files/unsigned.md")"
printf '%s\n## Summary\n' "${ATTRIBUTION_BADGE}" > "${art}/files/crowded.md"
check 'a badge without a blank line after it is refused' \
  '1 nothing' "$(outcome verification "${art}/files/crowded.md")"
printf '%s  \n\n## Summary\n' "${ATTRIBUTION_BADGE}" > "${art}/files/trailing.md"
check 'a badge line that carries anything else is refused' \
  '1 nothing' "$(outcome verification "${art}/files/trailing.md")"
printf '> Claude Code が作成しました。\n\n## Summary\n' > "${art}/files/former.md"
check 'a body that opens with the former line is refused, and the refusal names the line to put there' \
  '1 nothing 1' "$(outcome verification "${art}/files/former.md") $(grep -cF "make the first line: ${ATTRIBUTION_BADGE}" "${WORK}/stderr" || true)"
printf '\n%s\n\n## Summary\n' "${ATTRIBUTION_BADGE}" > "${art}/files/late.md"
check 'a badge below the first line is refused' '1 nothing' "$(outcome verification "${art}/files/late.md")"
printf '%s\n\n## Summary\n' "${ATTRIBUTION_BADGE/8250df/2ea44f}" > "${art}/files/colour.md"
check 'a badge of another colour is refused' '1 nothing' "$(outcome verification "${art}/files/colour.md")"
printf '%s\n\n## Summary\n' "${ATTRIBUTION_BADGE//generated/approved}" > "${art}/files/verdict.md"
check 'a badge of another verdict is refused' '1 nothing' "$(outcome verification "${art}/files/verdict.md")"
printf '%s\n  \n## Summary\n' "${ATTRIBUTION_BADGE}" > "${art}/files/spaces.md"
check 'a second line of spaces is not a blank line' '1 nothing' "$(outcome verification "${art}/files/spaces.md")"
check 'an attachment the body does not reference is refused' \
  '1 nothing' "$(outcome verification "${art}/files/verification.md" --attach "${art}/files/qa.mp4")"
printf 'png' > "${art}/elsewhere.png"
printf '%s\n\n![x](./elsewhere.png)\n' "${ATTRIBUTION_BADGE}" > "${art}/files/outside.md"
check 'an attachment outside the body'"'"'s directory is refused' \
  '1 nothing' "$(outcome verification "${art}/files/outside.md" --attach "${art}/elsewhere.png")"
check 'a short commit is refused' \
  '1 nothing' "$(outcome verification "${art}/files/verification.md" --commit 1111111)"

printf '<!doctype html><body>%s<h1>x</h1></body>\n' "${ATTRIBUTION_CHIP}" > "${art}/files/ui-diff.html"
publish "${PR_URL}" ui-diff "${art}/files/ui-diff.html" > /dev/null 2>&1 || true
check 'an .html body is published as embedded_html' \
  '1' "$(grep -c -- '--name ui-diff --type embedded_html' "${art}/publish.args")"
reset_artifacts
printf '<!doctype html><body>%s<SCRIPT>1</SCRIPT></body>\n' "${ATTRIBUTION_CHIP}" > "${art}/files/script.html"
check 'an HTML body with a script is refused' '1 nothing' "$(outcome ui-diff "${art}/files/script.html")"
printf '<!doctype html><body>%s<p onClick = "x()">y</p></body>\n' "${ATTRIBUTION_CHIP}" > "${art}/files/handler.html"
check 'an HTML body with an inline handler is refused' '1 nothing' "$(outcome ui-diff "${art}/files/handler.html")"
printf '<!doctype html><body>%s<img src="x"onerror=x()></body>\n' "${ATTRIBUTION_CHIP}" > "${art}/files/handler2.html"
check 'a handler that follows a quote instead of a space is refused too' '1 nothing' "$(outcome ui-diff "${art}/files/handler2.html")"
printf '<!doctype html><body>%s<img alt="x" src="data:image/png;base64,AAAA/onab="></body>\n' "${ATTRIBUTION_CHIP}" > "${art}/files/base64.html"
check 'base64 that happens to spell a handler inside a data: URL is not one' \
  'created' "$(publish "${PR_URL}" ui-diff "${art}/files/base64.html" | cut -f 1)"
reset_artifacts
printf '<!doctype html><body>%s<a href="JavaScript:x()">y</a></body>\n' "${ATTRIBUTION_CHIP}" > "${art}/files/url.html"
check 'an HTML body with a javascript: URL is refused' '1 nothing' "$(outcome ui-diff "${art}/files/url.html")"
printf '<!doctype html><body>%s<scr\0ipt>1</scr\0ipt></body>\n' "${ATTRIBUTION_CHIP}" > "${art}/files/nul.html"
check 'a script tag split by a NUL in the file is refused, because the NUL is gone from what is sent' \
  '1 nothing' "$(outcome ui-diff "${art}/files/nul.html" 2> /dev/null)"
printf '<!doctype html><body><h1>x</h1></body>\n' > "${art}/files/unsigned.html"
check 'an HTML body without the chip is refused' '1 nothing' "$(outcome ui-diff "${art}/files/unsigned.html")"
printf '<!doctype html><body><p>Claude Code が作成しました。</p><h1>x</h1></body>\n' > "${art}/files/former.html"
check 'a page that still shows the former line is refused, and the refusal names the element to put there' \
  '1 nothing 1' "$(outcome ui-diff "${art}/files/former.html") $(grep -cF "make it the first element of the body: ${ATTRIBUTION_CHIP}" "${WORK}/stderr" || true)"
printf '<!doctype html><body>%s<h1>x</h1></body>\n' "${ATTRIBUTION_CHIP/8250df/2ea44f}" > "${art}/files/recoloured.html"
check 'a chip of another colour is refused' '1 nothing' "$(outcome ui-diff "${art}/files/recoloured.html")"
printf '<!doctype html><body><p><img alt="Claude Code generated" src="https://img.shields.io/badge/Claude_Code-generated-8250df?style=flat-square"></p></body>\n' > "${art}/files/fetched.html"
check 'a page that fetches the badge image in place of the chip is refused' '1 nothing' "$(outcome ui-diff "${art}/files/fetched.html")"
printf '<!doctype html><body><h1>x</h1>%s</body>\n' "${ATTRIBUTION_CHIP}" > "${art}/files/late.html"
check 'a chip that is not the first element of the body is refused' '1 nothing' "$(outcome ui-diff "${art}/files/late.html")"
printf '<!doctype html><!-- <body>%s --><body><h1>x</h1></body>\n' "${ATTRIBUTION_CHIP}" > "${art}/files/commented.html"
check 'a chip inside a comment that names a <body> is refused' '1 nothing' "$(outcome ui-diff "${art}/files/commented.html")"
printf '<!doctype html><body><!-- first --> %s<h1>x</h1></body>\n' "${ATTRIBUTION_CHIP}" > "${art}/files/after-comment.html"
check 'a closed comment between <body> and the chip is not an element' '0 sent' "$(outcome ui-diff "${art}/files/after-comment.html")"
reset_artifacts
printf '<!doctype html>%s<h1>x</h1>\n' "${ATTRIBUTION_CHIP}" > "${art}/files/bodiless.html"
check 'a page without a <body> tag is refused' '1 nothing' "$(outcome ui-diff "${art}/files/bodiless.html")"
printf '<!doctype html><body><!-- a --><h1>x</h1><!-- b -->%s</body>\n' "${ATTRIBUTION_CHIP}" > "${art}/files/between.html"
check 'an element between two comments still comes before the chip' '1 nothing' "$(outcome ui-diff "${art}/files/between.html")"
printf '<!doctype html><bodyguard>%s</bodyguard>\n' "${ATTRIBUTION_CHIP}" > "${art}/files/bodyguard.html"
check 'a tag whose name only starts with body is not <body>' '1 nothing' "$(outcome ui-diff "${art}/files/bodyguard.html")"
printf '<!doctype html><h1>x</h1>%s\n<body>%s</body>\n' "${ATTRIBUTION_CHIP}" "${ATTRIBUTION_CHIP}" > "${art}/files/second.html"
check 'a second chip that opens a later <body> does not make up for the first' '1 nothing' "$(outcome ui-diff "${art}/files/second.html")"
printf '<!doctype html>\n<title><body></title><!-- <body> -->\n<body class="x">\n  %s\n<h1>x</h1></body>\n' "${ATTRIBUTION_CHIP}" > "${art}/files/spaced.html"
check 'attributes on <body>, white space before the chip and a <body named in the head are accepted' '0 sent' "$(outcome ui-diff "${art}/files/spaced.html")"
reset_artifacts
printf '<!doctype html><body><h1>x</h1></body>\n' > "${art}/files/unsigned.htm"
check 'an .htm body without the chip is refused too' '1 nothing' "$(outcome ui-diff "${art}/files/unsigned.htm")"
readonly SKILLS_DIR="${TEST_DIR}/../.."
readonly TEMPLATES="${TEST_DIR}/../artifact-templates.md"
holds_line() {
  grep -qFx -- "$1" "$2" && echo yes || echo no
}
check 'the template shows the badge line that the script accepts' 'yes' "$(holds_line "${ATTRIBUTION_BADGE}" "${TEMPLATES}")"
check 'the template shows the chip that the script accepts' 'yes' "$(holds_line "${ATTRIBUTION_CHIP}" "${TEMPLATES}")"
check 'the ui-diff page opens its body with that chip' \
  "${ATTRIBUTION_CHIP}" "$(grep -A 1 '^<body>' "${SKILLS_DIR}/pr-qa/references/ui-diff.html" | tail -n 1)"
check 'no document shows a badge or a chip that the script would refuse' \
  '' "$(grep -rhE --include='*.md' --include='*.html' 'badge/Claude_Code-generated|>generated</span>' "${SKILLS_DIR}" | grep -vF -e "${ATTRIBUTION_BADGE}" -e "${ATTRIBUTION_CHIP}" || true)"
check 'every badge line in a document is followed by a blank line' '' \
  "$(awk -v badge="${ATTRIBUTION_BADGE}" 'previous == badge && $0 != "" { print FILENAME ":" FNR } { previous = $0 }' "${TEMPLATES}" "${SKILLS_DIR}/illustrate/SKILL.md")"
check 'every Markdown template opens with the badge' '' \
  "$(grep -A 1 -E '^`+markdown$' "${TEMPLATES}" | grep -vE '^(`+markdown|--)$' | grep -vFx -- "${ATTRIBUTION_BADGE}" || true)"
check 'illustrate shows the chip and the badge line that the script accepts' 'yes yes' \
  "$(grep -qF -- "${ATTRIBUTION_CHIP}" "${SKILLS_DIR}/illustrate/SKILL.md" && echo yes || echo no) $(holds_line "${ATTRIBUTION_BADGE}" "${SKILLS_DIR}/illustrate/SKILL.md")"
check 'no document still shows the former line' '' \
  "$(grep -rlF --include='*.md' --include='*.html' 'Claude Code が作成しました' "${SKILLS_DIR}" || true)"
stored ui-diff viewer "${HEAD_SHA}" generic 'x' > "${art}/list.json"
check 'a type that differs from the published one is refused, because a type cannot change' \
  '1 nothing' "$(outcome ui-diff "${art}/files/ui-diff.html")"

reset_artifacts
{ printf '<!doctype html><body>%s<!--' "${ATTRIBUTION_CHIP}"; head -c 3000000 /dev/zero | tr '\0' 'A'; printf -- '--></body>\n'; } > "${art}/files/large.html"
stored ui-diff viewer "${OTHER_SHA}" embedded_html "$(cat "${art}/files/large.html")" > "${art}/list.json"
check 'a page of several MB is compared and published without passing it as an argument' \
  'updated|unchanged' \
  "$(publish "${PR_URL}" ui-diff "${art}/files/large.html" | cut -f 1)|$(publish "${PR_URL}" ui-diff "${art}/files/large.html" --commit "${OTHER_SHA}" | cut -f 1)"
check 'the same page goes through REST in a cloud thread' \
  'updated 3000000' \
  "$(CLAUDE_CODE_REMOTE=true publish "${PR_URL}" ui-diff "${art}/files/large.html" | cut -f 1) $(jq -r '.body | gsub("[^A]"; "") | length' "${art}/put.json")"

reset_artifacts
touch "${art}/no-extension"
check 'without the extension nothing is published on a local machine: exit 2' \
  '2 nothing' "$(outcome verification "${art}/files/verification.md")"
check 'a cloud thread publishes a text artifact through REST' \
  $'created\t9\t'"${PR_URL}/artifacts/9" "$(CLAUDE_CODE_REMOTE=true publish "${PR_URL}" verification "${art}/files/verification.md")"
check 'the REST body carries the type, the commit and the comment after one trailing newline' \
  "repos/acme-corp/duration-kit/pulls/12/artifacts/verification|generic|${HEAD_SHA}|true" \
  "$(cat "${art}/put.path")|$(jq -r '[.type, .commit_oid, (.body | test("合格\n\n<!-- publish-artifact: [0-9a-f]{40} -->\n$") | tostring)] | join("|")' "${art}/put.json")"
check 'a cloud thread cannot publish attachments: exit 2' \
  '2' "$(cd "${art}/files" && CLAUDE_CODE_REMOTE=true status_of publish "${PR_URL}" verification media.md --attach ./1-open.png --attach qa.mp4)"
reset_artifacts
CLAUDE_CODE_REMOTE=true publish "${PR_URL}" verification "${art}/files/verification.md" > /dev/null
check 'a cloud thread uses REST even when the extension answers' \
  'yes no' "$(wrote put.json) $(wrote publish.args)"
reset_artifacts
touch "${art}/no-feature"
check 'artifacts that cannot be read mean nothing can be published: exit 2' \
  '2 nothing' "$(outcome verification "${art}/files/verification.md")"
reset_artifacts
check 'a saved artifact whose upload failed is exit 2, not a success' \
  '2' "$(STUB_RECORD=$'created\t7\tname\t-\tupload failed' status_of publish "${PR_URL}" verification "${art}/files/verification.md")"
check 'an empty column before the reason does not hide it' \
  '2' "$(STUB_RECORD=$'created\t7\tname\t\tupload failed' status_of publish "${PR_URL}" verification "${art}/files/verification.md")"

hl="${WORK}/headless"
plug="${hl}/plugin"
mkdir -p "${plug}/skills/mode/scripts" "${hl}/path" "${hl}/proj" "${hl}/seen" "${hl}/other"
cp "${TEST_DIR}/headless-run.sh" "${plug}/skills/mode/scripts/"
hl_commit() {
  git -C "$1" add -A
  git -C "$1" -c user.name=t -c user.email=t@example.test commit -q --allow-empty -m "$2"
  git -C "$1" rev-parse HEAD
}
echo '{}' > "${plug}/plugin.json"
git init -q -b main "${plug}"
git init -q -b main "${hl}/other"
plug_head="$(hl_commit "${plug}" init)"
other_head="$(hl_commit "${hl}/other" init)"

cat > "${hl}/path/claude" <<'STUB'
#!/bin/bash
seen="${FAKE_SEEN}"
printf '%s\n' "$@" > "${seen}/args"
pwd > "${seen}/cwd"
cat > "${seen}/prompt"
printf '%s\n%s\n%s\n' "${PATH}" "${XDG_STATE_HOME}" "${TMPDIR}" > "${seen}/env"
[[ -d "${XDG_STATE_HOME}" && -d "${TMPDIR}" ]] && echo yes > "${seen}/dirs"
printf '%s %s\n' "$(command -v git)" "$(command -v codex || echo 'no codex')" > "${seen}/tools"
gh pr list --head 'a b' > "${seen}/gh-out" 2> /dev/null
echo "$?" > "${seen}/gh-status"
echo "$$" > "${seen}/pid"
echo 'a warning from the session' >&2
case "${FAKE_MODE}" in
  answers-and-stays-alive)
    bash -c 'set -m; sleep 300 & echo "$!" > "$1/grandchild"; wait' _ "${seen}" &
    echo "$!" > "${seen}/child"
    (sleep 300 & echo "$!" > "${seen}/orphan")
    echo '{"type":"system","subtype":"init"}'
    echo '{"duration_api_ms":1,"stop_reason":"end_turn","type":"result","subtype":"success"}'
    wait
    ;;
  commits-to-the-plugin-answers-and-exits)
    git -C "${FAKE_PLUGIN}" -c user.name=t -c user.email=t@example.test commit -q --allow-empty -m 'during the run'
    echo '{"duration_api_ms":1,"type":"result","subtype":"success"}'
    ;;
  exits-unanswered) echo '{"type":"assistant"}' ;;
  quotes-a-result-and-never-answers)
    echo '{"type":"user","text":"{\"type\":\"result\"}"}'
    echo '{"type":"user","message":{"content":[{"type":"result"}]}}'
    sleep 300
    ;;
esac
STUB
printf '#!/bin/bash\necho "real: $*"\n' > "${hl}/path/gh"
printf '#!/bin/bash\nprintf "handled:"\nprintf " %%q" "$@"\necho\nexit 3\n' > "${hl}/handler"
printf '#!/bin/bash\n' > "${hl}/path/codex"
REAL_GIT="$(command -v git)"
export REAL_GIT
cat > "${hl}/path/git" <<'STUB'
#!/bin/bash
if [[ -n "${FAKE_GIT_STATUS_FAILS:-}" && " $* " == *' status '* ]]; then
  echo 'fatal: index file smaller than expected' >&2
  exit 128
fi
exec "${REAL_GIT}" "$@"
STUB
chmod +x "${hl}/path/claude" "${hl}/path/gh" "${hl}/path/codex" "${hl}/path/git" "${hl}/handler"
printf 'ログインの不具合を直して\n' > "${hl}/prompt.txt"

# Every run is bounded: a session the script fails to stop must fail a check,
# not hold the test for the default hour.
headless() {
  local subcommand="$1"
  shift
  [[ "${subcommand}" != run ]] || set -- --timeout 20 "$@"
  (cd "${hl}" && PATH="${hl}/path:${PATH}" FAKE_SEEN="${hl}/seen" FAKE_PLUGIN="${plug}" \
    FAKE_MODE="${MODE:-answers-and-stays-alive}" \
    exec bash "${plug}/skills/mode/scripts/headless-run.sh" "${subcommand}" "$@")
}
seen() {
  cat "${hl}/seen/$1"
}
# A killed process may take a moment to leave the table.
stopped() {
  local pid tries
  for pid in "$@"; do
    tries=0
    while kill -0 "${pid}" 2> /dev/null; do
      tries=$((tries + 1))
      ((tries < 20)) || { echo alive; return; }
      sleep 0.1
    done
  done
  echo stopped
}

check 'a run whose session answers exits 0' \
  '0' "$(status_of headless run --dir proj --out out1 --prompt-file prompt.txt -- --model sonnet)"
check 'its last line says current, how it ended, the head and the directory' \
  "current	result	${plug_head}	${hl}/out1" "$(cat "${WORK}/stdout")"
check 'the session is stopped once it answered, with its child, a grandchild in a group of its own, and a process whose parent is gone' \
  'stopped' "$(stopped "$(seen pid)" "$(seen child)" "$(seen grandchild)" "$(seen orphan)")"
check 'claude gets the plugin of the script, stream-json, and the arguments after --' \
  "-p --plugin-dir ${plug} --output-format stream-json --verbose --model sonnet" "$(seen args | xargs)"
check 'the session starts in --dir with the prompt on stdin' \
  "${hl}/proj ログインの不具合を直して" "$(seen cwd) $(seen prompt)"
check 'PATH, XDG_STATE_HOME and TMPDIR are the run'"'"'s own, and the directories exist' \
  "${hl}/out1/bin:/usr/bin:/bin:/usr/sbin:/sbin ${hl}/out1/state ${hl}/out1/tmp yes" "$(seen env | xargs) $(seen dirs)"
check 'git is reachable, a CLI the caller has installed is not' \
  "${hl}/out1/bin/git no codex" "$(seen tools)"
check 'a gh call is recorded shell-quoted, and fails without a handler' \
  'pr list --head a\ b|1|' "$(cat "${hl}/out1/gh-calls.log")|$(seen gh-status)|$(seen gh-out)"
check 'the summary names the plugin, its head and how the run ended' \
  "plugin=${plug} head=${plug_head} ended=result" "$(xargs < "${hl}/out1/summary")"
check 'the stream and stderr are kept' \
  '2 a warning from the session' "$(awk 'END { print NR }' "${hl}/out1/stream.jsonl") $(cat "${hl}/out1/stderr.log")"

check 'a session that exits without an answer makes the run exit 2' \
  '2' "$(MODE=exits-unanswered status_of headless run --dir proj --out out2 --prompt-file prompt.txt --gh-handler handler)"
check 'and is recorded as exited' \
  "current	exited	${plug_head}	${hl}/out2" "$(cat "${WORK}/stdout")"
check 'a handler gets the recorded call argument by argument, and answers with its own output and status' \
  'pr list --head a\ b|3|handled: pr list --head a\ b' "$(cat "${hl}/out2/gh-calls.log")|$(seen gh-status)|$(seen gh-out)"

check 'a session that never answers is stopped at the timeout, exit 2' \
  '2' "$(MODE=quotes-a-result-and-never-answers status_of headless run --dir proj --out out3 --prompt-file prompt.txt --timeout 1)"
check 'a result event quoted or nested inside another event does not count' \
  "current	timeout	${plug_head}	${hl}/out3 stopped" "$(cat "${WORK}/stdout") $(stopped "$(seen pid)")"

check 'the real gh as the handler, --tool and --plugin-dir are accepted together' \
  '0' "$(status_of headless run --dir proj --out out4 --prompt-file prompt.txt --gh-handler path/gh --tool codex --plugin-dir other)"
check 'the call reaches the real gh, the named tool is linked, the head is the named plugin'"'"'s' \
  "real: pr list --head a b|${hl}/out4/bin/git ${hl}/out4/bin/codex|current	result	${other_head}	${hl}/out4" \
  "$(seen gh-out)|$(seen tools)|$(cat "${WORK}/stdout")"
check 'claude is pointed at the named plugin' \
  "--plugin-dir ${hl}/other" "$(seen args | xargs | grep -o -- '--plugin-dir [^ ]*')"

mkdir "${hl}/out7"
check 'an empty directory is taken, a timeout with a leading zero is decimal, a default tool named again is linked once' \
  '0' "$(status_of headless run --dir proj --out out7 --prompt-file prompt.txt --timeout 08 --tool git)"

# Started without the helper: the signal has to reach the script itself.
: > "${hl}/seen/pid"
(cd "${hl}" && PATH="${hl}/path:${PATH}" FAKE_SEEN="${hl}/seen" FAKE_MODE=quotes-a-result-and-never-answers \
  exec bash "${plug}/skills/mode/scripts/headless-run.sh" run --dir proj --out out8 --prompt-file prompt.txt) > /dev/null 2>&1 &
script_pid=$!
until [[ -s "${hl}/seen/pid" ]]; do sleep 0.1; done
kill -TERM "${script_pid}"
wait "${script_pid}" 2> /dev/null || true
check 'a script that is killed takes its session with it' 'stopped' "$(stopped "$(seen pid)")"

check 'a directory that already holds a run is refused' \
  '1' "$(status_of headless run --dir proj --out out1 --prompt-file prompt.txt)"
check 'by the check for it, with the reason, and keeps its summary' \
  '1 1' "$(grep -c 'is not empty; every run gets a directory of its own' "${WORK}/stderr") $(grep -c '^ended=' "${hl}/out1/summary")"
check 'gh cannot be linked in place of the stub' \
  '1' "$(status_of headless run --dir proj --out out9 --prompt-file prompt.txt --tool gh)"
check 'a run needs --dir, --out and --prompt-file' \
  '1' "$(status_of headless run --dir proj --out out9)"
check 'an option it does not know is refused' \
  '1' "$(status_of headless run --dir proj --out out9 --prompt-file prompt.txt --plugin_dir other)"
check 'a plugin outside a git repository cannot be tied to a head' \
  '1' "$(status_of headless run --dir proj --out out9 --prompt-file prompt.txt --plugin-dir "${WORK}")"
check 'a name that is no program on PATH cannot be a tool' \
  '1' "$(status_of headless run --dir proj --out out9 --prompt-file prompt.txt --tool printf)"
check 'a plugin whose state git cannot read is not taken for clean' \
  '1 1' "$(FAKE_GIT_STATUS_FAILS=1 status_of headless run --dir proj --out out9 --prompt-file prompt.txt) $(grep -c 'index file smaller than expected' "${WORK}/stderr")"
check 'an out directory inside the plugin is refused: the run would make the plugin dirty' \
  '1 1' "$(status_of headless run --dir proj --out plugin/out9 --prompt-file prompt.txt) $(grep -c 'is inside the plugin' "${WORK}/stderr")"
check 'a refused run starts no session and leaves no directory behind' \
  'no no' "$([[ -e "${hl}/out9" ]] && echo yes || echo no) $([[ -e "${plug}/out9" ]] && echo yes || echo no)"

check 'status reads a run back as current while the plugin has not moved' \
  "0 current	result	${plug_head}	out1" "$(status_of headless status out1) $(cat "${WORK}/stdout")"
check 'status does not take an unreadable plugin for clean either' \
  "1 stale	result	${plug_head}	out1" "$(FAKE_GIT_STATUS_FAILS=1 status_of headless status out1) $(cat "${WORK}/stdout")"
mkdir "${hl}/killed"
printf 'plugin=%s\nhead=%s\n' "${plug}" "${plug_head}" > "${hl}/killed/summary"
check 'a run that was killed before it recorded how it ended is stale' \
  "1 stale	unknown	${plug_head}	killed" "$(status_of headless status killed) $(cat "${WORK}/stdout")"
echo '{"version": 2}' > "${plug}/plugin.json"
check 'an uncommitted edit of a tracked file makes the run stale, exit 1' \
  "1 stale	result	${plug_head}	out1" "$(status_of headless status out1) $(cat "${WORK}/stdout")"
git -C "${plug}" checkout -q -- plugin.json
echo draft > "${plug}/skills/mode/SKILL.md"
check 'and so does a file git does not track yet' \
  "1 stale	result	${plug_head}	out1" "$(status_of headless status out1) $(cat "${WORK}/stdout")"
check 'a run on uncommitted changes still runs' \
  '0' "$(status_of headless run --dir proj --out out5 --prompt-file prompt.txt)"
check 'but is stale from the start: no SHA names what it checked' \
  "stale	result	${plug_head}-dirty	${hl}/out5" "$(cat "${WORK}/stdout")"
rm "${plug}/skills/mode/SKILL.md"
check 'and stays stale when the change is gone, while the committed run is current again' \
  "1 current result ${plug_head} out1 stale result ${plug_head}-dirty out5" \
  "$(status_of headless status out1 out5) $(xargs < "${WORK}/stdout")"
hl_commit "${plug}" 'fix after review' > /dev/null
check 'a new commit makes every earlier run stale' \
  "1 stale	result	${plug_head}	out1" "$(status_of headless status out1) $(cat "${WORK}/stdout")"
check 'a directory without a run is stale, not an error of its own' \
  '1 stale	unknown	unknown	proj' "$(status_of headless status proj) $(cat "${WORK}/stdout")"
check 'status needs a directory' '1' "$(status_of headless status)"

plug_head="$(git -C "${plug}" rev-parse HEAD)"
check 'a session that answers and exits by itself is a result too' \
  '0' "$(MODE=commits-to-the-plugin-answers-and-exits status_of headless run --dir proj --out out10 --prompt-file prompt.txt)"
check 'the head a run is tied to is the one the session started on, not one committed while it ran' \
  "stale	result	${plug_head}	${hl}/out10" "$(cat "${WORK}/stdout")"

echo
echo "${pass_count} passed, ${fail_count} failed"
[[ "${fail_count}" -eq 0 ]]
