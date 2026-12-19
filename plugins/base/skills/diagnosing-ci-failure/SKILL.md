---
name: diagnosing-ci-failure
description: URL から、失敗した CI run や PR の失敗 check を 1 回診断する。log を読んで原因を特定し、branch 起因か flaky かを分け、修正を commit するか rerun する。
when_to_use: >-
  GitHub Actions の run URL や PR URL と一緒に "この CI の failed の原因は？"、
  "ci が failed なので調査して修正して"、"why did CI fail" と言われたとき。
  診断は 1 回で、監視はしない。"green になるまで見てて" は babysitting-pr。
argument-hint: "[actions run URL | PR URL or number]"
allowed-tools:
  - Bash(gh:*)
  - Bash(git:*)
  - Bash(bash:*)
  - Read
  - Edit
  - Grep
  - Glob
---

# Diagnosing a CI Failure

失敗した CI を 1 回診断し、直すか rerun する。

## 対象

$ARGUMENTS

## log を取る

check の名前では分類しない。先に、失敗した job の log を読む。

run URL（`.../actions/runs/<run-id>[/job/<job-id>]`）から：

```bash
gh run view <run-id> --json headBranch,jobs \
  --jq '.jobs[] | select(.conclusion == "failure") | "\(.databaseId) \(.name)"'
gh api "repos/{owner}/{repo}/actions/jobs/<job-id>/logs" | tail -n 120
```

PR からなら、babysitting-pr の watcher が、head SHA で失敗したすべての job の log を切り詰めて出力する：

```bash
bash "${CLAUDE_SKILL_DIR}/../babysitting-pr/scripts/pr-watch.sh" --pr <number|url> --failed-logs
```

Dependabot の "Errored with the message …" の block も同じ扱いにする。その message が log だ。

## 分類する

branch 起因と flaky の分け方は `${CLAUDE_SKILL_DIR}/../babysitting-pr/references/ci-heuristics.md` にある。失敗したファイルを `git diff origin/<base>...<head> --name-only` と突き合わせる。

まず日本語で報告する。原因を 1〜2 行、それを示す log の行、判定（修正 か 再実行）。

## 対応する

- branch 起因：PR の head branch 上で直す。作業は、その branch を checkout した場所でする。別の branch にいるなら、branch の切り替えも worktree の追加もしない（worktree は Orca で開く）。head branch の名前と、それを持つ worktree があればその path（`git worktree list`）を伝えて止まる。修正は新しい commit にし（`${CLAUDE_SKILL_DIR}/../mode/playbooks/opening-a-pr.md` の「commit」）、通常どおり push して、見るべき run を伝える。review 中は決して amend しない
- flaky または無関係：その SHA のすべての job が終わってから `gh run rerun <run-id> --failed`。無関係な失敗を green にするために test、timeout、CI config を編集するのは、修正ではない
- 自分が直すものではない（dependency の upgrade、infrastructure、PR の範囲外）：止まって、証拠とともにそう伝える
