---
name: resolving-pr-comments
description: 現在の PR の review thread を resolve する。全件はユーザーに確認してから、thread ID 指定はそのまま。
when_to_use: >-
  対応済みの PR の comment をまとめて resolve するとき。"スレッド解決"、
  "コメント全部解決して"、"resolve threads"。PR の review 中の単なる
  "resolve" も。`babysitting-pr` が対応した thread を resolve するときにも
  使う。
allowed-tools:
  - Bash(bash:*)
  - Bash(gh:*)
  - Read
---

# Resolve PR Comments

現在の GitHub PR の review thread を GraphQL API で resolve する。対象は、未解決のものすべてか、指定した一覧。

## PR の状況

!`gh pr view --json number,title,url 2>/dev/null || echo "No open PR found for the current branch"`

## 実行する前に

thread を resolve すると、レビュアーには指摘が処理されたと伝わる。処理していないものを resolve すれば、レビュアーが開き直すことになる。先にユーザーに確かめる。resolve する thread の数を見せ、承認を待つ。

例外は、どの thread を直して返信したかを呼び出し側が正確に知っているとき（`babysitting-pr` はこの形で実行する）。その明示的な一覧の resolve は、ユーザーがすでに許可した workflow の中の事務処理だ。

## スクリプトを実行する

現在の branch の PR にある未解決の thread すべて：

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/resolve-pr-comments.sh"
```

特定の thread だけ。`reading-unresolved-pr-comments` が返す thread ID を渡す：

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/resolve-pr-comments.sh" PRRT_kwDOAbc123 PRRT_kwDOAbc456
```

処理した thread が分かっているなら、必ず明示する形を使う。一括の resolve は、作業中に届いた thread や、判断待ちであえて開けておいた thread も閉じる。

一括の形の前提：現在のディレクトリが git repo で、現在の branch に open な PR がある（`gh pr view` が成功する）。明示する形はどこからでも動く。thread ID は全体で一意だ。

スクリプトは thread の数、resolve の試行ごとの結果、最後の summary を出力する。

## 実行したあと

summary をユーザーに報告する。resolve に失敗した thread があれば、エラーの詳細を見せる。再試行するか調べるかを、ユーザーが決められる。
