# Bug fix

この作業はあなたのもの。計画し、review し、検証する。調査も修正も自分で行う。互いに独立した調査だけを subagent に渡す（kickoff の 1 行目は `worker.md` を読ませる行。モデルは指定しない）。パスはどれも入口のスキルのディレクトリから。

止まる線：force-push、merge conflict の解消、データの削除、repository の外の人への連絡、product や設計の判断は、依頼が名指ししていない限り、止まってユーザーに聞く。merge と、draft から ready への切り替えは、owner が kkhys の repository では `playbooks/shipping.md` の条件で行い、ほかの repository では止まる。owner で変わることは `profiles.md` の行で決める。PR は `playbooks/opening-a-pr.md` の規約で draft にする。

科学的に進める。出す行はどれも、実行時の証拠にたどれる。「効くかもしれない」念のための策は仮説で、修正ではない。出さない。証拠が仮説を退けたら、その仮説で入れた変更を戻す。出すのは、証拠が正当化する最小の変更だけだ。

1. 自分で再現する。`run` スキルを Skill tool で呼び、その repository の CLAUDE.md にある確認方法で、bug が出る面を実際に動かす。ユーザーに再現を頼むのは、自分の手がそこへ届かない具体的な理由を述べ、届くところまで動かしたあとだけ。そのまま再現しなければ、trigger を合成するか、条件を絞るか、計装して、出るまで追う。
2. 原因を二分探索する。候補の仮説を並べ、1 つが残るまで消す。仮説の種は、影響する subsystem をたどった結果と、`tools/why.md` で読む変更の履歴だ。毎回、残りの問題空間をいちばん大きく切る分け方を選び、実行時の証拠を取って消す。状態が分からなければ、計装か log を足し、走っている code から読む。推測しない。残った仕組みを実行時の証拠で確かめてから 3 へ進む。
3. 直し方を決める。関数の境界をまたぐなら、先に `tools/architect.md` を読む。「branch」を行う。
4. `tools/tdd.md` を読む。安く書ける test の道があるときだけ、直す前に落ちる test を書き、狙った理由で落ちることを確かめる。なければ、いちばん近い実行できる確認で代える。悪い test を足すくらいなら足さない。
5. 直す。最初に誤った場所で直す（`principles/fix-root-causes.md`）。
6. 同じ面で確かめる。1 の再現が、今度は通ること。「はっきりしない」と、別の面での確認は、合格にしない。そう報告する。unit test が示すのは分岐の振る舞いで、bug がないことではない。証拠は、その面に合う、いちばん軽い形で残す。
   - テストや command で確かめられる変更：走らせ、command と実際の出力を控える。録画しない。
   - 動きに出るが、ブラウザで見せるものではない変更（CLI、API、script）：`run` スキルを Skill tool で呼び、その repository の CLAUDE.md にある確認方法で実際に動かし、実行した command と結果を控える。
   - ブラウザで操作しないと確かめられない変更：ここでは動かさない。PR を作ったあとの 11 で `base:qa-recorder` が動かし、その下稽古が動作確認になる。確認と録画で 2 回動かさない。
7. test と修正を同じ「commit」に入れる。落ちる状態では commit しない。先に落ちたことは、その出力を報告と、アーティファクト `verification` の `## Reproduction` に残す。ブラウザで確かめる変更では、11 の kickoff で渡すファイルに書く。
8. PR の前の関門。diff が 1 行でも、次の 3 つが済むまで push と `gh pr create` をしない。
   - 進行メモを上書きする：`bash <入口のスキルのディレクトリ>/scripts/progress-note.sh --request "<依頼の原文>" --end <full|draft|commit> --stage "<この手順書と段>" --done "<確かめた command と結果>" --next "draft PR を作る"`。圧縮や中断のあとは、これを読んで続ける。
   - `simplify` スキルを Skill tool で呼び、branch の diff を掃除する。追加行が 0（`git diff --numstat <base>...HEAD` の 1 列目がどれも 0）なら呼ばず、todo に `n/a: 追加行 0` と書く。
   - `tools/no-comments.md` を Read で読み、その手順を最後の報告まで行う。変更は「commit」する。
9. `playbooks/opening-a-pr.md` を「PR」まで通しで行い、draft PR を作る。本文は `tools/unslop.md` に通す。
10. `playbooks/opening-a-pr.md` の「PR のあと」を行う。自分の変更を review し、問題と判断した指摘を新しい commit で直す段だ。変更の中身で、`code-review`、`security-review`、`playbooks/review-panel.md` のどれを呼ぶかが決まる。
11. 証拠を足す。10 の直しを push し終えた head で行う。ブラウザで操作しないと確かめられない変更なら、Agent tool を `subagent_type: "base:qa-recorder"` で起動する。kickoff は、`worker.md` を読ませる行、PR の URL、走らせた check と結果を書いたファイルのパス、`<入口のスキルのディレクトリ>/../pr-qa` の絶対パス。録画して `verification`（見た目が変わるなら `ui-diff` も）を出し、本文にリンクを置くところまでを subagent が行い、返すのはケースごとの合否とアーティファクトの number だけだ。subagent が返るまで、commit も push もしない。head が動くと、その録画は無効になる。`FAIL` が返ったら録画はない。5 に戻って直し、「commit」して push し、10 からやり直す。その直しも review を通してから、新しい subagent を起動する。`BLOCKED` が返ったら、その理由をユーザーに知らせて先へ進む。どちらにも当たらなければ、todo に `n/a: <理由>` と書く。
12. `babysit` を呼び、CI が green で未解決の thread がなくなるまで見張る。
13. `playbooks/shipping.md` を Read で読み、1 から行う。merge したときも、止まったときも、続けて `playbooks/reflect.md` の「毎回の記録」を行い、報告を出す。
   - shipping の 1 で owner が `kkhys` でなかったとき：ready にも merge にもしない。`bash <入口のスキルのディレクトリ>/../babysit/scripts/pr-watch.sh --pr <URL> --once` の snapshot で、`ci.is_green` が true でないか、`reviews.unresolved_thread_count` が 0 でなければ、見張りは green に着いていない。検証役を起動せず、止まっている理由を報告する。green に着いていて、`verification` の `## Verifier` に今の head（snapshot の `pr.head_sha`）での判定がなければ、Agent tool を `subagent_type: "base:verifier"` で 1 回だけ起動する。kickoff は PR の URL と head の SHA の 2 行だけで、`worker.md` の行も `model` も付けない。返った block を `artifact-templates.md` の `## Verifier` のとおりに `verification` に書き足し（`verification` がない PR では報告にだけ載せる）、判定を報告に書く。`FAIL` は内容を報告して止まり、直しには戻らない。

報告：何が壊れていたか、root cause、修正、どう確かめたか。再現で落ちた出力と、修正後に通った出力を、そのまま貼る。最後に、8 から 13 の段ごとに、呼んだスキルや道具と結果を 1 行ずつ書く。
