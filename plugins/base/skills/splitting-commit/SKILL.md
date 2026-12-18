---
name: splitting-commit
description: commit していない大きな変更を、意味のまとまりごとの commit に分け、review しやすく bisect できる履歴にする。
when_to_use: >-
  変更が複数の concern にまたがるときは必ず使う。"コミット分割"、
  "コミットを分けて"、"split commits"。publishing-pr の一部としても。concern が
  1 つなら formatting-commit へ直接進む。
allowed-tools:
  - Bash(git:*)
  - Read
---

# Splitting Commits

commit していない変更を、それぞれが論理的な concern を 1 つだけ表す commit の列に分ける。目指すのは、レビュアーが物語として追え、`git bisect` と `git revert` がきれいに働く履歴だ。

## 現在の変更

- Status: !`git status --short`
- Diff summary: !`git diff HEAD --stat`

## いつ分けるか

変更が複数の concern にまたがるなら分ける。concern は意図の単位だ。bug fix、feature、refactoring、dependency の更新。変更が "and" なしで Conventional Commits の subject 1 行に収まるなら、concern は 1 つ。分けずに `formatting-commit` で直接 commit する。

分けすぎない。1 つの feature のために関連する 3 ファイルを変えたなら、commit は 3 つではなく 1 つ。12 ファイルに及ぶ rename も 1 つ。問いはいつも「レビュアーはこれらを一緒に見たいか、別々に見たいか」だ。

## 手順

### 1. 見渡す

上に注入された状態で、どのファイルが変わったかが分かる。まとめる前に diff 全体を読む：

```bash
git diff HEAD
```

分け方を考える前に、すべての変更について、何をしているか、なぜかを理解する。

### 2. 計画する

別々の concern を見つけ、ファイルをそれぞれに割り当てる。stage する前に plan を書き出す。順番の誤りに早く気づけ、列全体を考えられる。

考えること：

- 依存：utility や infrastructure の変更は、それを使う feature より前。schema は、それを読む code より前
- review のしやすさ：レビュアーは commit を順に読む。前の commit が後の commit の context を作るようにする
- revert のしやすさ：どの commit を 1 つ `git revert` しても、ほかが壊れないか。壊れるなら、それらの変更は同じ commit に入れる

1 つのファイルが複数の concern に関わるなら、主な concern に入れる。ファイル単位できれいに分けるほうが hunk 単位の stage より確実で、ほとんどの場合それで足りる。

### 3. 実行する

group ごとに、依存の順で：

```bash
git add <file1> <file2> ...
git diff --cached --stat
git diff --cached
```

stage したら `formatting-commit` を呼んで message を作り、commit する。次の group でも繰り返す。

### 4. 確かめる

```bash
git log --oneline origin/main..HEAD
```

log が筋の通った物語として読めること。おかしければ `git reset --soft HEAD~N` して分け直す。

## 分け方のパターン

| 状況 | commit 数 | 理由 |
|---|---|---|
| feature とその test | 1 | test は feature を検証する。同じ concern |
| feature と、途中で見つけた無関係な bug fix | 2 | 依存のない独立した concern |
| refactor と、その上に作った feature | 2（refactor が先） | feature は refactor に依存する。分けると refactor を単独で review できる |
| bug fix と、その bug を表面化させた feature | 2（fix が先） | fix は単独で価値があり、cherry-pick が要ることがある |
| dependency の更新と、新しい API に合わせた code | 1 | 切り離せない。更新なしでは古い code が壊れる |
| config と、新しい config を使う code | 密に結合していれば 1、config が単独で役立つなら 2 | config が単独で成り立つかで決める |
| rename/move と logic の変更 | 2（rename が先） | 純粋な rename はきれいな diff になる。logic の変更を混ぜると埋もれる |

## 避けるパターン

- concern ではなくファイルで分ける：意図の見えない、まとまりのない commit になる
- test を実装から切り離す：test が feature を検証するなら、一緒に出す
- ある feature の文脈でしか意味をなさない変更のために "cleanup" commit を作る
- 些細な変更を分けすぎる：typo の修正と import の整理は、2 つではなく 1 つの `chore` commit にする
