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

空なら現在の branch の PR（`gh pr view`）。ユーザーが「一連の stacked pr」と言ったら、渡された PR から一連を集める：

```bash
gh pr view <number> --json number,baseRefName,headRefName
gh pr list --state open --limit 100 --json number,baseRefName,headRefName
```

`baseRefName` は trunk に着くまで下へたどる。`headRefName` は、それを base に使う open な PR があるかぎり上へたどる。layer を下から順に review する。verdict block は一連全体で 1 つにし、各 finding に PR 番号を書く。

## review

Skill tool で `code-review` スキルを、PR 番号を対象に呼ぶ（stack は `--stack`）。`--comment` と `--fix` は付けず、`max` と `ultra` は使わない。別の repository の PR なら、その clone の中で呼ぶ。`code-review` が一覧になければ、自分で `gh pr diff` を読む。`pr-review-toolkit` が入っていれば、エラー処理の変更に `silent-failure-hunter`、テストの変更に `pr-test-analyzer` を補助に出してよい。review の finding は下の block の材料になる。二重には出力しない。

人の PR を頼まれて、検証から判定の送信まで行うときは、`${CLAUDE_SKILL_DIR}/../mode/playbooks/reviewing-a-pr.md` がこのスキルを呼ぶ。その手順の中では、verdict block はその 7 で出す。

判定の前に、diff の先を読む。

- signature、戻り値、振る舞いが変わった function のすべての caller（変更は、触っていない code を壊す）
- test
- project が想定する負荷を知るための README や deploy config。1 人がスクリプトを実行するのか、多数のユーザーや process が同時に動くのか

規模はその負荷に照らして判断し、どちらを想定したかを書く。

finding として残すのは、具体的な case があるものだけ。「この入力や状況が、この誤った結果につながる」と言える形だ。それも、該当の行を読み直し、caller が実在する、値が本当に空になりうる、code が本当に使われていない、と確かめたものにかぎる。case がなければ finding もない。

範囲は PR 自身の diff。触られたファイルに前からある問題は、指摘 の下に 既存 と印を付けて 1 行で書き、判定には決して数えない。

## verdict block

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

各 section を決める規則。

- 判定 が approve 相当 になるのは、再現可能なバグ が なし で、`[critical]` が残っていないときだけ。決め手になった項目を名指しする。
- bug が 再現可能 と言えるのは、人が code を変えずに実行できる手順を示せるときだけ。何を開き、何を click し、DevTools の console に何を貼るか。何が表示され、本来は何が表示されるべきか。repository に deploy 済みの preview 環境があればそれを優先し、次に local。具体的な手順にたどり着けなければ、作り上げずに 再現手順は未確認 と書く。
- 重箱（naming、style、comment の言い回し、任意の refactor）は一切載せない。finding として残すのは、ユーザーにとっての振る舞い、正しさ、security、performance を変えるものだけ。
- 各 指摘 は、3 つの部分を 1〜2 行で書く。case を伴う問題、効く最小の修正（code を消す修正を優先）、放置すると起きること。
- デグレ には、diff が触る既存の振る舞いと、それがまだ成り立つかを書く。feature flag の裏にあるなら、flag のない tenant に何が見えるかを書く。PR が production に向けて merge されるなら、何が production に届くかを書く。安全の根拠の事実を 1 つ挙げ、動かして確かめたのか、行を指しただけなのかを書く。
- 手動テスト：レビュアーが確かめる振る舞い 1 つにつき checkbox 1 つ、1 行ずつ、1〜3 項目。click で済むなら console は使わない。
- 未確認 には、重要なのに読めなかったもの、動かせなかったものを書く。別の repository にある caller、production の data が要る経路など。もっと読めば確かめられた finding を、ここに隠してはならない。

GitHub への投稿は、ユーザーが求めたときか、上の `reviewing-a-pr.md` の手順の中だけ。そのときは `posting-pr-review` が 指摘 の項目を運ぶ。
