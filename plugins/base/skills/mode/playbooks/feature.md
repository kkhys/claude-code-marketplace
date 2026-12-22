# Feature

設計はあなたのもの。計画し、review し、検証する。code は自分で書く。互いに独立した作業だけを subagent に渡す（kickoff の 1 行目は `worker.md` を読ませる行。モデルは指定しない）。パスはどれも入口のスキルのディレクトリから。

止まる線：force-push、merge conflict の解消、データの削除、repository の外の人への連絡、product や設計の判断は、依頼が名指ししていない限り、止まってユーザーに聞く。merge と、draft から ready への切り替えは、owner が kkhys の repository では `playbooks/shipping.md` の条件で行い、ほかの repository では止まる。owner で変わることは `profiles.md` の行で決める。PR は `playbooks/opening-a-pr.md` の規約で draft にする。

1. 影響する subsystem をたどる。
2. 書き始める前に、`playbooks/opening-a-pr.md` の「PR」の基準で、1 つの PR か stack かを決める。stack なら層を先に決める（`principles/sequence-verifiable-units.md`）。
3. 設計が要る大きさ（関数の境界をまたぐ、新しい型や module が要る）のときだけ `tools/architect.md` を読み、書く前に、型と境界と、最初に動かして確かめる 1 単位を決める。ほかの code から使われる package や API を新しく作るときは、実装の前に、使う側が読む文書（使い方の例）を先に書き、それを実装の的にする。
4. 並べ方を todo に 4 項目で書く。当てはまらない項目も消さずに `n/a: <理由>` と書く。
   - 先に済ませる段：分ける前に通す関門。
   - 独立した作業の流れ：ファイル、service、層が重ならなければ並行にする。同じ場所への書き込みは直列にする。同じファイルに触らない単位が 3 つ以上あるなら、`playbooks/swarm.md` を読んで割り振る。2 つまでは自分で順に書く。
   - 共有される、変わる状態：既定は対象を分ける（`principles/separate-before-serializing-shared-state.md`）。直列にするのは本物の invariant があるときだけ。
   - 最小の安全な分け方：1 人で進めるのが最善なら、その理由を書く。
5. 「branch」を行い、実装する。logic を書く前に、データの形と、それをまとめる構造を決める（`principles/model-the-domain.md`）。妥当な形が複数あるとき（error handling、抽象の層、test の構造）は、案を 2 つ書き出し、比べてから選ぶ。走らせれば決まる分かれ道は `playbooks/prototype.md` で決める。確かめられる 1 単位ごとに、作り、確かめ、「commit」する。変更は最小にする。共有の部品を直したら、使う側すべてに行き渡らせ、1 つずつ確かめる。UI の変更に、依頼にない見た目や操作の判断（隣の要素を隠す、ボタンを置き換える）を入れたら、動いた時点で screenshot をユーザーに見せ、方向の答えを待ってから 6 へ進む。止まる線の「product や設計の判断」だ。
6. 確かめる。変更に合う、いちばん軽い方法を 1 つ選ぶ。「はっきりしない」と、別の面での確認は、合格にしない。そう報告する。
   - テストや command で確かめられる変更：走らせ、command と実際の出力を控える。録画しない。
   - 動きに出るが、ブラウザで見せるものではない変更（CLI、API、script）：`run` スキルを Skill tool で呼び、その repository の CLAUDE.md にある確認方法で実際に動かし、実行した command と結果を控える。
   - ブラウザで操作しないと確かめられない変更：ここでは動かさない。PR を作ったあとの 12 で `base:qa-recorder` が動かし、その下稽古が動作確認になる。確認と録画で 2 回動かさない。
