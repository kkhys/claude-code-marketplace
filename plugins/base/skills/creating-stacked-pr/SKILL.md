---
name: creating-stacked-pr
description: 作業を依存する PR の stack にすべきかを判断し（既定は単一の PR）、layer を設計して gh-stack CLI で stack を作る。
when_to_use: >-
  stacked PR や PR の分割に触れられたら必ず使う。"スタックPR"、"PR分割"、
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

## Task

$ARGUMENTS

空なら、議論中の task や branch を評価する。

stack とは、1 つの大きな変更を、依存する PR の鎖に分けたものである。各 PR
は自分の layer の diff だけを見せる。作業は必ず verify → design → build の
順に進む。肝心なのは verify の判定で、既定の答えは「単一の PR」である。
レビュアーに必要のなかった stack は、節約より出費のほうが大きい。

## Phase 1 — Verify：この task は stack にすべきか

concern を見つける。refactoring、feature、schema の変更。`splitting-commit`
が commit の単位で使うのと同じ単位である。

stack にするのは、次のすべてが成り立つときだけ：

- concern が 2 つ以上あり、後のものが前のものに依存する（API の前に
  schema、それを使う feature の前に refactor）
- 合わせた diff が、一度に見るには大きすぎる。おおよそ 400 行以上の変更、
  またはレビュアーが混在する（backend と frontend）
- 各 layer が単独で review できる。レビュアーが feature を見ずに refactor
  を approve できる

それ以外は 1 つの PR にする。何 file に触っても concern が 1 つのもの。
互いに独立した concern（stack ではなく別々の PR）。diff の合計が小さい
もの（60 行の layer 2 つは手間が増えるだけ）。意味の境界がない layer
（file の数で分けるのは、concern で分けることではない）。

git に触る前に、判定とその理由を述べる。"3 dependent concerns, ~800 lines
→ stack of 3" や "single concern → normal PR" のように。stack にしない
ものは、通常の commit / PR の流れに渡す。

## Phase 2 — Layer を設計する

- 依存の順：共有の type、schema、utility が下。API、UI、integration が上。
  ある layer の code は、自分の layer とそれより下の layer だけを使う。
- 1 layer に 1 concern。test は、それが検証する code と一緒に出す。どの
  layer も、自分より下の layer だけがある状態で compile でき、test が通る
  こと。CI は PR ごとに走るからである。
- 2〜5 layer、それぞれおおよそ 100〜400 行の変更。6 を超えるなら、たいてい
  feature が 2 つあり、stack も 2 つである。行数より意味の境界を優先する。
- branch 名は `creating-branch-name` に従い、layer ごとにその type を
  付ける。stack は `refactor/extract-validation → feature/add-profiles →
  docs/document-profiles` のように読める。

何かを作る前に plan を見せ、承認を待つ：

```
Stack plan (bottom → top, base: main):
1. refactor/extract-validation — pull validation helpers out of handlers (~150 lines)
2. feature/add-profile-model   — Profile model + storage + tests (~200 lines)
3. feature/add-profile-api     — API endpoints using the model + tests (~250 lines)
```

## Phase 3 — Build

`gh stack` の command はすべて `gh-stack` skill から取る。最初の command の
前にそれを呼ぶ。そこに、非対話の形（`init <branch>`、`add <branch>`、
`submit --auto`、`view --json`）、exit code、rebase の conflict からの復旧、
commit が混ざった既存の branch を分ける手順がある。その skill がなければ、
extension を入れ（`gh extension install github/gh-stack`）、
`gh stack --help` を読む。

下から順に実装する。`gh stack init <branch-1>`、`formatting-commit` で
layer 1 を commit、`gh stack add <branch-2>`、と続ける。下の layer に属する
変更は、そこで commit する（`gh stack checkout`、commit、
`gh stack rebase --upstack`）。上の branch に残すと、間違った PR に入って
しまう。既存の branch を分ける前に、安全のための ref を残す：
`git branch backup/<name>`。

## Phase 4 — Submit して、プロジェクトの規約を当てる

`gh stack submit --auto` は、すべての branch を push し、commit から作った
title で draft PR を開く。すぐに `gh pr edit` で、各 PR を `creating-pr`
（title の形式、type、body、assignee）に合わせる：

```bash
gh pr edit <number> --title "[main] refactor: extract validation helpers" --add-assignee kkhys
```

`creating-pr` に加えて、stack に固有の規則が 2 つある：

- title の角括弧には、PR の直接の親ではなく、stack の base（`[main]`）を
  書く。GitHub はすべての PR を stack の base に対して評価し、部分的に
  merge されると向き先を付け替える。だから `[main]` は stack が存在する
  あいだずっと正しい。
- 各 PR の type と body は、自分の layer だけを扱う。全体は stack map が
  すでに見せているので、body ごとに繰り返さない。

最後に、すべての PR の URL を下から上へ、1 行ずつ並べる。

## Fallback：stacked PR が使えないとき

`gh stack submit` が 9 で終了した（repository でこの機能が有効でない）とき、
または extension を入れられないときは、同じ layer で手動の鎖を作る。各
branch を push し、`[main]` の title で `gh pr create --base <branch below>
--draft --assignee kkhys` を実行する。何が失われるかを伝える。stack map
がない、まとめての merge ができない、merge のたびに次の PR を手で main に
向け直す必要がある（merge 済みの head branch を消した場合を除く）。機能が
有効になったら、`gh stack link <b1> <b2> ...` でその鎖をそのまま stack に
できる。
