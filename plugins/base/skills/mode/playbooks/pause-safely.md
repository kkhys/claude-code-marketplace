# Pause safely

きれいに止めることはあなたのもの。何も知らない agent がそこから再開できる checkpoint を残す。止めるために、取り消せない操作をしない。パスはどれも入口のスキルのディレクトリから。

はっきり頼まれたときだけ使う（「途中で止めたい」「あとで続ける」「いったん止めて」）。「続けて」「寝るので続けて」「止まらないで」では止まらない。

1. 安全な境目で止まる。今の 1 段を終えるか、取り消す。新しいことを始めない。自分が始めた subagent と background の command を止める。
2. すでに出ている PR がなければ、PR も push もしない。出ている PR があるときだけ、3 の commit を通常の push で送る。
3. 作業を残す。`git status --short` を見て、commit していない編集がなければ何もしない。あれば、その repository の CLAUDE.md にある test と lint を走らせ、結果で分ける。default branch にいるなら、先に `playbooks/opening-a-pr.md` の「branch」を行う。

   | test と lint | 残し方 |
   | --- | --- |
   | 通る | 今の branch に `wip:` で始まる commit を 1 つ作る |
   | 落ちる、走らせられない | commit しない。落ちる状態の commit は作らない決まりだ。`git stash push --include-untracked -m "wip: <branch>"` で退避し、落ちている test を resume note に書く |
4. resume note を会話の外に書く。`bash <入口のスキルのディレクトリ>/scripts/progress-note.sh --request "<依頼の原文>" --end <full|draft|commit> --stage "<手順書と段>" --done "<済んだことと証拠>" --next "<再開の最初の一手>" --gotcha "<落とし穴>"` を実行する（途中で足された指示があれば、1 つずつ `--added`）。同じファイルを上書きし、パスを出力する。22 行を超えると落ちる。show-me-your-work の記録があれば、中身を重ねて書かずに、そのパスを指す。

resume note の形。入口の `rules.md` の進行メモも同じ形で、同じファイルだ。見出しと順番は script が書く。

```
# <owner>/<repository> <branch>
## 依頼
## 途中で足された指示
## 今の段
## 済んだことと証拠
## 次の一手
## PR と head
## 落とし穴
```

「依頼」はユーザーの原文。「今の段」は手順書の名前と段の番号。「済んだことと証拠」は、実行した command と、出力を書き出したファイルやアーティファクトの名前。diff は貼らない。「PR と head」は script が git と gh から読む。「落とし穴」は、分かった癖と、まだ頭の中にしかないこと。

報告：loop のどこにいるか、disk にあるものと、まだ頭の中にしかないもの（パスで書く。diff は貼らない）、作った commit と、tree がきれいか、再開したときの最初の一手。これは一時停止で、最後の報告ではない。
