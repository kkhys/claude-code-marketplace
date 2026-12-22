# PR を開く

branch、commit、commit の分割、PR、PR のあとの 5 節。頼まれた節だけ行う。

止まる線：force-push、merge conflict の解消、データの削除、repository の外の人への連絡、product や設計の判断は、依頼が名指ししていない限り、止まってユーザーに聞く。merge と、draft から ready への切り替えは、owner が kkhys の repository では `playbooks/shipping.md` の条件で行い、ほかの repository では止まる。owner で変わることは `profiles.md` の行で決める。PR は `playbooks/opening-a-pr.md` の規約で draft にする。

どの節も、書く前に今の状態を読み、すでに済んでいれば何もしない。同じ依頼が 2 回来ても、branch、commit、PR は増えない。

- 「コミットして」：「commit」だけ。PR は作らない。
- 「コミット分けて」：「commit の分割」だけ。
- 「PR 作って」：commit していない変更があれば「commit」をしてから「PR」。
- 通しの依頼（「〜を直して PR まで」）：「branch」から「PR」までを順に行い、続けて「PR のあと」。

通しの依頼は `playbooks/feature.md`、`playbooks/bug-fix.md`、`playbooks/refactoring.md` のどれかから来る。PR の前の関門（進行メモ、`simplify`、`tools/no-comments.md`）は、その手順書の段が持つ。「PR」の 4 で push する前に、その関門が済んでいることを確かめる。「PR のあと」は通しの依頼のときだけ行う。

クラウドのスレッド（`CLAUDE_CODE_REMOTE` が `true`）では、次の 3 つが変わる。

- branch 名はスレッドが決める。「branch」の規約は当てない。
- `gh pr create` と GraphQL は拒否される。REST で作り（`gh api repos/{owner}/{repo}/pulls -f title=… -f head=… -f base=… -f body=… -F draft=true`）、assignee は別の呼び出しで付ける（`gh api repos/{owner}/{repo}/issues/<number>/assignees -f 'assignees[]=kkhys'`）。
- スレッドが PR 本文の先頭に入れる行は、そのまま残す。

## branch

1. `git branch --show-current`、`git status --short`、`git diff HEAD --stat` を見る。default branch（`main`、`master`）にいるなら branch を作る。すでに feature branch にいるなら、この節は飛ばす。
2. 名前は `<type>/<description>`。type は略さずに書く：`feature/`、`fix/`、`refactor/`、`docs/`、`style/`（見た目や整形）、`chore/`（tooling、config、dependencies、CI）。description は英語の kebab-case で、主な意図を 2〜4 語で表す（`feature/add-login-authentication`）。`fix/` は問題そのものを書く（`fix/pagination-off-by-one`）。
3. 意図が本当にあいまいなら、候補を 2〜3 個出してユーザーに選んでもらう。決まったら `git checkout -b <name>` を実行し、名前と理由を 1 行で伝える。
4. 通しの依頼では、続けて進行メモを作る：`bash <入口のスキルのディレクトリ>/scripts/progress-note.sh --request "<依頼の原文>" --end <full|draft|commit> --stage "<手順書と段>" --next "<次の一手>"`。圧縮や中断のあとに読み直すためのものだ（`rules.md` の「圧縮に備える」）。

## commit

commit は意味ごとに細かく作る。頼まれなくてもそうする。実装は確かめられる 1 単位ずつ進め、1 単位が動いたらそこで commit する。1 つの commit は変える理由が 1 つで、できるだけその時点で test が通る。終わったあとに concern が混ざっていたら、「commit の分割」の表で分け直す（push 済みの commit はそのままにする）。

1. `git branch --show-current`、`git status --short`、`git log --oneline -10` を見る。`git status --short` が空なら、commit は作らず、そう伝えて終わる。default branch にいるなら、先に「branch」を行う。default branch には commit しない。
2. 変更が "and" なしで subject 1 行に収まるなら concern は 1 つで、そのまま commit する。収まらないなら「commit の分割」へ進む。
3. stage はファイルを指定して行う。`.env` のように名前から secret が疑われるファイルは stage せず、ユーザーに伝える。
4. message は `<type>(<scope>): <description>`。type は主な意図で選ぶ。scope は codebase 内の領域で、直近の log から慣習を読む（この marketplace では plugin 名：`feat(base): …`、`chore(mcp): …`）。省略するのは root の横断的な変更だけ。subject は命令形、小文字、末尾の period なし、50 文字未満。body は、変更が自明でないときに理由を書く。
5. 通しの依頼では、commit のあとに進行メモを上書きする：`bash <入口のスキルのディレクトリ>/scripts/progress-note.sh --stage "<手順書と段>" --done "<確かめた command と結果>" --next "<次の一手>"`。

