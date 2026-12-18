---
name: publishing-pr
description: branch の作成、commit の分割、PR の作成までを通しで行う
allowed-tools:
  - Bash(git:*)
  - Bash(gh:*)
disable-model-invocation: true
---

# Publish Workflow

branch の作成から PR の提出までの git workflow を通しで実行する。

## 現在の変更

- Branch: !`git branch --show-current`
- Status: !`git status --short`

commit していない変更も push していない commit もなければ、publish するものがないと報告して止まる。

## 手順

次の skill を順に呼ぶ。それぞれの完了を待ってから次へ進む。

1. `creating-branch-name`：現在の変更を分析し、適切な名前の branch を作る（すでに feature branch にいるなら飛ばす）
2. `splitting-commit`：変更を論理的で意味のある commit に整理する
3. `creating-pr`：決まった形式で GitHub の pull request を作る
