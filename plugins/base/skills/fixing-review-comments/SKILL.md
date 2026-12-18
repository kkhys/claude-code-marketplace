---
name: fixing-review-comments
description: 現在の branch の未解決の review comment に対応する。指摘を読む、直す、検証する、commit する、レビュアーに返信する、までを通しで行う。
when_to_use: >-
  PR の review の指摘を直す、レビュアーの comment に対応するとき。
  "レビューコメント直して"、"review 対応して"、"レビュー指摘を修正"、
  "fix the review comments"。PR review の feedback loop を閉じるための
  主な skill。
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

PR review の feedback loop を閉じる。レビュアーが求めたことを読み、変更を実装し、何も壊れていないことを確かめ、何をしたかを知らせる。

## PR の状況

!`gh pr view --json number,title,url,state 2>/dev/null || echo "No open PR found for the current branch"`

## 対象

$ARGUMENTS

PR の URL か番号。1 つの thread に絞ることもできる（`#discussion_r<id>`。取得した thread の comment の `url` field と突き合わせ、その 1 つだけを扱う）。空なら現在の branch の PR。

すべての step は、PR の head branch を持つ checkout から実行する。スクリプトは現在の branch から PR を特定する。今の checkout が別の branch にあるときは、切り替えも worktree の追加もしない。worktree は Orca で開くものである。head branch の名前と、別の worktree が持っているなら `git worktree list` の path を伝えて止まる。

## Phase 1: 指摘を理解する

`reading-unresolved-pr-comments` を呼ぶ。未解決のすべての thread を取得し、レビュアーの奥の意図、outdated の flag、group 分けを含む fix plan を返す。

そのあと、何かを変える前に、各項目を code と突き合わせる。comment は間違っていることも、すでに対応済みのことも、判断の問題であることもある：

- 間違っている、またはすでに対応済み → code は変えない。返信に証拠を書く（すでにそうしている行、その懸念が当てはまらない理由）
- product や設計の判断 → 返信の案を付けてユーザーに示し、待つ

残った項目だけが Phase 2 に進む。

## Phase 2: Fix を実装する

fix の task ごとに subagent を起動する。Phase 1 の fix plan が実行の方針を決める：

- 独立した fix（file が違い、共有する状態がない） → 並列に起動する
- 関連する fix（同じ file、重なる logic） → conflict を防ぐため順に実行する
- 各 subagent に必要なもの：review comment、file path、行の範囲、行うべき具体的な変更

レビュアーが方法を提案しつつ別の方法の余地を残しているときは、codebase にとって最善の判断をする。理由を書き留めておく。Phase 4 の thread への返信に入れる。

## Phase 3: 検証して Commit する

project の test suite と linter を実行し、失敗したものを直してから先へ進む。そのうえで、この round のすべての fix を `formatting-commit` で 1 つの新しい commit にし（レビュー中は決して amend しない）、普通の `git push` で push する。1 round に 1 commit にすると、レビュアーの round ごとの diff が保たれる。

## Phase 4: Loop を閉じる

扱った thread ごとに、次を返信する：
1. 何を変えたか。レビュアーが diff を読まずに確認できるくらい具体的に書く。変更が不要だった comment には、その証拠を書く
2. commit があれば、その link

commit の URL を取る：

```bash
COMMIT_URL="$(gh api "repos/$(gh repo view --json nameWithOwner -q '.nameWithOwner')/commits/$(git rev-parse HEAD)" --jq '.html_url')"
```

JSON の payload を作り、すべての返信を一度に投稿する：

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/reply-to-review-threads.sh" /path/to/replies.json
```

payload の形式：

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

返信は日本語で書く。簡潔に、ただし具体的に。1 返信につき 1 文で、実際に行った変更を述べる。

### Attribution

スクリプトがすべての返信の先頭に `[from Claude Code]` を付けるので、body はそれなしで書く。レビュアーは、agent の返信とユーザー自身の返信を見分けられる必要がある。印のない返信は、ユーザー個人の約束として読まれる。同じ marker は、素の `gh pr comment` で投稿するものにも必要である。そちらは誰も付けてくれない。

### Thread の Resolve

thread を自動で resolve しない。resolve はレビュアーの権限で、fix が十分かどうかはレビュアーが決める。ユーザーが thread の resolve を明示的に求めたら、`resolving-pr-comments` skill を呼ぶ。

これを上書きする workflow が 1 つある。`babysitting-pr` は、自分が対応した thread を resolve する。その終了条件が「未解決の thread がない」であり、対応済みなのに開いたままの thread があると、いつまでも poll し続けるからである。この上書きはあの skill のものである。この skill は単独では resolve に手を出さない。