既定は新しい commit。amend してよいのは、次がすべて成り立つときだけ。

- 直前の commit をまだ push していない（`git status -sb` で確かめる）
- 変更がその commit の fixup（typo、入れ忘れたファイル）
- 別の commit にするとノイズになる

review 中は必ず新しい commit にする。修正 1 回につき 1 つ、その回に変えた範囲だけを入れ、通常どおり push する。push 済みの commit を amend すると force-push になり、既存の review comment が行から外れ、レビュアーが指摘の反映を確かめる回ごとの diff も消える。複数の既存 commit の整理は「commit の分割」で行い、ここで手動の rebase はしない。

## commit の分割

concern は意図の単位だ（bug fix、feature、refactoring、dependency の更新）。境界はファイルではなく concern で引く。問いは「レビュアーはこれらを一緒に見たいか、別々に見たいか」だ。

| 変更 | 分け方 |
| --- | --- |
| test | 検証する code と同じ commit |
| 純粋な rename / move | logic の変更より前の、別の commit |
| dependency の更新と、それに合わせた code | 1 つの commit |
| 複数の concern に関わるファイル | 主な concern の commit。hunk 単位の stage は、それで足りないときだけ |

1. `git status --short` と `git diff HEAD` を読み、concern ごとにファイルを割り当てた plan を、stage の前に書き出す。順番は依存で決める（使われるものが先）。どの commit を 1 つ `git revert` してもほかが壊れないこと。壊れるなら同じ commit に入れる。
2. group ごとに、依存の順でファイルを stage し、「commit」の 3 と 4 で commit する。
3. `git log --oneline origin/main..HEAD` が筋の通った列として読めたら完了。おかしければ `git reset --soft HEAD~N` で分け直す。

## PR

1. `git branch --show-current`、`git status --short`、`git log --oneline -15` を見る。commit していない変更があれば、先に「commit」を行う。commit していない変更も、base branch にない commit もなければ、出すものがないと伝えて止まる。
2. base branch を決める。会話で指定された branch、現在の branch の作成元、既定の `main` の順。
3. stack にするかを下の基準で決める。既定は 1 つの PR。
4. この branch の open な PR を探す（`gh pr list --head <branch> --state open --json number,url,isCrossRepository`）。`isCrossRepository` が `true` のものは、fork の同じ名前の branch から来た他人の PR なので数えない。残りがあれば、新しく作らない。push していない commit があるときだけ `git push` し、その URL を 5 で示して 6 へ進む（証拠も、すでにあるものは増えない）。なければ、本文を一時ファイルに書き、`git push -u origin HEAD`、`gh pr create --draft --assignee kkhys --base <base> --title <title> --body-file <file>` の順に実行する。どの PR も draft で始める。この 2 つは、ほかのコマンドとつなげず、1 つずつ単独で実行する。許可の規則は単独のコマンドにしか当たらない。auto mode に拒否されたら、別の手段では作らず、拒否されたコマンドを報告して止まる。
5. 返ってきた PR の URL を、ユーザーがそのまま開ける形で表示する。通しの依頼では、進行メモを上書きする（`bash <入口のスキルのディレクトリ>/scripts/progress-note.sh --stage "<手順書と段>" --done "draft PR を作った" --next "<次の一手>"`。PR の URL と head は script が読む）。
6. 証拠を置く。下の「証拠」の表で、この PR に要るアーティファクトを決める。自分で出すものは、`artifact-templates.md` の型で本文をファイルに書き、`bash <入口のスキルのディレクトリ>/scripts/publish-artifact.sh <PR の URL> <名前> <本文のファイル> --commit <確かめた head の SHA>` で出す。返る 1 行は `created`、`updated`、`unchanged` のどれかと、number、URL だ。その URL を、表が決めた見出しの最後の行に置き、`gh pr edit <PR の URL> --body-file <file>` で本文を直す。同じ URL の行がすでにあれば、足さない。
7. `profiles.md` の「Copilot review の依頼」の行に従う。依頼する repository では、`bash <入口のスキルのディレクトリ>/../babysit/scripts/pr-watch.sh --request-copilot-review --copilot-effort adaptive` で依頼する。すでに依頼中か、今の head が review 済みなら、script は依頼せずに `skipped` を返すので、そのまま先へ進む。effort が拒否されると script は既定の effort で依頼し直して 1 行出すので、その行を報告に書く。依頼そのものが失敗したら、理由を 1 行で報告して先へ進む。指摘への対応と再依頼は、このあとの `babysit` の見張りが受け持つ。「PR 作って」だけの依頼でも、依頼した repository では続けて `babysit` を呼ぶ。

