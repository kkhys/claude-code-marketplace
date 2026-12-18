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

## base branch

merge 先は `--base <branch>` で明示する。次の順で決める。

1. 上の依頼された base branch
2. 現在の branch の作成元
3. 既定の `main`

## title

```
[base-branch] type: description
```

角括弧に base branch 名、続けて Conventional Commits の type と、小文字の英語の description（`[develop] fix: resolve null pointer in login handler`）。body が何語でも title は英語にする。

複数の type にまたがる変更は、この順で先に当てはまるものを選ぶ。

feat > fix > perf > refactor > test > docs > style > ci > build > chore

## body

repository に PR template（`.github/pull_request_template.md` などの標準の場所）があれば、body の構造に使い、実際の変更で各 section を埋める。複数あるなら既定の `pull_request_template.md`、それがなければ名前が変更の種類に最も合うものを選び、どれを選んだかを出力に書く（fork で動くので質問できない）。

言語は repository に従う。PR template があればその言語、なければ直近の merge 済み PR の言語（`gh pr list --state merged --limit 5 --json body --jq '.[].body'`）、履歴がなければ英語。

template がなければ、平らな箇条書きだけにする。各項目は命令形で始め、具体的な変更を 1 つ述べる。意味のある変更を 3〜5 項目。見出しも "Summary" / "Test plan" の section も付けない。

```
- Switch image discovery from frontmatter field to directory-based auto-detection
- Consolidate getImage/getImages into getImagesForMemo
- Remove images field from content schema
```

## 必須の flag

- `--draft`：どの PR も draft で始める
- `--assignee kkhys`

## 作成したあと

`gh pr create` が返した PR の URL を、ユーザーがそのまま開ける形で表示する。
