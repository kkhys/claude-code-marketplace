---
name: reading-unresolved-pr-comments
description: 未解決の PR review comment を専用の GraphQL スクリプトで thread 単位（thread ID、outdated、行範囲）に取得し、fix plan を作る。
when_to_use: >-
  review の指摘を確認する、未解決の thread を見る、指摘への対応を準備する
  ときは必ず使う。"レビューコメント"、"レビュー指摘"、"unresolved threads"、
  "PR feedback"。fixing-review-comments の必須の最初の手順。
context: fork
agent: Explore
background: false
allowed-tools:
  - Bash(bash:*)
  - Bash(gh:*)
  - Read
---

# Read Unresolved PR Comments

## PR の状況

!`gh pr view --json number,title,url 2>/dev/null || echo "No open PR found for the current branch"`

## comment を取得する

```bash
bash "${CLAUDE_SKILL_DIR}/../fixing-review-comments/scripts/read-unresolved-pr-comments.sh"
```

現在の branch の open な PR について、PR の metadata と未解決の thread すべて（comment の全履歴付き）を JSON で返す。

## fix plan を作る

未解決の thread がなければ、そう報告して止まる。

読んで計画するだけで、code の変更、thread の resolve、push はしない。plan は、code に触る前にユーザーや呼び出し元の skill が確かめる checkpoint だ。

thread ごとに、具体的な依頼と、その奥にあるレビュアーの懸念の両方をつかむ（「この変数名を変えて」の奥に「値は Y なのに X を連想させる」がある）。

plan の形：

1. 同じファイルや function に関わる thread を group にまとめ、依存の順に並べる（土台になる変更が先）
2. 項目ごとに、`thread_id`、comment の `url`、ファイルの path、行、レビュアーの懸念、取る具体的な対応を書く
3. `is_outdated` の thread は明示し、参照先の code の現在の状態を確かめてから対応を決める
4. 各修正は単独で実行できる形にする。`fixing-review-comments` が subagent で並列に実行することがある