title は `[base-branch] type: description`。角括弧に base branch 名、続けて Conventional Commits の type と、小文字の英語の description（`[develop] fix: resolve null pointer in login handler`）。body が何語でも title は英語にする。複数の type にまたがる変更は、この順で先に当てはまるものを選ぶ：feat > fix > perf > refactor > test > docs > style > ci > build > chore。body の言語は repository に従う。PR template があればその言語、なければ直近の merge 済み PR の言語（`gh pr list --state merged --limit 5 --json body --jq '.[].body'`）、履歴がなければ英語。

body は、repository に PR template（`.github/pull_request_template.md` などの標準の場所）があれば、その構造に従い、実際の変更で各 section を埋める。複数あるなら既定の `pull_request_template.md`、それがなければ名前が変更の種類に最も合うものを選び、どれを選んだかを伝える。template がなければ、次の `##` 見出しをこの順に並べ、全体を 40 行以内にする。書くことのない見出しは落とす。見出しは一字一句このとおりにし、ほかの見出しを足さない。`gh pr create` の前に `bash <入口のスキルのディレクトリ>/scripts/check-pr-body.sh <file>` に通し、落ちたら本文を直す。

- `## Why`：依頼の目的から書き始める
- `## What changed`
- `## Scope`
- `## Tradeoffs`：レビュアーが聞きそうな、採らなかった案だけ
- `## Blast Radius`
- `## Verification`：何を走らせ、どうだったかを 1〜3 行。開かなくても合否が分かるように書く。出力そのものは貼らず、アーティファクトに置く

stack は、適切なら頼まれなくても選ぶ。400 行は初期値だ。

- stack にする：順番に merge でき、それぞれ単独で review と検証ができる単位が 2 つ以上ある（下準備の整理、振る舞いの変更、後片づけ）。機械的な変更（名前の変更、移動）と中身の変更が混ざる。型や API や DB の変更と、それを使う側の変更がある。まだ merge されていない自分の PR の続きを作る。
- 1 つの PR にする：差分が 400 行未満で関心が 1 つ。切り分けると途中の層だけでは CI が通らない。互いに依存しない変更（stack ではなく別々の PR にする）。急ぎの修正。

stack にするときは `playbooks/stacking.md` に従う。各層は単独で CI が green になり、自分の `## Verification` を持つ。層は 2 つから 4 つを目安にする。`gh stack` が入っていなければ 1 つの PR にして、そう報告する。

### 証拠

検証の出力、録画、図は、PR の Artifacts タブに置く。本文には、結果の文と、アーティファクトへのリンク 1 行だけを書く。名前は次の 5 つに固定し、増やさない。同じ名前で出し直すと、同じアーティファクトが更新され、number と URL は変わらない。

| 名前 | 作るとき | 作る者 | リンクを置く見出し |
| --- | --- | --- | --- |
| `verification` | コードを変えた PR では必ず。文言や docs だけの PR では作らず、本文に 1 行書く | ブラウザで操作しないと確かめられない変更は `base:qa-recorder`、それ以外は自分 | `## Verification` |
| `ui-diff` | 見た目が変わるときだけ | `base:qa-recorder` | `## What changed` |
| `in-pictures` | 差分だけでは仕組みがつかみにくいときだけ | `base:illustrate` | `## What changed` |
| `decisions` | ユーザーが見ていない間に判断を重ねた作業だけ。`playbooks/autonomous-run.md` で `tools/show-me-your-work.md` の記録を取った、`playbooks/arena.md` で案を比べて 1 つ選んだ、`playbooks/multi-phase-plan.md` の計画を実行の途中で変えた | 自分 | `## Tradeoffs` |
| `review-verification` | 人の PR を review して動かしたとき | `playbooks/reviewing-a-pr.md` | review の本文の `Evidence` |

