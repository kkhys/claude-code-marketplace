---
name: publishing-pr
description: branch の作成、commit の分割、PR の作成までを通しで行う
allowed-tools:
  - Bash(git:*)
  - Bash(gh:*)
disable-model-invocation: true
---

# Publish Workflow

branch の作成から PR の作成までを通しで行う。

## 現在の変更

- Branch: !`git branch --show-current`
- Status: !`git status --short`

commit していない変更も、push していない commit もなければ、publish するものがないと伝えて止まる。

## 手順

次の skill を順に呼ぶ。1 つが終わってから次へ進む。

1. `creating-branch-name`：変更を読んで名前を決め、branch を作る（すでに feature branch にいるなら飛ばす）
2. `splitting-commit`：変更を意味のまとまりごとの commit に分ける
3. `creating-pr`：決まった形式で GitHub の pull request を作る
