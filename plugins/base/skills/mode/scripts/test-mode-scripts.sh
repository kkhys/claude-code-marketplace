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

echo
echo "${pass_count} passed, ${fail_count} failed"
[[ "${fail_count}" -eq 0 ]]
