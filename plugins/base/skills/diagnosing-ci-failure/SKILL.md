---
name: diagnosing-ci-failure
description: URL から、失敗した CI run や PR の失敗 check を 1 回診断する。log を読んで原因を特定し、branch 起因か flaky かを分け、修正 commit か rerun をする。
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

## 対象

$ARGUMENTS

## log を取る

check の名前から分類しない。先に、失敗した job の log を読む。

run URL（`.../actions/runs/<run-id>[/job/<job-id>]`）から：

```bash
gh run view <run-id> --json headBranch,jobs \
  --jq '.jobs[] | select(.conclusion == "failure") | "\(.databaseId) \(.name)"'
gh api "repos/{owner}/{repo}/actions/jobs/<job-id>/logs" | tail -n 120
```

PR からなら、babysitting-pr の watcher が、head SHA で失敗したすべての job の
log を切り詰めて出力する：

```bash
bash "${CLAUDE_SKILL_DIR}/../babysitting-pr/scripts/pr-watch.sh" --pr <number|url> --failed-logs
```

Dependabot の "Errored with the message …" の block も同じ扱いにする。その
message が log である。

## 分類する

branch 起因と flaky の分け方は
`${CLAUDE_SKILL_DIR}/../babysitting-pr/references/ci-heuristics.md` にある。
失敗した file を `git diff origin/<base>...<head> --name-only` と突き合わせる。

まず日本語で報告する。原因を 1〜2 行、それを示す log の行、そして判定
（修正 か 再実行）。

## 対応する

- branch 起因：PR の head branch 上で直す。その branch をすでに持っている
  checkout で行う。今の checkout が別の branch にあるときは、切り替えも
  worktree の追加もしない。worktree は Orca で開くものである。head branch の
  名前と、別の worktree が持っているなら `git worktree list` の path を
  伝えて止まる。新しい commit として commit し（`formatting-commit`）、
  普通に push し、見るべき run を伝える。レビュー中は決して amend しない。
- flaky または無関係：その SHA のすべての job が終わってから
  `gh run rerun <run-id> --failed`。無関係な失敗を green にするために test、
  timeout、CI config を編集するのは修正ではない。
- 自分が直すものではない場合（dependency の upgrade、infrastructure、PR の
  範囲外のもの）：止まって、証拠と一緒にそう伝える。
