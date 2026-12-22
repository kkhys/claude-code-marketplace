# Refactoring

契約はあなたのもの。構造は変わる。振る舞いは変わらない。振る舞いを足す Feature、振る舞いを正す Bug fix とは別だ。code は自分で書く。互いに独立した機械的な編集だけを subagent に渡す（kickoff の 1 行目は `worker.md` を読ませる行。モデルは指定しない）。パスはどれも入口のスキルのディレクトリから。同じファイルに触らない機械的な編集の単位が 3 つ以上あるなら、`playbooks/swarm.md` を読んで割り振る。

止まる線：force-push、merge conflict の解消、データの削除、repository の外の人への連絡、product や設計の判断は、依頼が名指ししていない限り、止まってユーザーに聞く。merge と、draft から ready への切り替えは、owner が kkhys の repository では `playbooks/shipping.md` の条件で行い、ほかの repository では止まる。owner で変わることは `profiles.md` の行で決める。PR は `playbooks/opening-a-pr.md` の規約で draft にする。

掃除の途中で、足りない feature や本物の bug が見つかったら切り出し、固定した契約に対する構造の変更を先に出す。設計のし直しはしてよいが、そう名指しして `playbooks/feature.md` に回す。大きい、または横断的な構造の作業は、目的と検証の方法を先に書き、層に分けてから進める。

1. 先に振る舞いの契約を固定する。影響する subsystem をたどって契約を知り、構造を動かす前に、今の振る舞いを捕まえる characterization test、snapshot、等価性の harness を書く。coverage のない領域なら、構造に触る前に固定を書く。type check と lint は固定にならない。
2. code に欠けている構造を名指しする（`principles/model-the-domain.md`）。形がすでに明らかで局所的なら、退屈な code は残す。形の変更は、分岐か不正な状態を消すもので、間接を足すものではない。
3. 目標の形を名指しする。今日作るなら、module の配置、型、call graph はどうあるべきかを述べる（`principles/foundational-thinking.md`、`principles/redesign-from-first-principles.md`）。関数の境界をまたぐなら、動かす前に `tools/architect.md` で形を決める。
4. 書き始める前に、`playbooks/opening-a-pr.md` の「PR」の基準で、1 つの PR か stack かを決める。stack なら層を先に決める（`principles/sequence-verifiable-units.md`）。「branch」を行う。
5. 足す前に引く。dead code を消し、caller が 1 つの wrapper をつぶし、余分な validator を落とし、宙に浮いた参照を消してから、新しい形を入れる（`principles/subtract-before-you-add.md`）。目標の形に届く最小の変更を出す（`principles/laziness-protocol.md`）。「効くかもしれない」推測の掃除は戻す。
6. 振る舞いを保つ小さな段で動かし、どの段でも固定を green に保つ。API の形を変えるなら、caller をすべて移し、古い API を同じ波で消す（`principles/migrate-callers-then-delete-legacy-apis.md`）。互換の shim も、新旧の並走も作らない。rename は 1 つずつ実際のファイルで確かめる。文字列、文章、逆向きの参照の中の使用は、黙って漏れる。引き算、形の変更、続きの掃除の順に「commit」する。
7. 振る舞いが変わっていないことを、「compile が通る」ではなく、本物で証明する（`principles/prove-it-works.md`）。大きな形の変更では等価性を確かめる。新旧の出力を diff する script、記録した baseline の再生、`run` スキルを Skill tool で呼んで行う、その repository の CLAUDE.md にある確認方法での smoke のどれかだ。証拠は、いちばん軽い形で残す。
   - テストや command で確かめられる変更：走らせ、command と実際の出力を控える。録画しない。
   - 動きに出るが、ブラウザで見せるものではない変更（CLI、API、script）：`run` スキルを Skill tool で呼び、その repository の CLAUDE.md にある確認方法で実際に動かし、実行した command と結果を控える。
   - ブラウザで操作しないと確かめられない変更：ここでは動かさない。PR を作ったあとの 13 で `base:qa-recorder` が動かし、その下稽古が動作確認になる。確認と録画で 2 回動かさない。
