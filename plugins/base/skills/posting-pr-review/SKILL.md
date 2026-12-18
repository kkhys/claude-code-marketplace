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

review は必ず PENDING で作り、APPROVE や REQUEST_CHANGES にはしない。すぐ submit すると、ユーザーが GitHub で comment を確かめて直す前に、PR の作者へ通知が届く。

## PR の状況

!`gh pr view --json number,title,url 2>/dev/null || echo "No open PR found for the current branch"`

投稿するのは、この session の review 結果（review agent の出力か、ユーザーが渡した finding）。無ければ、先に review を実行するか内容を渡すようユーザーに伝えて止まる。

## 投稿するもの

ユーザーにとっての振る舞い、正しさ、security、performance を変える finding だけ。naming、style、comment の言い回し、任意の refactor、称賛は入れない。ユーザーが網羅的な feedback を求めたときだけ、`[nit]` と `[praise]` の tag を使える。

どの comment も severity tag だけの行で始め、続けて本文を 1〜2 行、レビュアーの平易な日本語で書く。

| Tag | 意味 |
|---|---|
| `[critical]` | bug、security、data の消失。merge 前に必ず直す |
| `[warning]` | logic の誤り、performance、edge case。直すべき |
| `[question]` | 意図が不明。返信が必要 |
| `[suggestion]` | 具体的なよりよい方法。たいてい suggestion block を付ける |

修正が具体的で小さく、置き換えにあいまいさがないなら、GitHub の suggestion block を付ける。block は comment を付けた行をそっくり置き換える（複数行は `start_line` と `line` で範囲を決める）。

スクリプトが review の summary と各 comment の先頭に `[from Claude Code]` を付けるので、body は marker なしで書く。

## 手順

1. `gh pr diff` で、各 finding の行が PR の diff の中にあると確かめる。GitHub の API は diff の外の行への comment を拒否する。diff の外の行は、同じファイルのいちばん近い変更行に付け、実際の行番号を body に書く。そのファイルに diff 上の変更がなければ、手順 3 に回す

2. payload の JSON を作り、スクリプトに渡す。

   ```bash
   bash "${CLAUDE_SKILL_DIR}/scripts/post-pr-review.sh" /path/to/payload.json
   ```

   ```json
   {
     "body": "Review summary (optional)",
     "comments": [
       {
         "path": "src/example.ts",
         "line": 42,
         "body": "[warning]\nこの catch は error を握りつぶしています。log するか再 throw してください。"
       },
       {
         "path": "src/utils.ts",
         "start_line": 10,
         "line": 15,
         "body": "[suggestion]\nhelper に切り出せます。\n\n```suggestion\nconst result = extractHelper(input);\n```"
       }
     ]
   }
   ```

   `path` は repo の root からの相対。削除された行に付けるときは `"side": "LEFT"`（複数行なら `start_side` も）。

3. diff にないファイルを指す finding は、PR 全体への comment として投稿する。ここでは誰も marker を付けないので、自分で入れる：

   ```bash
   gh pr comment --body "[from Claude Code] [severity]
   ..."
   ```

4. severity ごとの件数と PR の URL を報告し、PR で確かめて submit するのはユーザーだと伝える
