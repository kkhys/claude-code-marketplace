# Swarm

互いに独立した単位に分けられる大きな作業を、subagent に並列で割り振り、全員を待ち、1 つの報告にまとめる。結果をまとめるのも、検証するのも本体だ。パスはどれも入口のスキルのディレクトリから。

読むのは、同じファイルに触らない単位が 3 つ以上あるときだけ。2 つまでの作業、1 つの bug の修正、同じファイルに集まる変更は、本体が順に行う。

下の 4 段を todo に写してから始める。

1. 枠を決める。
   - 完了の述語と、swarm が返す成果物か報告を述べる。
   - 形を選ぶ。単位に分ける（partition）、同じ依頼で N 人を競わせる（race）、その両方。race を含むなら、起動の前に、選び方を `first pass`、`rank all`、`best-of` のどれかに決める。
   - 単位ごとに、触ってよいファイルを書き出し、2 つの worker に同じファイルがないことを一覧で確かめる。重なるなら、その 2 つを 1 つの単位にまとめるか、直列にする。
   - commit を検証や計測する worker には、正確な SHA を渡す。計測なら方法（標本の数、1 標本が何か、順番）も渡し、worker は両方を結果に書く。
2. 並べる。全員を 1 つの message で、Agent tool で起動する（`subagent_type: "general-purpose"`、モデルは指定しない）。
   - kickoff は入口の決まりどおり `worker.md` を読ませる行で始め、それだけで読める依頼にする：目的、範囲、自分の単位か race の持ち場、触ってよいファイル、確かめ方、報告する形。
   - ファイルを書く worker は `isolation: "worktree"` で起動する。同じ作業ツリーで、書く subagent を並行させない。worktree は default branch の先頭から分かれるので、kickoff に出発点の SHA（作業の branch の先頭）を書き、最初に `git reset --hard <SHA>` で出発点に合わせさせる。作りたての worktree なので失うものはない。default branch が先へ進んでいても、これなら合う。worker は自分の worktree で commit し、branch 名と commit を報告する。push と PR は本体が行う。
   - 報告は `PASS`、`ISSUES`、`BLOCKED` のどれかに証拠を添える。欠陥を証明できる worker は `ISSUES` を返し、最初の 1 つではなく、証明できるものをすべて並べる。
   - worker が 1 人脱落したら、N-1 で進み、そう書く。
3. まとめる。終わった結果を読む。渡した SHA と方法を記録していない結果は捨て、その worker を 1 回だけ起動し直す。2 回目も欠けたら、欠けとして記録する。欠けは合格に数えない。partition では、どの単位にも結果が要る。race では、先に決めた選び方を当てる。書いた worker の branch は、diff を自分で読んでから、作業の branch に 1 つずつ取り込む（`git merge` か `git cherry-pick`）。取り込んだ worker の worktree と branch は消す（`git worktree remove <path>`、`git branch -D <worker の branch>`）。取り込まなかったものは残し、報告に書く。worker の生の出力は貼らない。
4. 検証は本体が行う。取り込んだあとの作業の branch で、その repository の CLAUDE.md にある test と lint を自分で走らせる。worker の `PASS` は証拠ではない。同じ依頼で worker が 2 回続けて確かめに落ちたら、3 回目は `model` か `effort` を 1 段上げ、上げたことを報告に書く。それまでは上げない。

報告：会話の中に、まとめた報告を 1 つ。結果の表（単位、worker、触ったファイル、`PASS`、`ISSUES`、`BLOCKED`）、問題を 1 つ 1 行で、欠けと脱落、race なら使った選び方、本体が走らせた検証の command と出力。code を変えたなら、呼び出し元の手順書の PR の段へ戻る。
