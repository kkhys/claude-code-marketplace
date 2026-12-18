---
name: splitting-commit
description: commit していない大きな変更を、意味のまとまりごとの commit に分け、review しやすく bisect できる履歴にする。
when_to_use: >-
  変更が複数の concern にまたがるときは必ず使う。"コミット分割"、
  "コミットを分けて"、"split commits"。publishing-pr の一部としても。concern が
  1 つなら formatting-commit へ直接進む。
allowed-tools:
  - Bash(git:*)
  - Read
---

# Splitting Commits

## 現在の変更

- Status: !`git status --short`
- Diff summary: !`git diff HEAD --stat`

## 分けるかどうか

concern は意図の単位だ（bug fix、feature、refactoring、dependency の更新）。変更が "and" なしで subject 1 行に収まるなら concern は 1 つで、分けずに `formatting-commit` で commit する。

境界はファイルではなく concern で引く。問いは「レビュアーはこれらを一緒に見たいか、別々に見たいか」だ。

- test は、検証する code と同じ commit
- 純粋な rename / move は、logic の変更より前の別 commit
- dependency の更新と、それに合わせた code は 1 つ

## 手順

1. `git diff HEAD` を読み、concern ごとにファイルを割り当てた plan を、stage の前に書き出す。順番は依存で決める（使われるものが先）。どの commit を 1 つ `git revert` してもほかが壊れないこと。壊れるなら同じ commit に入れる。1 つのファイルが複数の concern に関わるなら、主な concern に入れる。hunk 単位の stage は、それで足りないときだけ
2. group ごとに、依存の順でファイルを stage し、`formatting-commit` を呼んで commit する
3. `git log --oneline origin/main..HEAD` が筋の通った列として読めたら完了。おかしければ `git reset --soft HEAD~N` で分け直す
