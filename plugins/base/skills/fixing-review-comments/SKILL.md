---
name: fixing-review-comments
description: 現在の branch の未解決の review comment に対応する。指摘を読み、直し、検証し、commit して、レビュアーに返信するまでを通す。
when_to_use: >-
  PR の review の指摘を直すとき、レビュアーの comment に応えるとき。
  "レビューコメント直して"、"review 対応して"、"レビュー指摘を修正"、
  "fix the review comments"。review の feedback loop を閉じる主役の skill。
argument-hint: "[PR URL or number, or a #discussion_r<id> thread URL]"
allowed-tools:
  - Bash(gh:*)
  - Bash(git:*)
  - Bash(bash:*)
  - Read
  - Edit
  - Write
  - Glob
  - Grep
  - Agent
---

# Fix Review Comments

## PR の状況

!`gh pr view --json number,title,url,state 2>/dev/null || echo "No open PR found for the current branch"`

## 対象

$ARGUMENTS

PR の URL か番号。`#discussion_r<id>` 付きなら、その thread 1 つだけを扱う（取得した thread の comment の `url` と突き合わせる）。空なら現在の branch の PR。

どの手順も、PR の head branch を checkout した場所で実行する。スクリプトは現在の branch から PR を特定する。別の branch にいるなら、branch の切り替えも worktree の追加もしない（worktree は Orca で開く）。head branch の名前と、それを持つ worktree があればその path（`git worktree list`）を伝えて止まる。

## Phase 1: 指摘を理解する

`reading-unresolved-pr-comments` を呼ぶ。未解決の thread と fix plan が返る。

何かを変える前に、各項目を code と突き合わせる。

- 誤り、または対応済み → code は変えない。返信に証拠を書く（すでにそうなっている行、懸念が当たらない理由）
- product や設計の判断 → 返信の案を添えてユーザーに示し、待つ

残った項目だけが Phase 2 へ進む。

## Phase 2: 直す

修正 1 件ごとに subagent を起動する。独立した修正（ファイルが違い、状態を共有しない）は並列に、同じファイルや重なる logic に触る修正は順に実行する。各 subagent には、review comment、ファイルの path、行の範囲、行う変更を渡す。

レビュアーが方法を提案しつつ別の方法も認めているなら、codebase に最善のほうを選び、理由を Phase 4 の返信に書く。

## Phase 3: 検証して commit する

project の test suite と linter を実行し、失敗を直してから進む。この回の修正はすべて、`${CLAUDE_SKILL_DIR}/../mode/playbooks/opening-a-pr.md` の「commit」に従って 1 つの新しい commit にまとめ（review 中は amend しない）、通常の `git push` で push する。

## Phase 4: loop を閉じる

扱った thread ごとに、日本語 1 文で返信する。何を変えたかを、レビュアーが diff を読まずに確かめられるほど具体的に書き、commit があればその link を付ける。変更が不要だった comment には、その証拠を書く。

```bash
COMMIT_URL="$(gh api "repos/$(gh repo view --json nameWithOwner -q '.nameWithOwner')/commits/$(git rev-parse HEAD)" --jq '.html_url')"
```

返信をまとめた payload を作り、一度に投稿する。

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/reply-to-review-threads.sh" /path/to/replies.json
```

```json
{
  "replies": [
    {
      "thread_id": "<thread ID from Phase 1>",
      "body": "<COMMIT_URL> で修正しました。[具体的な修正内容]"
    }
  ]
}
```

スクリプトが各返信の先頭に `[from Claude Code]` を付けるので、body には書かない。素の `gh pr comment` で投稿するものには、この marker を手で付ける。

thread は resolve しない。修正が十分かを決めるのはレビュアーだ。ユーザーが resolve を明示的に求めたら `resolving-pr-comments` を呼ぶ（`babysitting-pr` から呼ばれたときの resolve は、あの skill が行う）。
