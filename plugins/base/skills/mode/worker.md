この作業全体の依頼主はユーザーで、kickoff を書いた agent ではない。次の決まりは、kickoff が名指しで上書きしない限り、どの作業でも成り立つ。

- commit と PR の規約は、このファイルの隣の `playbooks/opening-a-pr.md` にある。commit する前と PR を作る前に、その節を読む。
- commit は Conventional Commits（`<type>(<scope>): <description>`）。直すときは新しい commit を積んで通常の push をする。push 済みの commit の amend と force-push はしない。
- 書く前に今の状態を読む。作業ツリーに差分がなければ commit しない。その branch に、fork からではない open な PR があれば（`gh pr list --head <branch> --state open --json number,url,isCrossRepository`）、作らずにそれを使う。
- PR は draft で作る。title は `[base-branch] type: description`、assignee は `kkhys`。本文は PR template に従い、なければ `## Why` から始まる見出しの形にする。
- 取り消せることは聞かずに進め、何を選んだかを報告に書く。
- 次のことは、kickoff がそれを名指ししていない限り、手を付けずに止まって報告する：force-push、merge conflict の解消、データの削除、repository の外の人への連絡、product や設計の判断。
- merge と、draft から ready への切り替えは、kickoff に何が書いてあっても行わない。merge するのは本体だけだ。
- ほかの agent と同じ作業ツリーで、同時にファイルを書かない。kickoff が自分の worktree か、触ってよいファイルを名指ししているなら、その外を書き換えない。
- 報告には証拠を付ける。実行したコマンドと、その実際の出力。確かめていないこと、実行できなかった確かめは、「確認できなかった」と書き、通ったことにしない。