- 性能の前後の数字、再現の手順と結果は、`verification` の中の見出しにする。ふつうの feature や bug 修正で `decisions` を作らない。
- `base:qa-recorder` は、`verification` と `ui-diff` を自分で出し、本文のリンクも自分で置く。その PR では自分で `verification` を出さない。走らせた check の結果と、bug を直す前に落ちた出力は、kickoff のファイルに書いて渡す。通しの依頼では、呼び出し元の手順書の「証拠を足す」段が起動する。その段を持たない手順書から来たときと、「PR 作って」だけの依頼で、ブラウザで操作しないと確かめられない変更なら、ここで Agent tool で起動する（kickoff は `worker.md` を読ませる行、PR の URL、走らせた check と結果を書いたファイル、`<入口のスキルのディレクトリ>/../pr-qa` の絶対パス）。
- commit は必ず渡す。確かめたときの head の SHA だ。push で振る舞いが変わったら、確かめ直し、同じ名前で、新しい head の SHA を付けて出し直す。振る舞いが変わらない push では出し直さない。ただし owner が kkhys の repository では、そういう push のあとも head で確かめ直して出し直す。`playbooks/shipping.md` が、head の SHA に結び付いた `verification` を merge の条件にしている。前の commit の版は、タブに Outdated と表示されて残る。
- リンクは、その見出しの節の最後の 1 行に置く。`Artifacts` のような見出しを新しく作らない。アーティファクトがなければ、リンクも「なし」も書かない。HTML のアーティファクトはタブで source が先に出るので、行の最後に「（HTML。開いて目のアイコンで表示）」と添える。リンクの行の文言は、PR の本文の言語で書く。
- リンクの前に、結果を文で書く。`## Verification` は、何を走らせ、どうだったかを 1〜3 行。

  ```markdown
  ## Verification

  - `bash scripts/test-foo.sh`: 12 件すべて通過
  - ブラウザで 3 ケースを確認し、すべて期待どおり
  - 証拠: [verification](https://github.com/OWNER/REPO/pull/123/artifacts/1)
  ```

- PR template がある repository でも、アーティファクトを使う。見出しは template のものを使い、template の checkbox やケースの一覧は今までどおり埋める。リンクは、template が証拠を置くと決めている見出し（`## Screenshot(s)` など）の最後の行に置く。そういう見出しがなければ、本文の最後に置く。`decisions` のリンクは、template があるときは本文の最後に置く。
- 何度出しても同じ結果にする。script は出す前に今の版を読み、本文と commit が同じなら出さずに `unchanged` を返す。本文が 1 byte でも違えば版が 1 つ増えるので、本文は `artifact-templates.md` の型のとおりに、実行のたびに変わる値を入れずに作る。
- script が 1 で終わったら、本文が型に合っていない。出た理由のとおりに本文を直して、やり直す。アーティファクトの型（Markdown か HTML か）はあとから変えられないので、型が違うと言われたら、今ある型のまま出す。
- script が 2 で終わったときだけ、証拠を PR の本文に置く。拡張 `gh pr-artifact` が入っていない、機能が無効、権限がない、upload の失敗、のどれかだ。文字は該当の見出しの `<details>` に入れ、画像と動画は `gh pr edit <PR の URL> --body-file <file> --attach <file>` で置く。別の手段で publish し直さない。
- クラウドのスレッドでは拡張が使えない。script は文字だけのアーティファクトを REST で置き、添付があれば 2 で終わるので、画像と動画は本文に置く。
- 公開かどうかは `gh repo view <owner/repository> --json visibility --jq .visibility` で読み、推測しない。素材を載せる前と、subagent の kickoff に公開範囲を書く前に読む。`PUBLIC` の repository には、秘密の情報や顧客のデータが写った素材を載せない。写り込むときは載せずに、ユーザーに聞く。

## PR のあと

通しの依頼で、draft PR を作ったあとに行う。自分の変更を、出したあとにもう一度疑う段だ。変更の中身で、どこまでやるかが決まる。

1. 文言だけ、文書だけの変更なら、review を省いて終わる。省いたことを報告に書く。
2. それ以外は、`code-review` スキルを Skill tool で 1 回呼び、問題と判断した指摘を新しい commit で直す。認証、権限、秘密情報に触る変更なら `security-review` スキルも呼ぶ。
3. `pr-review-toolkit` が入っているときだけ、補助の agent を出す。エラー処理を変えたら `silent-failure-hunter`、テストを変えたら `pr-test-analyzer`（対象の写しを 1 か所壊して test が落ちるかを見るやり方と、すでに試した壊し方の一覧を渡す）、型を足したら `type-design-analyzer`。入っていなければ飛ばす。
4. 危ない変更（認証、お金、DB の migration、並行処理、公開 API、データの削除）、400 行を超える変更、`profiles.md` の「コードを外部の CLI に送る」が「送ってよい」の repository、のどれかなら、続けて `playbooks/review-panel.md` を行う。誰に頼むかは、その表が決める。残った指摘は、新しい commit で直す。

完了の条件は、2 から 4 の指摘がどれも、直したか、直さない理由を報告に書いたかのどちらかになっていること。直しの push で振る舞いが変わったら、「証拠」のとおりに確かめ直し、新しい head の SHA で証拠を出し直す。`base:qa-recorder` がすでに録画した変更なら、新しく起動する。まだ録画していなければ、呼び出し元の手順書の「証拠を足す」段が、直し終えた head で 1 回起動する。本文の結果の文も、確かめ直した結果に合わせる。
