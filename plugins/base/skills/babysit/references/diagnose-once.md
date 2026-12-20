# 1 回だけの診断

失敗した CI を 1 回診断し、直すか rerun して終わる。見張りは始めない。`--wait` も `gh event listen` も使わない。

診断と対応で 1 回だ。「原因は？」と聞かれただけの依頼でも、対応まで行う。終わるのは、次のどれかに着いたとき。

- 修正を commit して push し、見るべき run を伝えた
- rerun を依頼した
- 自分が直すものではないと、証拠とともに伝えた
- 別の branch にいるので、head branch の名前を伝えて止まった

commit していない修正を worktree に残して終わらない。

下の `<skill>` は、この文書を指した `SKILL.md` のあるディレクトリ。

## log を取る

check の名前では分類しない。先に、失敗した job の log を読む。

run URL（`.../actions/runs/<run-id>[/job/<job-id>]`）から：

```bash
gh run view <run-id> --json headBranch,headSha,jobs \
  --jq '.headBranch, .headSha, (.jobs[] | select(.conclusion == "failure") | "\(.databaseId) \(.name)")'
gh api "repos/{owner}/{repo}/actions/jobs/<job-id>/logs" | tail -n 120
```

PR からなら、watcher が、head SHA で失敗したすべての job の log を切り詰めて出力する：

```bash
bash <skill>/scripts/pr-watch.sh --pr <number|url> --failed-logs
```

Dependabot の "Errored with the message …" の block も同じ扱いにする。その message が log だ。

repository に `.claude/skills/steward/SKILL.md` があれば読み、どの check が大事か、test をどう走らせるかの指示として使う。

## 分類する

branch 起因と flaky の分け方は、この文書の隣の `ci-heuristics.md` にある。失敗したファイルを `git diff origin/<base>...<head> --name-only` と突き合わせる。

まず日本語で報告する。原因を 1〜2 行、それを示す log の行、判定（修正か再実行か）。続けて対応へ進む。

## 対応する

- branch 起因：PR の head branch 上で直す。作業は、その branch を checkout した場所でする。別の branch にいるなら、head branch の名前と、それを持つ worktree の path（`git worktree list`）を伝えて止まる。branch の切り替えと worktree の追加はユーザーがする（worktree は Orca で開く）。修正は新しい commit にし（`<skill>/../mode/playbooks/opening-a-pr.md` の「commit」。review 中は amend しない）、通常どおり push して、見るべき run を伝える
- flaky または無関係：その SHA のすべての job が終わってから `gh run rerun <run-id> --failed`。無関係な失敗を green にするために test、timeout、CI config を編集するのは、修正ではない
- 自分が直すものではない（dependency の upgrade、infrastructure、PR の範囲外）：止まって、証拠とともにそう伝える
