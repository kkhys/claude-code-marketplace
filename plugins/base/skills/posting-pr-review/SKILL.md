---
name: posting-pr-review
description: post-pr-review.sh で、review を GitHub の PR に PENDING review として投稿する。本文と行ごとの comment はバッジ付きの決まった形で、長さと見た目を script が確かめる。実質的な finding のみ。
when_to_use: >-
  code review（code-review スキルなど）を終えて feedback を PR に載せるとき。
  review comment を PR に投稿するときは必ず使い、GitHub の review API を
  直接呼ばない。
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

このスキルは review を PENDING で作るところまで。送信するかは `${CLAUDE_SKILL_DIR}/../mode/playbooks/reviewing-a-pr.md` の 9 が決める。その手順の外では、ユーザーが GitHub で読んで submit する。

## PR の状況

!`gh pr view --json number,title,url 2>/dev/null || echo "No open PR found for the current branch"`

スクリプトは現在の branch から PR を特定する。人の PR なら、`gh pr checkout` した worktree の中で実行する。

投稿するのは、この session の review 結果（`code-review` スキルの出力を自分で確かめたもの、ユーザーが渡した finding）。無ければ、先に review を実行するか内容を渡すようユーザーに伝えて止まる。

## 投稿するもの

ユーザーにとっての振る舞い、正しさ、security、performance を変える finding だけ。naming、style、comment の言い回し、任意の refactor、称賛は入れない。

文面は `${CLAUDE_SKILL_DIR}/../mode/playbooks/review-format.md` の形にする。書く前に Read で読む。本文は `${CLAUDE_SKILL_DIR}/references/review-approve.md` か `${CLAUDE_SKILL_DIR}/references/review-request-changes.md` を写して埋める。

どの comment も、バッジだけの行、空行、文の順に書く。種類は 3 つで、バッジの右側が示す。

| 判定 | 意味 |
|---|---|
| `needs fix` | 直すまで承認しない。実行で再現できた指摘。特に重いものだけ、1 文目の頭に `[critical]` を付ける |
| `question` | 答えがほしい。確かめきれなかったことを言い切らないために使う。1 つの review に 2 件まで |
| `optional` | 直さなくても承認する。1 つの review に 1 件まで |

修正が具体的で小さく（1〜3 行）、置き換えにあいまいさがないなら、GitHub の suggestion block を付ける。block は comment を付けた行をそっくり置き換える（複数行は `start_line` と `line` で範囲を決める）。

payload に `"attribution": "badge"` を足す。本文とすべての comment にバッジがあれば、script は `[from Claude Code]` を付けずに投稿する。バッジがその代わりになる。1 つでも欠けていれば、今までどおり全部に marker を付ける。

## 手順

1. `gh pr diff` で、各 finding の行が PR の diff の中にあると確かめる。GitHub の API は diff の外の行への comment を拒否する。diff の外の行は、同じファイルのいちばん近い変更行に付け、実際の行番号を body に書く。そのファイルに diff 上の変更がなければ、行ごとの comment にせず、本文の `## Findings` に `path:line` と件名で載せ、中身（何が起きるか、直す方向、再現の command）を本文の折りたたみ `<details><summary>Outside the diff (N)</summary>` に 1 件 2 文以内で書く

2. payload の JSON を作り、スクリプトに渡す。

   ```bash
   bash "${CLAUDE_SKILL_DIR}/scripts/post-pr-review.sh" /path/to/payload.json
   ```

   ```json
   {
     "attribution": "badge",
     "body": "![Claude Code needs fix](https://img.shields.io/badge/Claude_Code-needs_fix-d73a49?style=flat-square)\n\n1 分 5 秒が `1:05` と表示されるよう修正をお願いします。\n\n## Findings\n\n- `src/duration.ts:7` 秒が 1 桁のときに 0 で埋まらない",
     "comments": [
       {
         "path": "src/duration.ts",
         "line": 7,
         "body": "![Claude Code needs fix](https://img.shields.io/badge/Claude_Code-needs_fix-d73a49?style=flat-square)\n\n65000 ms を渡すと `1:5` が返り、利用者には 1 分 50 秒に見えます。\n秒を 2 桁に埋めてください。\n\n```suggestion\n  return formatClock(minutes, seconds);\n```"
       }
     ]
   }
   ```

   `path` は repo の root からの相対。削除された行に付けるときは `"side": "LEFT"`（複数行なら `start_side` も）。

3. script が失敗したら、何も投稿されていない。挙げられた場所（`body`、`comments[n]`）を、削るか `<details>` に入れて直し、2 をやり直す。失敗するのは、本文が折りたたみの外で 12 行、comment が 4 文を超えたとき、見た目の決まり（バッジの行にほかの文字、`##` 以外の見出し、太字、入れ子の箇条書き、折りたたみの外の表）に反したとき、`question` が 3 件以上か `optional` が 2 件以上のとき。足りない空行は script が足す

4. 種類ごとの件数と PR の URL を報告する。`reviewing-a-pr.md` の中でなければ、PR で確かめて submit するのはユーザーだと伝える