8. 残す価値があるかを確かめる。成功の尺度は reader load が減ることだ（`principles/minimize-reader-load.md`）。diff がどこの reader load も下げないなら、戻す。
9. `tools/blast-radius.md` を読み、この変更が安全だと言える根拠の事実を 1 つ決め、実際の code を動かして確かめる。確かめられなければ unproven と書く。grep では見つからない壊れ方（API が返す JSON、DB の列、feature flag、3 つ先の呼び出し）も見る。結果は PR 本文の `## Blast Radius` に書く。
10. PR の前の関門。diff が 1 行でも、次の 3 つが済むまで push と `gh pr create` をしない。
   - 進行メモを上書きする：`bash <入口のスキルのディレクトリ>/scripts/progress-note.sh --request "<依頼の原文>" --end <full|draft|commit> --stage "<この手順書と段>" --done "<確かめた command と結果>" --next "draft PR を作る"`。圧縮や中断のあとは、これを読んで続ける。
   - `simplify` スキルを Skill tool で呼び、branch の diff を掃除する。追加行が 0（`git diff --numstat <base>...HEAD` の 1 列目がどれも 0）なら呼ばず、todo に `n/a: 追加行 0` と書く。
   - `tools/no-comments.md` を Read で読み、その手順を最後の報告まで行う。変更は「commit」する。
11. `playbooks/opening-a-pr.md` を「PR」まで通しで行い、draft PR を作る。本文は `tools/unslop.md` に通す。
12. `playbooks/opening-a-pr.md` の「PR のあと」を行う。自分の変更を review し、問題と判断した指摘を新しい commit で直す段だ。変更の中身で、`code-review`、`security-review`、`playbooks/review-panel.md` のどれを呼ぶかが決まる。
13. 証拠を足す。12 の直しを push し終えた head で行う。ブラウザで操作しないと確かめられない変更なら、Agent tool を `subagent_type: "base:qa-recorder"` で起動する。kickoff は、`worker.md` を読ませる行、PR の URL、走らせた check と結果を書いたファイルのパス、`<入口のスキルのディレクトリ>/../pr-qa` の絶対パス。録画して `verification`（見た目が変わるなら `ui-diff` も）を出し、本文にリンクを置くところまでを subagent が行い、返すのはケースごとの合否とアーティファクトの number だけだ。subagent が返るまで、commit も push もしない。head が動くと、その録画は無効になる。`FAIL` が返ったら録画はない。6 に戻って直し、「commit」して push し、12 からやり直す。その直しも review を通してから、新しい subagent を起動する。`BLOCKED` が返ったら、その理由をユーザーに知らせて先へ進む。差分だけでは仕組みがつかみにくいときは、`base:illustrate` を Skill tool で呼ぶ。1 分で読める差分には描かない。どちらにも当たらなければ、todo に `n/a: <理由>` と書く。
14. `babysit` を呼び、CI が green で未解決の thread がなくなるまで見張る。
15. `playbooks/shipping.md` を Read で読み、1 から行う。merge したときも、止まったときも、続けて `playbooks/reflect.md` の「毎回の記録」を行い、報告を出す。
   - shipping の 1 で owner が `kkhys` でなかったとき：ready にも merge にもしない。`bash <入口のスキルのディレクトリ>/../babysit/scripts/pr-watch.sh --pr <URL> --once` の snapshot で、`ci.is_green` が true でないか、`reviews.unresolved_thread_count` が 0 でなければ、見張りは green に着いていない。検証役を起動せず、止まっている理由を報告する。green に着いていて、`verification` の `## Verifier` に今の head（snapshot の `pr.head_sha`）での判定がなければ、Agent tool を `subagent_type: "base:verifier"` で 1 回だけ起動する。kickoff は PR の URL と head の SHA の 2 行だけで、`worker.md` の行も `model` も付けない。返った block を `artifact-templates.md` の `## Verifier` のとおりに `verification` に書き足し（`verification` がない PR では報告にだけ載せる）、判定を報告に書く。`FAIL` は内容を報告して止まり、直しには戻らない。

報告：変わった構造、それを支えた固定、等価性の証明、reader load の差、出したものと戻したもの。新しい振る舞いはない。最後に、10 から 15 の段ごとに、呼んだスキルや道具と結果を 1 行ずつ書く。
