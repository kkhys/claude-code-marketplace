---
name: posting-pr-review
description: post-pr-review.sh で、review comment を GitHub の PR に PENDING review として投稿する。severity tag 付き、各 1〜2 行、実質的な finding のみ。
when_to_use: >-
  code review（pr-review-toolkit:review-pr などの review agent）を終えて
  feedback を出すとき。review comment を PR に投稿するときは必ず使い、
  GitHub の review API を直接呼ばない。
allowed-tools:
  - Bash(gh:*)
  - Bash(git:*)
  - Bash(jq:*)
  - Bash(cat:*)
  - Bash(mktemp:*)
  - Bash(rm:*)
  - Bash(bash:*)
  - Read
---

# Post PR Review as PENDING

構造化した review comment を、GitHub の PR に PENDING review として投稿する。review は必ず PENDING で作り、APPROVE や REQUEST_CHANGES にはしない。すぐ submit すると、ユーザーが GitHub で comment を確かめて直す前に、PR の作者へ通知が届く。

## PR の状況

!`gh pr view --json number,title,url 2>/dev/null || echo "No open PR found for the current branch"`

## 前提

現在の session の review 結果が要る。使える出どころ：

- `pr-review-toolkit:review-pr` や同種の review agent の出力
- ユーザーが手で渡した review の finding

session に review の data がなければ、ユーザーにこう伝える：

> セッション内にレビュー結果が見つかりません。先にレビューを実行するか、レビュー内容を提供してください。

## 投稿するもの

ユーザーにとっての振る舞い、正しさ、security、performance を変える finding だけ。naming、style、comment の言い回し、任意の refactor、称賛は入れない。ユーザーが網羅的な feedback を求めたときだけ、`[nit]` と `[praise]` の tag を使える。

## severity tag

どの comment も severity tag だけの行で始め、続けて本文を 1〜2 行、レビュアーの平易な日本語で書く。前置きも diff の言い直しも書かない。

| Tag | 意味 |
|---|---|
| `[critical]` | bug、security、data の消失。merge 前に必ず直す |
| `[warning]` | logic の誤り、performance、edge case。直すべき |
| `[question]` | 意図が不明。返信が必要 |
| `[suggestion]` | 具体的なよりよい方法。たいてい suggestion block を付ける |

```
[warning]
This catch block swallows the error silently. Consider logging or re-throwing.
```

## Attribution

スクリプトが review の summary と各 comment の先頭に `[from Claude Code]` を付けるので、1 行目は `[from Claude Code] [warning]` になる。body は marker なしで書く。agent の feedback と人のレビュアーの feedback は重みが違う。PR の作者が見分けられるようにするための印だ。

## suggestion block

修正が具体的で小さいなら、GitHub の suggestion block を使う。PR の作者が 1 click で適用でき、review の cycle がかなり速くなる。

````
[warning]
`TECM-**` is shell glob notation, not a regex.

```suggestion
const match = branchName.match(/TECM-[0-9]+/);
```
````

- suggestion block は、comment を付けた行をそっくり置き換える
- 複数行の suggestion は、`start_line` と `line` で範囲を決める
- 置き換えにあいまいさがないときだけ使う。構造の書き換えには使わない

## 手順

### 1. finding を集めて検証する

各 finding から次を取り出す。

- ファイルの path（repo の root からの相対）
- 行番号
- severity tag
- comment の body（あれば suggestion block を含む）

`gh pr diff` で、各 comment の行番号が PR の diff の中にあると確かめる。GitHub の API は diff の外の行への comment を拒否するので、この検証は必須だ。

diff の外の行の扱い：

- 同じファイルのいちばん近い変更行に付け、実際の行番号を body に書く
- そのファイルに diff 上の変更がなければ → 手順 3 で PR 全体への comment として投稿する

### 2. PENDING review を投稿する

payload の JSON を作り、スクリプトに渡す。

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/post-pr-review.sh" /path/to/payload.json
```

payload：

```json
{
  "body": "Review summary (optional)",
  "comments": [
    {
      "path": "src/example.ts",
      "line": 42,
      "body": "[warning]\nThis catch block swallows errors silently."
    },
    {
      "path": "src/utils.ts",
      "start_line": 10,
      "line": 15,
      "body": "[suggestion]\nExtract this into a helper.\n\n```suggestion\nconst result = extractHelper(input);\n```"
    }
  ]
}
```

field：

- `path`：repo の root からの相対 path（必須）
- `line`：diff の中の行番号（必須）
- `body`：severity tag で始まる comment（必須）
- `side`：`RIGHT`（既定、新しい code）または `LEFT`（削除された code）
- `start_line` / `start_side`：複数行の comment 用（任意）

### 3. 全体への comment を投稿する

diff にないファイルを指す finding は、PR 全体への comment として投稿する。ここでは誰も marker を付けないので、自分で入れる：

```bash
gh pr comment --body "[from Claude Code] [severity]
Comment about non-diff code..."
```

### 4. 報告

投稿したら、severity ごとの件数と PR の URL を日本語で報告する：

> PENDING レビューを投稿しました。
>
> - [critical]: 1 件
> - [warning]: 3 件
> - [suggestion]: 2 件
>
> PR で確認して送信してください: https://github.com/owner/repo/pull/123
