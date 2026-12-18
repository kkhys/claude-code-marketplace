---
name: creating-branch-name
description: 現在の変更から <type>/<description> 形式の branch 名を決めて作成する
when_to_use: >-
  branch を作る、名前を付ける、変更を新しい branch に移すとき。main/master
  上の変更を commit 前に feature branch へ移すときも。
allowed-tools:
  - Bash(git:*)
---

# Branch Naming

## 現在の git の状態

- Branch: !`git branch --show-current`
- Status: !`git status --short`
- Diff summary: !`git diff HEAD --stat`
- Recent commits: !`git log --oneline -5`

## 規約

形式：`<type>/<description>`

type は略さずに書く：`feature/`、`fix/`、`refactor/`、`docs/`、`style/`（見た目や整形）、`chore/`（tooling、config、dependencies、CI）。

description は英語の kebab-case で、主な意図を 2〜4 語で表す（`feature/add-login-authentication`）。`fix/` は問題そのものを書く（`fix/pagination-off-by-one`）。

意図が本当にあいまいなら、候補を 2〜3 個出してユーザーに選んでもらう。決まったら `git checkout -b <name>` を実行し、名前と理由を 1 行で伝える。
