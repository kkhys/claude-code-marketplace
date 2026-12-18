---
name: resolving-pr-comments
description: 現在の PR の review thread を resolve する。全件はユーザーに確認してから、thread ID 指定はそのまま。
when_to_use: >-
  対応済みの PR コメントをまとめて resolve するとき。"スレッド解決"、
  "コメント全部解決して"、"resolve threads"。PR レビュー中の単なる
  "resolve" も。`babysitting-pr` が対応した thread を resolve するときにも
  使う。
allowed-tools:
  - Bash(bash:*)
  - Bash(gh:*)
  - Read
---

# Resolve PR Comments

現在の GitHub PR の review thread を GraphQL API で resolve する。未解決のものすべて、または指定した一覧を対象にする。

## PR の状況

!`gh pr view --json number,title,url 2>/dev/null || echo "No open PR found for the current branch"`

## 実行する前に

thread を resolve すると、レビュアーには指摘が処理されたと伝わる。処理していないものを resolve すると、レビュアーが開き直すことになる。先にユーザーに確認する。resolve する thread の数を見せて、承認を待つ。

例外は、どの thread を直して返信したかを呼び出し側が正確に知っている場合である（`babysitting-pr` はこの形で実行する）。その明示的な一覧を resolve するのは、ユーザーがすでに許可した workflow の中の事務処理にあたる。

## スクリプトを実行する

現在の branch の PR にある未解決の thread すべて：

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/resolve-pr-comments.sh"
```

特定の thread だけ。`reading-unresolved-pr-comments` が返す thread ID を渡す：

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/resolve-pr-comments.sh" PRRT_kwDOAbc123 PRRT_kwDOAbc456
```

どの thread を処理したか分かっているときは、必ず明示する形を使う。一括の resolve は、作業中に届いた thread や、判断待ちであえて開けておいた thread も閉じてしまう。

一括の形の前提：現在のディレクトリが git repo で、現在の branch に open な PR があること（`gh pr view` が成功すること）。明示する形はどこからでも動く。thread ID は全体で一意だからである。

スクリプトは thread の数、resolve の試行ごとの結果、最後の summary を出力する。

## 実行したあと

summary をユーザーに報告する。resolve に失敗した thread があれば、エラーの詳細を見せる。再試行するか調べるかを、ユーザーが判断できるようにするためである。
