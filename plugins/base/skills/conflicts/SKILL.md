---
name: conflicts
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

## 必ず守ること

- develop の commit を、main 向けの branch に届かせない。
- branch の切り替えも worktree の追加もしない。要るときは、branch の名前と worktree の path を伝えて止まる。
- abort はしない。2 つの意図が矛盾して解消できないなら、両方の hunk を見せて、どちらを取るかをユーザーに聞く。

conflict は、どちらも意図のある 2 つの変更だ。text ではなく意図で解消する。`--ours` / `--theirs` を使うのは、両側を読み、ファイル全体の意図が片側にあると分かったときだけ。

## merge の目的

$ARGUMENTS

空なら、branch 名と適用中の commit から目的を推測し、解消を始める前にその推測を述べる。

## 現在の状態

- Status: !`git status 2>/dev/null | head -5`
- Unmerged paths: !`git diff --name-only --diff-filter=U 2>/dev/null`
- PR: !`gh pr view --json baseRefName,headRefName,mergeStateStatus 2>/dev/null`

## 出発点

すでに merge や rebase の途中（上に unmerged paths がある）なら、そのまま手順へ進む。

tree が clean で、GitHub が conflict を報告する PR があるなら、その PR から始める。PR は URL か番号で、1 つ、または複数まとめて渡される（「一連の stacked pr」は stack を下からたどる。「<prefix> で始まる PR 全て」は `gh pr list --state open --search '<prefix> in:title' --json number,headRefName,baseRefName,mergeable`）。1 つずつ扱い、まず head branch を fetch する。ユーザーがこの checkout の別の branch で作業しているか、解消に使う branch を別の worktree が持っているなら、branch の切り替えも worktree の追加もしない（worktree は Orca で開く）。その branch の名前と、持っている worktree があればその path（`git worktree list`）を伝えて止まる。

どの branch で解消するかは、PR の base で決まる（`gh pr view --json baseRefName,headRefName`）。

- base が `develop`：develop は一方通行の行き先で、その commit を main に届かせてはならない。develop 向け PR の head branch は、たいてい main 向けだ。main -> develop の同期 PR なら `main` そのもの、そうでなければ PR の鎖が main で終わる feature branch（`gh pr list --head <head-branch> --state all`）。だから merge は一方向だけ。origin/develop から切った branch に head を入れる。develop を head に入れることは決してしない。local の develop は古く、分岐していることが多いので、origin/develop から切る：

  ```sh
  git fetch origin
  git switch -c merge/<head-branch>-into-develop origin/develop
  git merge --no-ff origin/<head-branch>   # stops on conflicts → 手順
  ```

  head の commit が develop から到達できるようになると、GitHub は元の PR を merged と表示する。だから元の PR の merge button は押さない。入れる前に取る確認（手順 6）が、button の代わりになる。こうすれば conflict は、merge する誰かに残されず、手で、check を通したうえで、一度だけ解消される。

- それ以外の base（`main`、`master`、stack の親）：head branch 上で解消する。base を head に merge するか、base の上に rebase するかは、repo の履歴に合わせる。そのあと head branch を push し、PR は GitHub を通して merge させる。

## 手順

1. merge / rebase の現在の状態を見る。git の履歴と、conflict しているファイルを確かめる。merge 中は `git log --oneline --left-right HEAD...MERGE_HEAD -- <file>` で、各側がそのファイルに何をしたかが分かる。rebase 中は `git log -1 REBASE_HEAD` が再適用中の commit を示す。

2. conflict ごとに一次情報を探す。それぞれの変更の理由と元の意図を深く理解する。commit message を読み（`git log -p`）、PR を確かめ（`gh pr list --search <sha>`、`gh pr view`）、元の issue / ticket を確かめる。

3. hunk を 1 つずつ解消する。git が `Resolved ... using previous resolution`（rerere）と報告したファイルも `UU` のままだ。再適用された結果を、ほかの hunk と同じく両側と照らして読んでから `git add` する。できれば両方の意図を残す。両立しないなら、merge の目的に合うほうを選び、trade-off を書き留める。新しい振る舞いは作らない。

   操作は commit まで終える。2 つの意図が矛盾し、merge の目的もどちらかを選ばないために hunk を解消できないなら、止まる。両方の hunk を出どころと一緒に見せ、どちらの意図を取るかをユーザーに聞く。merge するかどうかは、呼び出す前にユーザーが決めることだ。abort はこの skill の手ではない。

4. project の自動 check を見つけて実行する。たいてい typecheck、test、format の順。`package.json` の scripts、Makefile、CI の workflow を見る。merge が壊したものを直す。

5. merge / rebase を終える。すべてを stage して commit する。Bash tool は editor を操作できないので、非対話で進める。
   - merge → `git commit --no-edit`
   - rebase → `GIT_EDITOR=true git rebase --continue`。止まるたびに手順 1〜4 を繰り返し、`git status` が clean になるまで続ける
   - cherry-pick → `git cherry-pick --continue`

6. 解消した branch に push 先の upstream があれば push する。この machine から出ていない merge には、入れる先がない。ユーザーの承認が要るかは、その push が何をするかで決まる。
   - head branch（base が develop 以外）：`git push origin <head-branch>`。PR はこのあとも GitHub を通して merge されるので、レビュアーに見えるものが更新されるだけだ。仕事の仕上げとして push する。確認は要らない。
   - develop：merge commit（`git show --stat HEAD`、両方の親を名指しする）と check の結果を見せ、明示的な yes を得てから入れる。先に rule を読む：`gh api repos/{owner}/{repo}/rules/branches/develop`。`pull_request` の rule がなければ、`git push origin HEAD:develop` が merge そのものになる。あれば、merge branch を push し、元の PR に link した develop 向けの PR を開く。それを merge すれば、元の PR も merged と表示される。

## develop が main 向けの branch に漏れたとき

develop 向け PR での GitHub の "Update branch" と、web の "Resolve conflicts" は、develop を head branch に merge する。`git merge-base --is-ancestor origin/develop origin/<branch>` で確かめる。main 向けの branch でこれが成り立つなら、ユーザーの yes を得て、branch をその merge の前の commit に reset する：

```sh
git push --force-with-lease=<branch>:<merge-sha> origin <pre-merge-sha>:refs/heads/<branch>
```

revert ではなく reset にする。revert は develop の commit を祖先に残す。その branch が main に届くと、git は develop の feature を merge 済みと見なし、それぞれの PR が入るときに落とす。force push が permission の層で拒否されたら、`!` で実行する正確なコマンドをユーザーに渡す。そのあと、main と、develop を base にしていない open な PR の head すべてに、`git rev-list origin/develop --not origin/main` の commit が 1 つも含まれないことを確かめる。

## 報告

hunk ごとに、何を残し、何を落とし、なぜかを書く。実行した check を挙げる。trade-off は、操作が merge commit を作ったならその body に、そうでなければ報告に書く。develop の経路では、入った commit か PR を挙げ、元の PR での "Update branch" と web の "Resolve conflicts" は develop を main に運ぶと警告する。
