---
name: cleaning-workspace
description: 保護対象以外の local branch を、一覧を一度見せたうえですべて削除する
argument-hint: "[--keep <branch>...]"
disable-model-invocation: true
allowed-tools:
  - Bash(git:*)
---

# Cleaning the Workspace

checkout を trunk だけの状態に戻す。余分な branch を残さない。merge 済みの
branch は Stop hook がすでに削除している。この skill が扱うのは残りで、放置
された実験と、PR が squash merge された stack である。worktree の作成と削除は
Orca の仕事なので、この skill は worktree にも、worktree が checkout している
branch にも触らない。

## 現在の状態

- Branch: !`git branch --show-current`
- Branches（それぞれを checkout している worktree つき）: !`git branch --format='%(refname:short)%09%(worktreepath)'`

## 手順

1. 保護対象：`main`、`master`、`develop`、`staging`、`production`、worktree
   で checkout されているすべての branch（現在の branch を含む）、
   `$ARGUMENTS` の `--keep` に続くすべての名前。
2. 削除するもの、つまりそれ以外のすべての branch を一覧にする。そのうち、
   作業がほかのどこにも残っていないものに印を付ける。branch の upstream に
   ない commit を持つもの、または upstream がないもの
   （`git log --oneline <branch>@{upstream}..<branch>`）。確認は一度だけ
   取る。`-D` はその作業を消す。
3. 承認されたら：`git branch -D <branch> ...`
4. 削除したものと残したものを、1 行ずつ報告する。
