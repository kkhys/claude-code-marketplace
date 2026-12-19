---
name: creating-stacked-pr
description: 作業を、依存する PR の stack に分けるべきかを判断し（既定は単一の PR）、layer を設計して gh-stack CLI で stack を作る。
when_to_use: >-
  stacked PR や PR の分割が話に出たら必ず使う。"スタックPR"、"PR分割"、
  "PRを分けて"、"gh stack"。大きくなりすぎた branch を分けるとき、単一の PR で
  よいかの確認にも。
argument-hint: "[task description | split current branch]"
allowed-tools:
  - Bash(gh:*)
  - Bash(git:*)
  - Read
  - Edit
  - Write
  - Glob
  - Grep
  - Skill
---

# Creating Stacked PRs

## 作業

$ARGUMENTS

空なら、いま議論している作業や branch を評価する。

stack は、1 つの大きな変更を、依存する PR の鎖に分けたものだ。各 PR は自分の layer の diff だけを見せる。作業は必ず verify → design → build の順に進める。要は verify の判定で、既定の答えは「単一の PR」。レビュアーに要らなかった stack は、得より損が大きい。

## Phase 1 — verify：この作業は stack にすべきか

判定の基準は 1 か所にある。手順書 `${CLAUDE_SKILL_DIR}/../mode/playbooks/opening-a-pr.md` の「PR」の、「stack にする」と「1 つの PR にする」だ。まずそこを読み、concern を洗い出して当てはめる。concern は refactoring、feature、schema の変更のような意図の単位で、手順書の「commit の分割」が commit を分けるときと同じ単位だ。意味の境界がない layer は数えない（ファイルの数で分けるのは、concern で分けることではない）。

`gh stack --help` が失敗するなら、1 つの PR にして、そう報告する。

git に触る前に、判定と理由を述べる。"3 dependent concerns, ~800 lines → stack of 3" や "single concern → normal PR" のように。stack にしないものは、手順書の「commit」と「PR」に渡す。

## Phase 2 — layer を設計する

- 依存の順：共有の type、schema、utility が下。API、UI、integration が上。layer の code が使えるのは、自分の layer とそれより下だけ。
- 1 layer に 1 concern。test は、検証する code と一緒に出す。どの layer も、自分より下の layer だけで compile でき、test が通ること。CI は PR ごとに走る。
- 2〜4 layer、それぞれおおよそ 100〜400 行の変更。4 を超えるなら、たいてい feature が 2 つあり、stack も 2 つになる。行数より意味の境界を優先する。
- branch 名は手順書の「branch」に従い、layer ごとに type を付ける。stack は `refactor/extract-validation → feature/add-profiles → docs/document-profiles` のように読める。

何かを作る前に plan を見せ、承認を待つ：

```
Stack plan (bottom → top, base: main):
1. refactor/extract-validation — pull validation helpers out of handlers (~150 lines)
2. feature/add-profile-model   — Profile model + storage + tests (~200 lines)
3. feature/add-profile-api     — API endpoints using the model + tests (~250 lines)
```

## Phase 3 — build

`gh stack` のコマンドはすべて `gh-stack` skill から取る。最初のコマンドの前に呼ぶ。非対話の形（`init <branch>`、`add <branch>`、`submit --auto`、`view --json`）、exit code、rebase の conflict からの復旧、commit が混ざった既存の branch を分ける手順がそこにある。skill がなければ `gh stack --help` を読む。

下から順に実装する。`gh stack init <branch-1>`、手順書の「commit」で layer 1 を commit、`gh stack add <branch-2>`、と続ける。下の layer に属する変更は、その layer で commit する（`gh stack checkout`、commit、`gh stack rebase --upstack`）。上の branch に残すと、間違った PR に入る。既存の branch を分ける前に、安全のための ref を残す：`git branch backup/<name>`。

## Phase 4 — submit して、プロジェクトの規約を当てる

`gh stack submit --auto` は、すべての branch を push し、commit から作った title で draft PR を開く。すぐに `gh pr edit` で、各 PR を手順書の「PR」（title の形式、type、body、assignee）に合わせる：

```bash
gh pr edit <number> --title "[main] refactor: extract validation helpers" --add-assignee kkhys
```

手順書の「PR」に加えて、stack に固有の規則が 2 つある。

- title の角括弧には、PR の直接の親ではなく stack の base（`[main]`）を書く。GitHub はどの PR も stack の base に対して評価し、一部が merge されると向き先を付け替える。だから `[main]` は stack があるあいだずっと正しい。
- 各 PR の type と body は、自分の layer だけを扱う。`## Verification` も、その layer で実行したものを書く。全体は stack map が見せているので、body ごとに繰り返さない。

最後に、すべての PR の URL を下から上へ、1 行ずつ並べる。

## fallback：stacked PR が使えないとき

`gh stack submit` が 9 で終了したら（repository でこの機能が有効でない）、同じ layer で手動の鎖を作る。各 branch を push し、`[main]` の title で `gh pr create --base <branch below> --draft --assignee kkhys` を実行する。失われるものを伝える。stack map がない、まとめて merge できない、merge のたびに次の PR を手で main に向け直す必要がある（merge 済みの head branch を消した場合を除く）。機能が有効になったら、`gh stack link <b1> <b2> ...` でその鎖をそのまま stack にできる。
