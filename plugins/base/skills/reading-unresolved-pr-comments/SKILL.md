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

現在の PR から未解決の review comment を取得し、後続の skill が実行できる fix plan を作る。

## PR の状況

!`gh pr view --json number,title,url 2>/dev/null || echo "No open PR found for the current branch"`

## comment を取得する

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/read-unresolved-pr-comments.sh"
```

前提：現在の branch に open な PR があること（`gh pr view` が成功すること）。

スクリプトは、PR の metadata と未解決のすべての thread を JSON で返す。各 thread には `thread_id`、`path`、`line`、`start_line`、`is_outdated`、comment の全履歴が入っている。

## fix plan を作る

未解決の thread がなければ、そう報告して止まる。

各 thread を分析し、レビュアーが実際に何を求めているかを理解する。表面の comment（「この変数名を変えて」）が、もっと深い懸念（「値は Y なのに X を連想させるので、この名前は誤解を招く」）を映していることは多い。具体的な依頼と、その奥の意図の両方を書き留める。

plan は次の形にする：

1. 同じ file や function に関わる comment をまとめる。変更をそろえて行うと、conflict が減り、一貫性が保てる
2. group を依存の順に並べる（土台になる変更が先、それに依存する変更があと）
3. fix の項目ごとに、file path、行、レビュアーの懸念（なぜ）、取るべき具体的な対応を書く
4. `is_outdated` の thread は明示する。参照先の code がすでに変わっているかもしれないので、fix を計画する前に現在の状態を確かめる
5. 各 fix は単独で実行できるように設計する。`fixing-review-comments` が subagent で並列に実行することがあるためである

## 範囲

この skill は読んで計画するだけである。code の変更、thread の resolve、push はしない。fix plan は、code に触る前にユーザーや呼び出し元の skill が確認するための checkpoint である。
