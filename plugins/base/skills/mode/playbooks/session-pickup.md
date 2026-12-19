# Session pickup

再開の地点はあなたのもの。前の跡を読む。やり直さない。パスはどれも入口のスキルのディレクトリから。

「続きから」「前のセッションの続き」「どこまでやったっけ」「最近の作業を思い出して」と言われたときに使う。この会話の中の進み具合だけを聞かれたら、`tools/ketchup.md` を使う。

1. 範囲を先に固定して、述べる。期間（「最近」は直近 7 日）、主題、workspace（今の repository。頼まれない限り、ほかの project の履歴は読まない）。「すべて」を黙って「最近の N 件」に変えない。ユーザーがすでに状態（パス、branch、変更）を渡しているなら、それを使い、2 は飛ばす。
2. 前の跡を、次の順に読む。
   - 進行メモ：`bash <入口のスキルのディレクトリ>/scripts/run-paths.sh note` が出すパス。あれば最初に読む。
   - show-me-your-work の記録：同じ script の `log` が出すパス。
   - 共有の記録：`git log`、`git diff <base>...HEAD`、push 済みの branch、PR（`gh pr list --author @me --state all --limit 20`）、issue、`playbooks/reflect.md` の記録。主題が feature、ファイル、subsystem、bug を名指しするなら必ず見る。入って revert された直しと、繰り返し報告される症状はここにある。
   - 会話の履歴：`~/.claude/projects/<project>/<session-id>.jsonl`。`<project>` は、セッションを始めたディレクトリのパスの、英数字以外を `-` に替えたもの。subagent の分は、その隣の `<session-id>/subagents/` にある。今の workspace のディレクトリだけを読む。すべての project のディレクトリを glob しない。無関係な project の非公開の会話を読むことになる。候補は名前ではなく更新時刻で並べ（`ls -t`）、主題で grep してから、当たった会話の当たった所だけを読む。3 つ以上の会話を読むときは subagent に分けて読ませ、本体には縮めた時系列だけを置く（`principles/guard-the-context-window.md`）。
3. 作業の状態を組み立て直す。branch と worktree、すでに着地したもの、開いている todo、下された判断。前の跡は権威のある入力だ。導き直したくなる偏りに逆らう。`playbooks/pause-safely.md` が残したものをほどいてから続ける：push していない `wip:` の commit が先頭にあれば `git reset --soft HEAD~1`、`git stash list` に今の branch の `wip: <branch>` があれば、その行の `stash@{n}` を名指しして `git stash pop stash@{n}`。番号なしの pop は、別の branch の退避を出しうる。
4. 済んだものと残りを比べ、再開の地点を名指しする。前の再現を走らせ直さない。済んだ作業をやり直さない。「一から確かめ直す」は、権威のある跡を信用できないものとして扱うことだ。
5. 変わる値は跡から取らない。PR の状態、head の SHA、CI、review thread、owner は、gh と git で読み直す。
6. 残りの作業を、合う手順書に回し、判定を選ぶ：実行を続ける、でき上がった推奨を出す、前の結論を追認するか覆す、失敗した実行を振り返る。この手順書はここで終わり、あとは回した先が持つ。
7. 引き継いだ主張を、もとの目的に照らして、本物で確かめる（`principles/prove-it-works.md`）。前の自己申告が通っていても、証明ではない。

報告：先に現状を、次の形で書く。まとめ（5 行まで。この作業が何で、全体としてどこにいるか）。作業ごとに 1 行で、先頭に `[merged #N]`、`[open PR #N]`、`[in flight <branch>]`、`[verified, uncommitted]`、`[reverted #N]`、`[planned, not started]` のどれか 1 つ。繰り返し出ている問題（5 つまで）。次の一手を 1 つ。続けて、前がどこで止まったか、引き継いだものとやり直したもの（やり直しは無いのが理想）、再開の地点。
