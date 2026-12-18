---
name: creating-pr
description: 'プロジェクトの必須の規約で GitHub の pull request を作る。title は "[base-branch] type: description"、--draft 必須、--assignee kkhys。'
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

## 依頼された Base Branch

$ARGUMENTS

この skill は fork で動き、会話が見えない。そのため、ユーザーによる base branch の明示的な指示は、上の argument を通して届かなければならない。

## 現在の Branch の状態

- Branch: !`git branch --show-current`
- Status: !`git status --short`
- Recent commits: !`git log --oneline -15`

## Title の形式

```
[base-branch] type: description
```

角括弧に base branch 名を入れ、続けて Conventional Commits の type と、小文字の英語の description を書く。body が何語でも title は英語にする。この形式にすると、PR の一覧を眺めたときに、どこ向けのどんな種類の変更かがすぐ分かる。

**例：**
- `[main] feat: add user authentication system`
- `[develop] fix: resolve null pointer in login handler`
- `[main] refactor: extract validation logic`

## Type の選び方

変更が複数の type にまたがるときは、主目的で選ぶ：

feat > fix > perf > refactor > test > docs > style > ci > build > chore

bug fix と test を含む feature branch でも `feat`。多少の refactoring を含む bug fix でも `fix`。主な意図を表す type を選ぶ。

## PR Template

description を作る前に、repository に PR template（`.github/pull_request_template.md` などの標準的な場所）があるか確認する。あれば body の構造として使い、実際の変更に基づいて各 section を埋める。template が複数あるときは、既定の `pull_request_template.md` があればそれを使う。なければ、名前が変更の種類にもっとも合うものを選び、どの template を選んだかを出力に書く（この skill は fork で動くので、質問できない）。

## Body

body の言語は repository に従う。PR template があればその言語、なければ直近の merge 済み PR の言語（`gh pr list --state merged --limit 5 --json body --jq '.[].body'`）。履歴のない repository は英語にする。

template がないときは、フラットな箇条書きを書く。各項目は命令形（"Add"、"Fix"、"Remove"、"Update"）で、具体的な変更を 1 つ述べる。見出しなし、"Summary" / "Test plan" section なし、入れ子の箇条書きなし。ただの一覧にする。意味のある変更を表す 3〜5 項目を目安にし、些細なものは省く。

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

## Base Branch

`--base <branch>` で merge 先を明示する。base branch は次の順で決める：
1. 上の依頼された base branch（skill の argument がユーザーの明示的な指示を運ぶ。例：「develop にマージ」）
2. 現在の branch の作成元の branch
3. 既定は `main`

base branch 名は title の角括弧にも入る：`[develop] fix: ...`

## 必須の Flag

`gh pr create` では必ず次の flag を使う：

- `--draft`：すべての PR は draft で始める。review を依頼する前に、作者が self-review する機会になる。
- `--assignee kkhys`：必ず kkhys に assign する。

## 作成したあと

`gh pr create` が返した PR の URL を表示し、ユーザーがそのまま開けるようにする。
