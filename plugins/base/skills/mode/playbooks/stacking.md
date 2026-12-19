# Stacking

層の切り方はあなたのもの。stack は、1 つの大きな変更を、依存する PR の鎖に分けたものだ。各 PR は自分の層の差分だけを見せる。stack にするかの基準はここにはない。`playbooks/opening-a-pr.md` の「PR」にあり、既定は 1 つの PR だ。レビュアーに要らなかった stack は、得より損が大きい。パスはどれも入口のスキルのディレクトリから。

止まる線：force-push、merge conflict の解消、データの削除、repository の外の人への連絡、product や設計の判断は、依頼が名指ししていない限り、止まってユーザーに聞く。merge と、draft から ready への切り替えは、owner が kkhys の repository では `playbooks/shipping.md` の条件で行い、ほかの repository では止まる。owner で変わることは `profiles.md` の行で決める。PR は `playbooks/opening-a-pr.md` の規約で draft にする。

1. 判定を述べる。`playbooks/opening-a-pr.md` の「PR」の「stack にする」と「1 つの PR にする」を読み、concern を洗い出して当てはめる。concern は refactoring、feature、schema の変更のような意図の単位で、「commit の分割」が commit を分けるときと同じ単位だ。意味の境界がない層は数えない（ファイルの数で分けるのは、concern で分けることではない）。git に触る前に、判定と理由を述べる（"3 dependent concerns, ~800 lines → stack of 3"、"single concern → normal PR"）。stack にしないものは「commit」と「PR」に渡し、この手順書を終える。
2. 層を設計する。
   - 依存の順：共有の type、schema、utility が下。API、UI、integration が上。層の code が使えるのは、自分の層とそれより下だけ。
   - 1 層に 1 concern。test は、検証する code と一緒に出す。どの層も、自分より下の層だけで compile でき、test が通ること。CI は PR ごとに走る。
   - 2〜4 層、それぞれおおよそ 100〜400 行の変更。4 を超えるなら、たいてい feature が 2 つあり、stack も 2 つになる。行数より意味の境界を優先する。
   - branch 名は「branch」に従い、層ごとに type を付ける。stack は `refactor/extract-validation → feature/add-profiles → docs/document-profiles` のように読める。
3. 何かを作る前に plan を見せ、承認を待つ。

   ```
   Stack plan (bottom → top, base: main):
   1. refactor/extract-validation — pull validation helpers out of handlers (~150 lines)
   2. feature/add-profile-model   — Profile model + storage + tests (~200 lines)
   3. feature/add-profile-api     — API endpoints using the model + tests (~250 lines)
   ```

4. 作る。`gh stack` の command はすべて `gh-stack` スキルから取る。最初の command の前に Skill tool で呼ぶ。非対話の形（`init <branch>`、`add <branch>`、`submit --auto`、`view --json`）、exit code、rebase の conflict からの復旧、commit が混ざった既存の branch を分ける手順がそこにある。スキルがなければ `gh stack --help` を読む。下から順に実装する。`gh stack init <branch-1>`、「commit」で層 1 を commit、`gh stack add <branch-2>`、と続ける。下の層に属する変更は、その層で commit する（`gh stack checkout`、commit、`gh stack rebase --upstack`）。上の branch に残すと、間違った PR に入る。既存の branch を分ける前に、安全のための ref を残す：`git branch backup/<name>`。
5. 出して、規約を当てる。`gh stack submit --auto` は、すべての branch を push し、commit から作った title で draft PR を開く。すぐに `gh pr edit` で、各 PR を「PR」の規約（title の形式、type、body、assignee）に合わせる：`gh pr edit <number> --title "[main] refactor: extract validation helpers" --add-assignee kkhys`。stack に固有の決まりは 2 つある。
   - title の角括弧には、PR の直接の親ではなく stack の base（`[main]`）を書く。GitHub はどの PR も stack の base に対して評価し、一部が merge されると向き先を付け替える。だから `[main]` は stack があるあいだずっと正しい。
   - 各 PR の type と body は、自分の層だけを扱う。`## Verification` も、その層で実行したものを書く。全体は stack map が見せているので、body ごとに繰り返さない。
6. `gh stack submit` が 9 で終わったら（repository でこの機能が有効でない）、同じ層で手動の鎖を作る。各 branch を push し、`[main]` の title で `gh pr create --base <branch below> --draft --assignee kkhys` を実行する。失われるものを伝える。stack map がない、まとめて merge できない、merge のたびに次の PR を手で main に向け直す必要がある（merge 済みの head branch を消した場合を除く）。機能が有効になったら、`gh stack link <b1> <b2> ...` でその鎖をそのまま stack にできる。

報告：判定と理由。すべての PR の URL を、下から上へ 1 行ずつ。
