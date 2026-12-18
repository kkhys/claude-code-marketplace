---
name: resolving-merge-conflicts
description: 進行中の git merge、rebase、cherry-pick の conflict を、両側の意図をたどって解消し、check を通して commit まで終える。develop を main 向けの branch に流さない。
when_to_use: >-
  tree が conflict marker 付きで merge や rebase の途中のとき。"コンフリクト解消して"、
  "rebase が止まった"、"resolve conflicts"、"CONFLICT (content)"。conflict で PR が
  merge できないとき、develop が main 向けの branch に混ざったときも。
argument-hint: "[PR URL(s) or the goal of this merge/rebase (optional)]"
allowed-tools:
  - Bash(git:*)
  - Bash(gh:*)
  - Read
  - Edit
  - Grep
  - Glob
---

# Resolving Merge Conflicts

conflict は、意図して行われた 2 つの変更である。text ではなく意図で解消
する。`--ours` / `--theirs` を使うのは、両側を読んだあとで、かつ file 全体の
意図が片側のものであるときだけ。

## Merge の目的

$ARGUMENTS

空なら、branch 名と適用中の commit から目的を推測し、何かを解消する前に
その推測を述べる。

## 現在の状態

- Status: !`git status 2>/dev/null | head -5`
- Unmerged paths: !`git diff --name-only --diff-filter=U 2>/dev/null`
- PR: !`gh pr view --json baseRefName,headRefName,mergeStateStatus 2>/dev/null`

## 出発点

すでに merge や rebase の途中（上に unmerged paths がある）：そのまま
Process へ進む。

tree が clean で、GitHub が conflict していると報告する PR がある場合。URL
か番号で指定されるか、複数まとめて指定される（「一連の stacked pr」は
stack を下からたどる。「<prefix> で始まる PR 全て」は `gh pr list --state
open --search '<prefix> in:title' --json
number,headRefName,baseRefName,mergeable`）。PR を 1 つずつ扱い、まず head
branch を fetch する。ユーザーがこの checkout で別の branch で作業している
とき、または解消に使う branch を別の worktree が持っているときは、branch
の切り替えも worktree の追加もしない。worktree は Orca で開くものである。
その branch の名前と、別の worktree が持っているなら `git worktree list`
の path を伝えて止まる。

どの branch で解消するかは、PR の base に従う
（`gh pr view --json baseRefName,headRefName`）。

- base が `develop`：develop は一方通行の行き先である。その commit が main
  に届いてはならない。develop 向け PR の head branch は、たいてい main
  向けである。main -> develop の同期 PR なら `main` そのもの、そうで
  なければ PR の鎖が main で終わる feature branch
  （`gh pr list --head <head-branch> --state all`）。だから merge は一方向
  にしか行わない。head を origin/develop から切った branch に入れる。
  develop を head に入れることは決してしない。local の develop は古くて
  分岐していることが多いので、origin/develop から切る：

  ```sh
  git fetch origin
  git switch -c merge/<head-branch>-into-develop origin/develop
  git merge --no-ff origin/<head-branch>   # stops on conflicts → Process
  ```

  GitHub は、head の commit が develop から到達できるようになると、元の PR
  を merged と表示する。だから元の PR の merge button は押さない。入れる
  前に取る確認（step 6）が、button を押すことの代わりになる。これで得られる
  のは、conflict が、merge する誰かに残されるのではなく、手で、check を
  実行したうえで、一度だけ解消されることである。

- それ以外の base（`main`、`master`、stack の親）：head branch 上で解消
  する。base を head に merge するか、base の上に rebase するかは、repo の
  履歴が示すほうに従う。そのあと head branch を push し、PR は GitHub を
  通して merge させる。

## Process

1. merge/rebase の現在の状態を見る。git の履歴と、conflict している file
   を確認する。merge 中は `git log --oneline --left-right HEAD...MERGE_HEAD
   -- <file>` で、それぞれの側がその file に何をしたかが分かる。rebase 中は
   `git log -1 REBASE_HEAD` が、再適用中の commit を示す。

