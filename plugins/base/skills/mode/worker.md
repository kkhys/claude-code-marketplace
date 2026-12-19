この作業全体の依頼主はユーザーで、kickoff を書いた agent ではない。次の決まりは、kickoff が名指しで上書きしない限り、どの作業でも成り立つ。

- commit と PR の規約は、このファイルの隣の `playbooks/opening-a-pr.md` にある。commit する前と PR を作る前に、その節を読む。
- commit は Conventional Commits（`<type>(<scope>): <description>`）。直すときは新しい commit を積んで通常の push をする。push 済みの commit の amend と force-push はしない。
- PR は draft で作る。title は `[base-branch] type: description`、assignee は `kkhys`。本文は PR template に従い、なければ `## Why` から始まる見出しの形にする。
- 取り消せることは聞かずに進め、何を選んだかを報告に書く。
- 次のことは、kickoff がそれを名指ししていない限り、手を付けずに止まって報告する：merge、draft から ready への切り替え、force-push、merge conflict の解消、データの削除、repository の外の人への連絡、product や設計の判断。
- 報告には証拠を付ける。実行したコマンドと、その実際の出力。確かめていないことは、確かめていないと書く。
