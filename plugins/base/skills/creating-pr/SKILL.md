---
name: creating-pr
description: 'プロジェクト必須の規約で GitHub の pull request を作る。title は "[base-branch] type: description"、--draft 必須、--assignee kkhys。'
when_to_use: >-
  PR を作る、変更を review に出すときは必ず使う。"PR作って"、
  "プルリクエスト作成"、"create a PR"、"gh pr create"。既定と違う規約なので、
  この skill なしでは推測できない。
argument-hint: "[base-branch]"
context: fork
background: false
allowed-tools:
  - Bash(gh:*)
  - Bash(git:*)
  - Read
  - Glob
---

# Creating PR

## 依頼された base branch

$ARGUMENTS

この skill は fork で動き、会話が見えない。ユーザーが base branch を明示したなら、その指示は上の引数でしか届かない。

## 現在の branch の状態

- Branch: !`git branch --show-current`
- Status: !`git status --short`
- Recent commits: !`git log --oneline -15`

## title の形式

```
[base-branch] type: description
```

角括弧に base branch 名、続けて Conventional Commits の type と、小文字の英語の description。body が何語でも title は英語にする。PR の一覧で、どこ向けのどんな変更かがひと目で分かる。

例：

- `[main] feat: add user authentication system`
- `[develop] fix: resolve null pointer in login handler`
- `[main] refactor: extract validation logic`

## type の選び方

複数の type にまたがる変更は、主な意図で選ぶ。

feat > fix > perf > refactor > test > docs > style > ci > build > chore

bug fix と test を含む feature branch は `feat`。多少の refactoring を含む bug fix は `fix`。

## PR template

description を書く前に、repository の PR template（`.github/pull_request_template.md` などの標準の場所）を探す。あれば body の構造に使い、実際の変更で各 section を埋める。複数あるなら既定の `pull_request_template.md` を使う。それがなければ、名前が変更の種類に最も合うものを選び、どれを選んだかを出力に書く（fork で動くので質問できない）。

## body

言語は repository に従う。PR template があればその言語、なければ直近の merge 済み PR の言語（`gh pr list --state merged --limit 5 --json body --jq '.[].body'`）、履歴がなければ英語。

template がなければ、平らな箇条書きにする。各項目は命令形（"Add"、"Fix"、"Remove"、"Update"）で、具体的な変更を 1 つ述べる。見出し、"Summary" / "Test plan" の section、入れ子は使わない。意味のある変更を 3〜5 項目にまとめ、些細なものは省く。

良い例：

```
- Switch image discovery from frontmatter field to directory-based auto-detection
- Consolidate getImage/getImages into getImagesForMemo
- Remove images field from content schema
```

悪い例（冗長で、section がある）：

```
## Summary
画像取得をフロントマターの images フィールドによる明示的なリスト指定から、ディレクトリベースの自動検出方式に変更

## Test plan
- ローカルで pnpm dev を実行し、画像付きメモが正しく表示されることを確認
```

## base branch

merge 先は `--base <branch>` で明示する。次の順で決める。

1. 上の依頼された base branch（ユーザーの明示的な指示。例：「develop にマージ」）
2. 現在の branch の作成元
3. 既定の `main`

base branch 名は title の角括弧にも入る：`[develop] fix: ...`

## 必須の flag

`gh pr create` には必ず次を付ける。

- `--draft`：どの PR も draft で始める。review を頼む前に、作者が self-review できる
- `--assignee kkhys`：必ず kkhys に assign する

## 作成したあと

`gh pr create` が返した PR の URL を、ユーザーがそのまま開ける形で表示する。
