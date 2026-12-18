---
name: formatting-commit
description: git commit を Conventional Commits 形式にする。scope の規約（この marketplace では plugin 名）と、amend か新しい commit かの判断（既定は新規、review 中は必ず新規）を含む。
when_to_use: >-
  code の変更を commit するときは必ず使う。"コミットして"、"変更を記録"、
  "commit"、feat と fix の選択、amend か新しい commit かの判断。既定と違う
  規約なので、この skill なしでは推測できない。
allowed-tools:
  - Bash(git:*)
  - Read
---

# Formatting Commit

## 現在の状態

- Branch: !`git branch --show-current`
- Status: !`git status --short`
- Recent commits: !`git log --oneline -10`

## 新しい commit か amend か

既定は新しい commit。amend してよいのは、次がすべて成り立つときだけ。

- 直前の commit をまだ push していない
- 変更がその commit の fixup（typo、入れ忘れたファイル）
- 別の commit にするとノイズになる

review 中は必ず新しい commit にする。修正 1 回につき 1 つ、その回に変えた範囲だけを入れ、通常どおり push する。push 済みの commit を amend すると force-push になり、既存の review comment が行から外れ、レビュアーが指摘の反映を確かめる回ごとの diff も消える。

複数の既存 commit の整理は `splitting-commit` の仕事。ここで手動の rebase はしない。

## Message

```
<type>(<scope>): <description>
```

type は主な意図で選ぶ：`feat` `fix` `refactor` `perf` `test` `docs` `style` `build` `ci` `chore`。test 付きの機能追加は `feat`、ついでの refactoring を含む bug fix は `fix`。

scope は codebase 内の領域。この marketplace では plugin 名（`feat(base): …`、`chore(mcp): …`）。省略するのは root の横断的な変更だけ。ほかの repository では、直近の log から scope の慣習を読む。

subject は命令形、小文字、末尾の period なし、50 文字未満。変更が自明でなければ body に理由を書く（何をしたかは subject が言っている）。type の後ろの `!` は breaking change。

## 手順

1. 注入された状態を確かめる。branch だけの commit は `git log --oneline origin/main..HEAD` で見る
2. ファイルを指定して stage する。何を入れるかは選んで決める
3. commit し、`git log -1 --stat` で確かめる
