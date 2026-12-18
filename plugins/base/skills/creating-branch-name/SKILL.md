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

現在の変更から branch 名を決める。

## 現在の Git の状態

- Branch: !`git branch --show-current`
- Status: !`git status --short`
- Diff summary: !`git diff HEAD --stat`
- Recent commits: !`git log --oneline -5`

## 規約

形式：`<type>/<description>`

type は省略しない単語で書く：`feature/`、`fix/`、`refactor/`、`docs/`、
`style/`（見た目や整形）、`chore/`（tooling、config、dependencies、CI）。

description は英語の kebab-case で、主な意図を 2〜4 語で表す。自然に読める
なら動詞で始める（`feature/add-login-authentication`、
`refactor/extract-shared-utils`）。`fix/` では問題そのものを書くほうが
分かりやすいことが多い（`fix/pagination-off-by-one`）。変更が混ざっている
ときは、主な意図で名前を付ける。

## 手順

1. 注入された状態を読む。足りないときだけ `git diff` を実行する
2. type と description を選ぶ。意図が本当にあいまいなときは、候補を 2〜3 個
   出してユーザーに選んでもらう
3. `git checkout -b <name>` を実行し、名前とその理由を 1 行で伝える
