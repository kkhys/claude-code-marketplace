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

## PR の状況

!`gh pr view --json number,title,url 2>/dev/null || echo "No open PR found for the current branch"`

## 実行する前に

thread を resolve すると、レビュアーには指摘が処理されたと伝わる。先に、resolve する thread の数をユーザーに見せ、承認を待つ。

例外は、どの thread を直して返信したかを呼び出し側が正確に知っているとき（`babysitting-pr` はこの形で実行する）。その明示的な一覧の resolve は、ユーザーがすでに許可した workflow の一部だ。

## スクリプトを実行する

処理した thread が分かっているなら、thread ID（`reading-unresolved-pr-comments` が返す）を明示する。どこからでも動く。

```bash
bash "${CLAUDE_SKILL_DIR}/../fixing-review-comments/scripts/resolve-pr-comments.sh" PRRT_kwDOAbc123 PRRT_kwDOAbc456
```

引数なしは、現在の branch の PR にある未解決の thread すべて。作業中に届いた thread や、判断待ちであえて開けておいた thread も閉じる。

```bash
bash "${CLAUDE_SKILL_DIR}/../fixing-review-comments/scripts/resolve-pr-comments.sh"
```

スクリプトの summary を報告し、resolve に失敗した thread があればエラーの詳細を見せる。