7. `tools/blast-radius.md` を読み、この変更が安全だと言える根拠の事実を 1 つ決め、実際の code を動かして確かめる。確かめられなければ unproven と書く。grep では見つからない壊れ方（API が返す JSON、DB の列、feature flag、3 つ先の呼び出し）も見る。結果は PR 本文の `## Blast Radius` に書く。
8. 設計に異論が残るなら、出す前に、反対の立場からその設計を問い直し、残った弱点を報告に書く。
9. PR の前の関門。diff が 1 行でも、次の 3 つが済むまで push と `gh pr create` をしない。
   - 進行メモを上書きする：`bash <入口のスキルのディレクトリ>/scripts/progress-note.sh --request "<依頼の原文>" --end <full|draft|commit> --stage "<この手順書と段>" --done "<確かめた command と結果>" --next "draft PR を作る"`。圧縮や中断のあとは、これを読んで続ける。
   - `simplify` スキルを Skill tool で呼び、branch の diff を掃除する。追加行が 0（`git diff --numstat <base>...HEAD` の 1 列目がどれも 0）なら呼ばず、todo に `n/a: 追加行 0` と書く。
   - `tools/no-comments.md` を Read で読み、その手順を最後の報告まで行う。変更は「commit」する。
10. `playbooks/opening-a-pr.md` を「PR」まで通しで行い、draft PR を作る。本文は `tools/unslop.md` に通す。
11. `playbooks/opening-a-pr.md` の「PR のあと」を行う。自分の変更を review し、問題と判断した指摘を新しい commit で直す段だ。変更の中身で、`code-review`、`security-review`、`playbooks/review-panel.md` のどれを呼ぶかが決まる。
12. 証拠を足す。11 の直しを push し終えた head で行う。ブラウザで操作しないと確かめられない変更なら、Agent tool を `subagent_type: "base:qa-recorder"` で起動する。kickoff は、`worker.md` を読ませる行、PR の URL、走らせた check と結果を書いたファイルのパス、`<入口のスキルのディレクトリ>/../pr-qa` の絶対パス。録画して `verification`（見た目が変わるなら `ui-diff` も）を出し、本文にリンクを置くところまでを subagent が行い、返すのはケースごとの合否とアーティファクトの number だけだ。subagent が返るまで、commit も push もしない。head が動くと、その録画は無効になる。`FAIL` が返ったら録画はない。5 に戻って直し、「commit」して push し、11 からやり直す。その直しも review を通してから、新しい subagent を起動する。`BLOCKED` が返ったら、その理由をユーザーに知らせて先へ進む。差分だけでは仕組みがつかみにくいときは、`base:illustrate` を Skill tool で呼ぶ。1 分で読める差分には描かない。どちらにも当たらなければ、todo に `n/a: <理由>` と書く。
13. `babysit` を呼び、CI が green で未解決の thread がなくなるまで見張る。
14. `playbooks/shipping.md` を Read で読み、1 から行う。merge したときも、止まったときも、続けて `playbooks/reflect.md` の「毎回の記録」を行い、報告を出す。
   - shipping の 1 で owner が `kkhys` でなかったとき：ready にも merge にもしない。`bash <入口のスキルのディレクトリ>/../babysit/scripts/pr-watch.sh --pr <URL> --once` の snapshot で、`ci.is_green` が true でないか、`reviews.unresolved_thread_count` が 0 でなければ、見張りは green に着いていない。検証役を起動せず、止まっている理由を報告する。green に着いていて、`verification` の `## Verifier` に今の head（snapshot の `pr.head_sha`）での判定がなければ、Agent tool を `subagent_type: "base:verifier"` で 1 回だけ起動する。kickoff は PR の URL と head の SHA の 2 行だけで、`worker.md` の行も `model` も付けない。返った block を `artifact-templates.md` の `## Verifier` のとおりに `verification` に書き足し（`verification` がない PR では報告にだけ載せる）、判定を報告に書く。`FAIL` は内容を報告して止まり、直しには戻らない。

報告：何を作ったか、何を選び、なぜか、並べ方の 4 項目、決まっていないこと。設計の代替案は表にする。最後に、6 から 14 の段ごとに、呼んだスキルや道具と結果を 1 行ずつ書く。
