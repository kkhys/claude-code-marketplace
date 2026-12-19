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

check 'the first call creates the note at the fixed path and prints it' \
  "${note_path}" "$(progress --request '「X を足して」' --stage 'feature.md 5' --next 'test を書く')"
check 'the note has the seven headings in order, under the repository and branch' \
  '# acme-corp/duration-kit feature/add-thing
## 依頼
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
check 'a later call replaces the sections it names and keeps the rest' \
  '「X を足して」|feature.md 9|unittest 9 件 OK（out/test.log）|test を書く' \
  "$(awk '/^## / { h = $0; next } { v[h] = $0 } END { print v["## 依頼"] "|" v["## 今の段"] "|" v["## 済んだことと証拠"] "|" v["## 次の一手"] }' "${note_path}")"
check 'the note is one file, with no temporary file left beside it' \
  '1' "$(find "${WORK}/state2/base-mode/runs" -type f | wc -l | tr -d ' ')"
before="$(cat "${note_path}")"
progress > /dev/null
check 'a call without flags changes nothing' "${before}" "$(cat "${note_path}")"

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

check 'a note past 20 lines is refused' \
  '1' "$(status_of progress --done "$(printf 'line\n%.0s' 1 2 3 4 5 6 7 8)")"
check 'a refused call leaves the note as it was' \
  '1' "$(grep -c 'seed が要る' "${note_path}")"
check 'an unknown flag is refused' '1' "$(status_of progress --stages x)"
check 'a flag without a value is refused' '1' "$(status_of progress --stage)"

progress --done $'ran the suite\n## 落とし穴\n# not a heading' > /dev/null
progress --next 'push' > /dev/null
check 'a value line that starts with # cannot cut a section or add a heading' \
  '3 lines, 7 headings' \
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
printf '> Claude Code が作成しました。\n\n## Summary\n\n- Result: 1 check 中 1 合格\n\n\n\n' > "${art}/files/verification.md"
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

stored verification viewer "${OTHER_SHA}" generic "${verification}" > "${art}/list.json"
check 'the same input on a new commit is an update' \
  $'updated\t7\t'"${PR_URL}/artifacts/7" "$(publish "${PR_URL}" verification "${art}/files/verification.md")"
stored verification viewer "${HEAD_SHA}" generic '> Claude Code が作成しました。'$'\n\nold' > "${art}/list.json"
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
printf '> Claude Code が作成しました。\n\n## Recording\n\n![](./qa.mp4)\n\n## Screenshots\n\n![1 open](./1-open.png)\n' > "${art}/files/media.md"
# What the script hashes for media.md and its two attachments, less the final newline.
media_input() {
  cat "${art}/files/media.md"
  printf '1-open.png %s\nqa.mp4 %s' "$(git hash-object "${art}/files/1-open.png")" "$(git hash-object "${art}/files/qa.mp4")"
}
stored verification viewer "${HEAD_SHA}" generic '> Claude Code が作成しました。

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
stored verification viewer "${HEAD_SHA}" generic '> Claude Code が作成しました。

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
check 'a Markdown body that does not open with the attribution line is refused' \
  '1 nothing' "$(outcome verification "${art}/files/unsigned.md")"
check 'an attachment the body does not reference is refused' \
  '1 nothing' "$(outcome verification "${art}/files/verification.md" --attach "${art}/files/qa.mp4")"
printf 'png' > "${art}/elsewhere.png"
printf '> Claude Code が作成しました。\n\n![x](./elsewhere.png)\n' > "${art}/files/outside.md"
check 'an attachment outside the body'"'"'s directory is refused' \
  '1 nothing' "$(outcome verification "${art}/files/outside.md" --attach "${art}/elsewhere.png")"
check 'a short commit is refused' \
  '1 nothing' "$(outcome verification "${art}/files/verification.md" --commit 1111111)"

printf '<!doctype html><body><p>Claude Code が作成しました。</p><h1>x</h1></body>\n' > "${art}/files/ui-diff.html"
publish "${PR_URL}" ui-diff "${art}/files/ui-diff.html" > /dev/null
check 'an .html body is published as embedded_html' \
  '1' "$(grep -c -- '--name ui-diff --type embedded_html' "${art}/publish.args")"
reset_artifacts
printf '<!doctype html><body><p>Claude Code が作成しました。</p><SCRIPT>1</SCRIPT></body>\n' > "${art}/files/script.html"
check 'an HTML body with a script is refused' '1 nothing' "$(outcome ui-diff "${art}/files/script.html")"
printf '<!doctype html><body><p>Claude Code が作成しました。</p><p onClick = "x()">y</p></body>\n' > "${art}/files/handler.html"
check 'an HTML body with an inline handler is refused' '1 nothing' "$(outcome ui-diff "${art}/files/handler.html")"
printf '<!doctype html><body><p>Claude Code が作成しました。</p><img src="x"onerror=x()></body>\n' > "${art}/files/handler2.html"
check 'a handler that follows a quote instead of a space is refused too' '1 nothing' "$(outcome ui-diff "${art}/files/handler2.html")"
printf '<!doctype html><body><p>Claude Code が作成しました。</p><img alt="x" src="data:image/png;base64,AAAA/onab="></body>\n' > "${art}/files/base64.html"
check 'base64 that happens to spell a handler inside a data: URL is not one' \
  'created' "$(publish "${PR_URL}" ui-diff "${art}/files/base64.html" | cut -f 1)"
reset_artifacts
printf '<!doctype html><body><p>Claude Code が作成しました。</p><a href="JavaScript:x()">y</a></body>\n' > "${art}/files/url.html"
check 'an HTML body with a javascript: URL is refused' '1 nothing' "$(outcome ui-diff "${art}/files/url.html")"
printf '<!doctype html><body><p>Claude Code が作成しました。</p><scr\0ipt>1</scr\0ipt></body>\n' > "${art}/files/nul.html"
check 'a script tag split by a NUL in the file is refused, because the NUL is gone from what is sent' \
  '1 nothing' "$(outcome ui-diff "${art}/files/nul.html" 2> /dev/null)"
printf '<!doctype html><body><h1>x</h1></body>\n' > "${art}/files/unsigned.html"
check 'an HTML body without the attribution line is refused' '1 nothing' "$(outcome ui-diff "${art}/files/unsigned.html")"
stored ui-diff viewer "${HEAD_SHA}" generic 'x' > "${art}/list.json"
check 'a type that differs from the published one is refused, because a type cannot change' \
  '1 nothing' "$(outcome ui-diff "${art}/files/ui-diff.html")"

reset_artifacts
{ printf '<!doctype html><body><p>Claude Code が作成しました。</p><!--'; head -c 3000000 /dev/zero | tr '\0' 'A'; printf -- '--></body>\n'; } > "${art}/files/large.html"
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

echo
echo "${pass_count} passed, ${fail_count} failed"
[[ "${fail_count}" -eq 0 ]]
