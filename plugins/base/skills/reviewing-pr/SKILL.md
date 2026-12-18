---
name: reviewing-pr
description: PR または stacked PR を review し、決まった verdict block で締める。approve 相当か、再現可能な bug、指摘、デグレ、手動 test の一覧。
when_to_use: >-
  review のために PR の URL を渡されたら必ず使う。"レビューして"、"approve 相当？"、
  "デグレの可能性は？"、"review this PR"。review comment の修正
  （fixing-review-comments）と CI の監視（babysitting-pr）は対象外。
argument-hint: "[PR URL or number, or the bottom PR of a stack]"
allowed-tools:
  - Skill
  - Agent
  - Bash(gh:*)
  - Bash(git:*)
  - Read
  - Grep
  - Glob
---

# Reviewing a PR

## 対象

$ARGUMENTS

空なら現在の branch の PR（`gh pr view`）。ユーザーが「一連の stacked pr」と
言ったときは、渡された PR から一連を集める：

```bash
gh pr view <number> --json number,baseRefName,headRefName
gh pr list --state open --limit 100 --json number,baseRefName,headRefName
```

`baseRefName` を trunk に着くまで下へたどり、`headRefName` を、別の open な
PR がそれを base に使っているかぎり上へたどる。layer を下から順に review
する。verdict block は一連全体で 1 つとし、各 finding に PR 番号を書く。

## Review

plugin が入っていれば、Skill tool で `pr-review-toolkit:review-pr <url>` を
呼ぶ。なければ自分で `gh pr diff` を読み、code-reviewer と
silent-failure-hunter の agent があれば出す。review の finding は下の block
の材料になる。二重に出力しない。

そのあと、判定する前に diff の先を読む。signature、戻り値、振る舞いが
変わった function のすべての caller（変更は、触っていない code を壊す）、
test、そして project が想定する負荷を知るための README や deploy config。
1 人がスクリプトを実行するのか、多数のユーザーや process が同時に動くのか。
規模はその負荷に照らして判断し、どちらを想定したかを書く。

finding が残るのは、具体的な case があるときだけである。この入力や状況が、
この誤った結果につながる、という形。そして該当の行を読み直したあとに
かぎる。caller が実在する、値が本当に空になりうる、code が本当に使われて
いない、と確かめる。case がなければ finding もない。

範囲は PR 自身の diff である。触られた file に前からある問題は、指摘 の下に
既存 と印を付けて 1 行で書き、判定には決して数えない。

## Verdict block

必ずこれで終える。日本語で、見出しは一字一句このまま：

```markdown
## 判定
approve 相当 / 要修正 — 決め手を 1 行

## 再現可能なバグ
- `path:line` — 症状。再現: <手順>
（なければ「なし」）

## 指摘（重箱を除く）
- [critical|warning] `path:line` — 問題（どの入力で何が起きるか）。修正: 最小の直し方。放置すると: 起きること

## デグレ・影響範囲
- 想定した負荷:
- 既存動作:
- feature flag 外:
- main マージ後の本番影響:

## 手動テスト
- [ ] 1 行で 1 ケース

## 未確認
- 読めなかった・動かせなかったもの（なければ「なし」）
```

各 section を決める規則：

- 判定 が approve 相当 になるのは、再現可能なバグ が なし で、`[critical]`
  が残っていないときだけ。決め手になった項目を名指しする。
- bug が 再現可能 なのは、人が code を変えずに実行できる手順を示せるとき
  だけ。何を開き、何を click するか、DevTools の console に何を貼るか、
  何が表示され、本来は何が表示されるべきか。repository に deploy 済みの
  preview 環境があればそれを優先し、次に local。具体的な手順にたどり
  着けないときは、作り上げずに 再現手順は未確認 と書く。
- 重箱（naming、style、comment の言い回し、任意の refactor）は一切
  載せない。finding が残るのは、ユーザーにとっての振る舞い、正しさ、
  security、performance を変えるときだけ。
- 各 指摘 は、3 つの部分を 1〜2 行で書く。case を伴った問題、効く最小の
  fix（code を消す fix を優先）、そのままにすると何が起きるか。
- デグレ には、diff が触る既存の振る舞いと、それがまだ成り立つかを書く。
  feature flag の裏にあるときは、flag のない tenant に何が見えるかを書く。
  PR が production に向けて merge されるときは、何が production に届くかを
  書く。
- 手動テスト：レビュアーが確かめるべき振る舞い 1 つにつき checkbox 1 つ、
  1 行ずつ、1〜3 項目。click で済むなら console は使わない。
- 未確認 には、重要だったのに読めなかった、または動かせなかったものを
  書く。別の repository にある caller、production の data が要る経路
  など。さらに読めば確認できたはずの finding を、ここに隠してはならない。

GitHub への投稿は、ユーザーが求めたときだけ行う。その場合は
`posting-pr-review` が 指摘 の項目だけを運ぶ。
