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

review の feedback loop を閉じる。レビュアーの求めを読み、直し、何も壊していないと確かめ、何をしたかを返す。

## PR の状況

!`gh pr view --json number,title,url,state 2>/dev/null || echo "No open PR found for the current branch"`

## 対象

$ARGUMENTS

PR の URL か番号。`#discussion_r<id>` 付きなら、その thread 1 つだけを扱う（取得した thread の comment の `url` と突き合わせる）。空なら現在の branch の PR。

どの手順も、PR の head branch を checkout した場所で実行する。スクリプトは現在の branch から PR を特定する。別の branch にいるなら、branch の切り替えも worktree の追加もしない（worktree は Orca で開く）。head branch の名前と、それを持つ worktree があればその path（`git worktree list`）を伝えて止まる。

## Phase 1: 指摘を理解する

`reading-unresolved-pr-comments` を呼ぶ。未解決の thread をすべて取得し、レビュアーの真意、outdated の flag、group 分けを含む fix plan が返る。

何かを変える前に、各項目を code と突き合わせる。comment は誤りのことも、対応済みのことも、判断の問題のこともある。

- 誤り、または対応済み → code は変えない。返信に証拠を書く（すでにそうなっている行、懸念が当たらない理由）
- product や設計の判断 → 返信の案を添えてユーザーに示し、待つ

残った項目だけが Phase 2 へ進む。

## Phase 2: 直す

修正 1 件ごとに subagent を起動する。進め方は Phase 1 の fix plan で決まる。

- 独立した修正（ファイルが違い、状態を共有しない） → 並列に起動する
- 関連する修正（同じファイル、重なる logic） → conflict を避けて順に実行する
- 各 subagent に渡すもの：review comment、ファイルの path、行の範囲、行う変更

レビュアーが方法を提案しつつ別の方法も認めているなら、codebase に最善のほうを選ぶ。理由は控えておき、Phase 4 の返信に書く。

## Phase 3: 検証して commit する

project の test suite と linter を実行し、失敗を直してから進む。この回の修正はすべて `formatting-commit` で 1 つの新しい commit にまとめ（review 中は amend しない）、通常の `git push` で push する。1 回の対応を 1 commit にすれば、レビュアーは回ごとの diff を追える。

## Phase 4: loop を閉じる

扱った thread ごとに、次を返信する。

1. 何を変えたか。レビュアーが diff を読まずに確かめられるほど具体的に書く。変更が不要だった comment には、その証拠を書く
2. commit があれば、その link

commit の URL を取る。

```bash
COMMIT_URL="$(gh api "repos/$(gh repo view --json nameWithOwner -q '.nameWithOwner')/commits/$(git rev-parse HEAD)" --jq '.html_url')"
```

返信をまとめた JSON の payload を作り、一度に投稿する。

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/reply-to-review-threads.sh" /path/to/replies.json
```

payload の形式。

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

返信は日本語で、1 件につき 1 文。行った変更を具体的に述べる。

### Attribution

スクリプトが各返信の先頭に `[from Claude Code]` を付けるので、body には書かない。印のない返信はユーザー本人の約束として読まれる。レビュアーが agent の返信を見分けられるようにするための印だ。素の `gh pr comment` で投稿するものには、この marker を手で付ける。

### thread の resolve

thread を自動では resolve しない。修正が十分かを決めるのはレビュアーだ。ユーザーが resolve を明示的に求めたら `resolving-pr-comments` を呼ぶ。

例外は `babysitting-pr` だけ。終了条件が「未解決の thread がない」なので、対応済みの thread が開いたままだと poll が終わらない。そのため、自分が対応した thread を resolve する。これはあの skill の決まりで、この skill は単独では resolve しない。
