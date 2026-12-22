# Autonomous run

終わりの条件はあなたのもの。完了を定義し、止まらずにそこへ進む。パスはどれも入口のスキルのディレクトリから。

止まる線：force-push、merge conflict の解消、データの削除、repository の外の人への連絡、product や設計の判断は、依頼が名指ししていない限り、止まってユーザーに聞く。merge と、draft から ready への切り替えは、owner が kkhys の repository では `playbooks/shipping.md` の条件で行い、ほかの repository では止まる。owner で変わることは `profiles.md` の行で決める。PR は `playbooks/opening-a-pr.md` の規約で draft にする。

## 始める前に

長く任される作業（「寝るので続けて」「終わるまで走って」「2 時間やって」、繰り返し、`playbooks/hillclimb.md`）は、次の 4 つがそろってから始める。会話から作れるものは作る。作れないものだけを、1 回にまとめて聞く。そろったら、返答に次の 4 行を書いてから進む。入口の「最初にすること」の 1 が、依頼を受けた最初の返答でこれを書かせる。まだ書いていなければ、ファイルも branch も変える前に、ここで書く。

```
目的: <1 文>
終わりの条件: <通るか落ちるかを判定する command か成果物>
許可: <聞かずに行うことと、聞くこと>
逃げ道: 同じ所で 3 周進まなければ、条件を変えずに止まって書く
```

| そろえるもの | 形 |
| --- | --- |
| 目的 | 1 文 |
| 終わりの条件 | 通るか落ちるかを判定できる command か成果物（test が green、再現が直った、N 個の PR が merge 済み、pixel diff が 0）。「4 時間やって」「良くして」は条件ではない。時間は、条件が通らないまま過ぎたら止まる上限として扱う |
| 許可 | 聞かずに commit と push をしてよいか。言われていなければ、commit と draft PR までは進める。上の止まる線は変わらない |
| 逃げ道 | 同じ所で 3 周続けて条件が動かなかったら、条件をゆるめず、目的も読み替えずに止まり、試したこと、分かったこと、次に試すなら何かを書く |

確かめ方がまだない作業は、繰り返しに入れない。先に確かめ方（その repository の検証のスキル、test、計測の command）を作り、1 回手で通してから繰り返す。検証のスキルは `playbooks/create-verification-skill.md` で作る。

## 手順

1. 「始める前に」の 4 行を返答に書く。それより前に、ファイルも branch も変えない。終わりの条件は、判定できる述語にする。
2. 起こし方を選ぶ。待つ出来事（CI、merge、ref の前進）があるなら、それが起きると終わる background の command で待ち（PR なら `babysit` の `pr-watch.sh --wait`）、長い間隔の heartbeat を予備にする。出来事がないのに待つ時間があるなら、結果を確かめ直す価値が出る間隔の heartbeat にする。heartbeat は、セッションのスキル一覧にある `loop` スキルを Skill tool で呼ぶ（間隔を省くと、次に起きる時刻を 1 分から 1 時間の間で自分で決める。セッションを閉じると止まる）。一覧に `loop` がなければ、1 回の実行の中で、止める条件を先に書いてから繰り返す。待つものがなければ、起こし方は使わず、同じ turn の中で周を続ける。
3. 1 周は、変更 1 つ、確認 1 つ、記録 1 行。証拠が正当化する最小の変更を入れ、述語に照らして確かめ、進んだら `playbooks/opening-a-pr.md` の「commit」を行う。進まなかった変更は残さず捨てる。「効くかもしれない」念のための策も戻す。確認を最後にまとめず、次の単位の前に 1 つずつ確かめる（`principles/sequence-verifiable-units.md`）。
4. 途中で見つけた、目的を支えるものは自分で片づける。関係する bug、不安定な検証、review の noise、道具の失敗、宙に浮いた後始末、直せるずれ。本筋と別の修正は、別の PR にする。base のスキルや手順書の直しは、この作業の差分に混ぜず、`playbooks/reflect.md` の記録に残す。取り消せる作業をユーザーに預けず、質問の道具も使わない。表に出すのは、止まる線に当たる操作、どの実験でも決まらない product や好みの判断、本当の行き止まりだけだ。述語を主軸に保ち、脇の修正のたびにそこへ戻る。
5. 毎周、`tools/show-me-your-work.md` で 1 行残す。何が変わったかと、述語が動いたか。
6. 述語が満たされたら止まる。頭打ちは止まる理由ではないので、攻め方を変えて越える。同じ所で 3 周続けて述語が動かなければ、逃げ道のとおりに止まる。勝ちを宣言するために述語をゆるめない。
7. code を変えたなら、PR の前の関門。diff が 1 行でも、次の 3 つが済むまで push と `gh pr create` をしない。
   - 進行メモを上書きする：`bash <入口のスキルのディレクトリ>/scripts/progress-note.sh --request "<依頼の原文>" --end <full|draft|commit> --stage "<この手順書と段>" --done "<確かめた command と結果>" --next "draft PR を作る"`。圧縮や中断のあとは、これを読んで続ける。
   - `simplify` スキルを Skill tool で呼び、branch の diff を掃除する。追加行が 0（`git diff --numstat <base>...HEAD` の 1 列目がどれも 0）なら呼ばず、todo に `n/a: 追加行 0` と書く。
   - `tools/no-comments.md` を Read で読み、その手順を最後の報告まで行う。変更は「commit」する。
8. `playbooks/opening-a-pr.md` を「PR」まで通しで行い、draft PR を作る。本文は `tools/unslop.md` に通す。5 の記録から、形を決めた判断を選び、アーティファクト `decisions` にして、リンクを `## Tradeoffs` の最後に置く（「PR」の「証拠」）。続けて「PR のあと」を行う。
9. `babysit` を呼び、CI が green で未解決の thread がなくなるまで見張る。
10. `playbooks/shipping.md` を Read で読み、1 から行う。merge したときも、止まったときも、続けて `playbooks/reflect.md` の「毎回の記録」を行い、報告を出す。
   - shipping の 1 で owner が `kkhys` でなかったとき：ready にも merge にもしない。`bash <入口のスキルのディレクトリ>/../babysit/scripts/pr-watch.sh --pr <URL> --once` の snapshot で、`ci.is_green` が true でないか、`reviews.unresolved_thread_count` が 0 でなければ、見張りは green に着いていない。検証役を起動せず、止まっている理由を報告する。green に着いていて、`verification` の `## Verifier` に今の head（snapshot の `pr.head_sha`）での判定がなければ、Agent tool を `subagent_type: "base:verifier"` で 1 回だけ起動する。kickoff は PR の URL と head の SHA の 2 行だけで、`worker.md` の行も `model` も付けない。返った block を `artifact-templates.md` の `## Verifier` のとおりに `verification` に書き足し（`verification` がない PR では報告にだけ載せる）、判定を報告に書く。`FAIL` は内容を報告して止まり、直しには戻らない。

報告：目的、終わりの条件、許可、回した周の数、着地したもの、捨てたもの、述語の最後の状態。止まったときは、試したこと、分かったこと、次に試すなら何か。7 から 10 の段ごとに、呼んだスキルや道具と結果を 1 行ずつ書く。最後に `tools/show-me-your-work.md` の「注意」の節を置く。
