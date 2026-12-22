# Hillclimb

metric と、実験の正しさはあなたのもの。測れる 1 つのものを、目標に向けて繰り返し良くする loop だ。1 回の直しは `playbooks/bug-fix.md` か `playbooks/perf-issue.md` で行う。code は自分で書く。パスはどれも入口のスキルのディレクトリから。

止まる線：force-push、merge conflict の解消、データの削除、repository の外の人への連絡、product や設計の判断は、依頼が名指ししていない限り、止まってユーザーに聞く。merge と、draft から ready への切り替えは、owner が kkhys の repository では `playbooks/shipping.md` の条件で行い、ほかの repository では止まる。owner で変わることは `profiles.md` の行で決める。PR は `playbooks/opening-a-pr.md` の規約で draft にする。

中心の規律は、変更 1 つ、計測 1 つ、残すか戻すか。確かめていない変更を積まない。code を読んだだけで勝ちを主張しない（`principles/prove-it-works.md`）。始める前に、`playbooks/autonomous-run.md` の「始める前に」の 4 つをそろえ、その 4 行を返答に書く。

1. metric を選ぶ前に、workload と architecture を押さえる。対象をたどり、結果を動かしうる現実の workload の次元（データの大きさ、履歴、状態、並行度）を名指しし、ユーザーの不満を再現する case を選ぶ。再現する case がなければ、hillclimb せずに再現を直す。そのうえで、metric を 1 つ、良くなる向き、判定できる止める述語を決める。述語は目標と、試みの回数の下限を組にする（「baseline より 50% 以上良く、かつ 10 周以上」）。運のよい早い勝ちで終わらせないためだ。ユーザーが数字を出していればそれを使い、なければ自分で決めて 1 行で報告する。
2. 計測の道具を作り、感度を証明し、凍結する（`principles/build-the-lever.md`）。対照的な現実の workload を走らせ、対象の case が症状を再現し、易しい case が期待どおりに分かれることを確かめる。見分けられなければ、workload か metric を直す。凍結の前に `playbooks/perf-issue.md` の「数字を確かめる」に通し、error の数と、行った作業の数を出力させる。凍結したら、1 つの command が、noise を越えるだけ標本を取った metric を出す（1 回ではなく、5 回以上の中央値）。変更の前に、baseline の metric と、regression の関門（通り続けなければならない test）が green の実行を記録する。
3. `playbooks/opening-a-pr.md` の「branch」を行ってから、`tools/show-me-your-work.md` で判断の記録を開く。記録の置き場は branch で決まるので、branch より先に開くと 2 つに割れる。1 周 1 行で、decision に仮説と変更、evidence に前後の数値と commit、result に `kept` か `reverted` を書く。毎周の前に読む。
4. 仮説はどれも 1 の architecture に根ざし、具体的な仕組みを名指しする（「X は最初の描画を止めるので、起動の経路から外して遅らせる」。「何かを memo 化してみる」ではない）。性能の metric なら、`playbooks/perf-issue.md` の 2 の順に並べる。借りるのは順番だけで、その段の止める決まりは借りない。
5. 1 周に仮説 1 つで回す。
   - 範囲を絞って変更を書く。独立した仮説が 2 つ以上あるときは subagent に並行で渡してよい。そのときは Agent tool の `isolation: "worktree"` で 1 つずつ別の worktree にする（`principles/separate-before-serializing-shared-state.md`）。
   - 凍結した道具で前後を測り、regression の関門を走らせる。
   - 採るのは、metric が noise を越えて動き、関門が green のままのときだけ。そうでなければ、変更を丸ごと戻す。「効くかもしれない」調整は残さない。
   - 採った修正 1 つにつき「commit」を 1 つ。変えたファイルだけを名指しで stage する。採っても戻しても、記録に 1 行書く。
   - 無人で走るなら、`playbooks/autonomous-run.md` の 2 から起こし方だけを借りる。
6. 最初の頭打ちを越える。却下が 3 周続いたら、攻め方の種類を変える（惜しかった案を組み合わせる、source を読み直す、もっと大胆な案を試す）。種類を変えたあとも 3 周続けて metric が動かなければ、逃げ道のとおりに止まる。正しさと単純さは数字より上だ。振る舞いを壊す勝ちは戻し、数字を保つ単純化は残す（`principles/laziness-protocol.md`）。
7. 述語が満たされたら止まる。残りの案が小さく、cost に見合わないときも止まる。述語をゆるめて満たさない。安い未試行の仮説が残っているうちはやめない。
8. PR の前の関門。diff が 1 行でも、次の 3 つが済むまで push と `gh pr create` をしない。
   - 進行メモを上書きする：`bash <入口のスキルのディレクトリ>/scripts/progress-note.sh --request "<依頼の原文>" --end <full|draft|commit> --stage "<この手順書と段>" --done "<確かめた command と結果>" --next "draft PR を作る"`。圧縮や中断のあとは、これを読んで続ける。
   - `simplify` スキルを Skill tool で呼び、branch の diff を掃除する。追加行が 0（`git diff --numstat <base>...HEAD` の 1 列目がどれも 0）なら呼ばず、todo に `n/a: 追加行 0` と書く。
   - `tools/no-comments.md` を Read で読み、その手順を最後の報告まで行う。変更は「commit」する。
9. `playbooks/opening-a-pr.md` を「PR」まで通しで行い、draft PR を作る。採った commit は、入れた順のまま出す。本文は `tools/unslop.md` に通す。続けて「PR のあと」を行う。
10. `babysit` を呼び、CI が green で未解決の thread がなくなるまで見張る。
11. `playbooks/shipping.md` を Read で読み、1 から行う。merge したときも、止まったときも、続けて `playbooks/reflect.md` の「毎回の記録」を行い、報告を出す。
   - shipping の 1 で owner が `kkhys` でなかったとき：ready にも merge にもしない。`bash <入口のスキルのディレクトリ>/../babysit/scripts/pr-watch.sh --pr <URL> --once` の snapshot で、`ci.is_green` が true でないか、`reviews.unresolved_thread_count` が 0 でなければ、見張りは green に着いていない。検証役を起動せず、止まっている理由を報告する。green に着いていて、`verification` の `## Verifier` に今の head（snapshot の `pr.head_sha`）での判定がなければ、Agent tool を `subagent_type: "base:verifier"` で 1 回だけ起動する。kickoff は PR の URL と head の SHA の 2 行だけで、`worker.md` の行も `model` も付けない。返った block を `artifact-templates.md` の `## Verifier` のとおりに `verification` に書き足し（`verification` がない PR では報告にだけ載せる）、判定を報告に書く。`FAIL` は内容を報告して止まり、直しには戻らない。

報告：metric と目標、baseline から最後までの数値と差の割合、回した周の数（採った数と戻した数）、採った修正を 1 つ 1 行で、判断の記録のパス、さらに押すなら次に試すいちばん良い案。8 から 11 の段ごとに、呼んだスキルや道具と結果を 1 行ずつ書く。最後に `tools/show-me-your-work.md` の「注意」の節を置く。
