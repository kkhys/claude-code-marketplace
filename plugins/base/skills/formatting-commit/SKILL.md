---
name: formatting-commit
description: git commit を Conventional Commits 形式にする。scope の規約（この marketplace では plugin 名）と、amend か新しい commit かの判断（既定は新規、レビュー中は必ず新規）を含む。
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

既定は新しい commit。amend してよいのは次のすべてが成り立つときだけである。
直前の commit がまだ push されていない、変更がその commit の fixup（typo、
入れ忘れた file）である、別の commit にするとノイズになる。

レビュー中は必ず新しい commit にする。fix の round ごとに 1 つ、その round で
変えた範囲だけを含め、普通に push する。push 済みの commit を amend すると
force-push になり、既存の review comment が行から外れ、レビュアーが自分の
指摘が反映されたかを確かめるための round ごとの diff が消える。

複数の既存 commit を整理し直すのは `splitting-commit` の仕事で、ここで手動の
rebase はしない。

## Message

```
<type>(<scope>): <description>
```

type は主な意図で選ぶ。`feat` `fix` `refactor` `perf` `test` `docs` `style`
`build` `ci` `chore` のいずれか。test 付きの機能追加は `feat`、ついでの
refactoring を含む bug fix は `fix`。

scope は codebase 内の領域。この marketplace では plugin 名
（`feat(base): …`、`chore(mcp): …`）。省略するのは root の横断的な変更の
ときだけ。ほかの repository にはそれぞれの scope の慣習があるので、直近の
log を読む。

subject は命令形、小文字、末尾に period なし、50 文字未満。変更が自明で
ないときは body に理由を書く。何をしたかは subject がすでに言っている。
type の後ろの `!` は breaking change を表す。

## 手順

1. 注入された状態を確認する。branch だけの commit が必要なときは
   `git log --oneline origin/main..HEAD` で見られる
2. file を指定して stage する。何を入れるかを意識して選ぶ
3. commit し、`git log -1 --stat` で確かめる