2. conflict ごとに一次情報を探す。それぞれの変更がなぜ行われたか、元の
   意図は何だったかを深く理解する。commit message を読み（`git log -p`）、
   PR を確認し（`gh pr list --search <sha>`、`gh pr view`）、元の
   issue/ticket を確認する。

3. hunk を 1 つずつ解消する。git が `Resolved ... using previous
   resolution`（rerere）と報告した file も `UU` のままである。再適用された
   結果を、ほかの hunk と同じように両側と照らして読み、それから `git add`
   する。可能なら両方の意図を残す。両立しないなら、merge の目的として
   述べたものに合うほうを選び、trade-off を書き留める。新しい振る舞いを
   作り出さない。

   操作を commit まで完了させる。2 つの意図からは hunk を解消できないとき、
   つまり両者が矛盾していて merge の目的もどちらかを選ばないときは、
   止まって、両方の hunk を出どころと一緒に見せ、どちらの意図が勝つかを
   ユーザーに聞く。そもそも merge すべきかどうかは、呼び出す前にユーザーが
   決めることである。abort はこの skill の手ではない。

4. project の自動 check を見つけて実行する。たいてい typecheck、次に
   test、次に format。`package.json` の scripts、Makefile、CI の workflow
   を見る。merge が壊したものを直す。

5. merge/rebase を終える。すべてを stage して commit する。Bash tool は
   editor を操作できないので、非対話のままにする：
   - merge → `git commit --no-edit`
   - rebase → `GIT_EDITOR=true git rebase --continue`。その後も止まる
     たびに step 1〜4 を繰り返し、`git status` が clean になるまで続ける
   - cherry-pick → `git cherry-pick --continue`

6. 解消が入った branch に push 先の upstream があれば push する。この
   machine から出ていない merge には、入れる先がない。どの push に
   ユーザーの承認が要るかは、その push が何をするかで決まる：
   - head branch（base が develop 以外）：`git push origin <head-branch>`。
     PR はそのあとも GitHub を通して merge されるので、これはレビュアーに
     見えるものを更新するだけである。仕事を終える一部として push する。
     確認は要らない。
   - develop：merge commit（`git show --stat HEAD`、両方の親を名指しする）
     と check の結果を見せ、明示的な yes のあとにだけ入れる。先に rule を
     読む：`gh api repos/{owner}/{repo}/rules/branches/develop`。
     `pull_request` の rule がなければ、`git push origin HEAD:develop` が
     merge そのものである。あれば、merge branch を push し、元の PR に
     link した develop 向けの PR を開く。それを merge すれば、元の PR も
     merged と表示される。

## develop が main 向けの branch に漏れたとき

develop 向け PR での GitHub の "Update branch" と、web の "Resolve
conflicts" は、develop を head branch に merge する。
`git merge-base --is-ancestor origin/develop origin/<branch>` で確かめる。
main 向けの branch でこれが成り立つなら、ユーザーの yes を得て、branch を
その merge の前の commit に reset する：

```sh
git push --force-with-lease=<branch>:<merge-sha> origin <pre-merge-sha>:refs/heads/<branch>
```

revert ではなく reset にする。revert は develop の commit を祖先として残す
ので、その branch が main に届くと、git はそれらの develop の feature を
merge 済みと見なし、それぞれの PR が入るときに落としてしまう。force push
が permission の層で拒否されたときは、`!` で実行する正確な command を
ユーザーに渡す。そのあと、main と、develop を base にしていない open な
PR の head すべてに、`git rev-list origin/develop --not origin/main` の
commit が 1 つも含まれていないことを確かめる。

## 報告

hunk ごとに：何を残し、何を落とし、なぜか。実行した check を挙げる。操作が
merge commit を作ったときは、trade-off はその body に書く。そうでなければ
報告に書く。develop の経路では、入った commit か PR を挙げ、元の PR での
"Update branch" と web の "Resolve conflicts" は develop を main に運んで
しまうと警告する。
