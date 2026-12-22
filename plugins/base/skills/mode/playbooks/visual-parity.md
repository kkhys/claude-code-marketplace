# Visual parity

pixel まで同じであることは、あなたのもの。baseline が仕様で、あなたはそれに触らない。同じかどうかは目ではなく、画像の diff で確かめる。code は自分で書く。パスはどれも入口のスキルのディレクトリから。

止まる線：force-push、merge conflict の解消、データの削除、repository の外の人への連絡、product や設計の判断は、依頼が名指ししていない限り、止まってユーザーに聞く。merge と、draft から ready への切り替えは、owner が kkhys の repository では `playbooks/shipping.md` の条件で行い、ほかの repository では止まる。owner で変わることは `profiles.md` の行で決める。PR は `playbooks/opening-a-pr.md` の規約で draft にする。

1. どの移行よりも先に、baseline を作る。今の component を状態ごとに screenshot する、見た目の regression の道具だ。2 つの実装を合わせるときは、目標の側も撮る。baseline がなければ、同じだとは主張できない。あとで足すものではなく、先に済ませる前提だ。
2. 近道をしないと宣言し、守る。道具を書き換えない。baseline を触らない。diff を通すために component の構造を変えない。baseline が誤って見えたら、直さずに止まって聞く。
3. `playbooks/opening-a-pr.md` の「branch」を行い、component を 1 つずつ移す。共有の部品は、先に済ませる段として最初に移す。そのあとの component が 3 つ以上あれば `playbooks/swarm.md` を読み、component ごとに持ち主を 1 人、別々の worktree で並行させる（`principles/separate-before-serializing-shared-state.md`）。
4. component ごとに、baseline との画像の diff で確かめる。`run` スキルを Skill tool で呼び、その repository の CLAUDE.md にある確認方法で、合う面を実際に動かして撮る。0 でない diff は不合格だ。pixel の差を調べ、diff が 0 になるまで、component ごとに直して撮り直す。同じ component で 3 周続けて差が縮まらなければ、止まって、差の画像と試したことを報告する。
5. 証拠は、PR を作ったあとにアーティファクトへ置く（`playbooks/opening-a-pr.md` の「証拠」）。component ごとの diff の数値は `verification` の `## Checks` に、baseline と今の対は `../pr-qa/references/ui-diff.md` の 4 から先のとおりに `ui-diff` にする。差の画像は `verification` の `## Screenshots` に添付する。script が 2 で終わったときだけ、PR の本文の `## Verification` に、component ごとの diff の数値と、画像のパスを置く。
6. PR の前の関門。diff が 1 行でも、次の 3 つが済むまで push と `gh pr create` をしない。
   - 進行メモを上書きする：`bash <入口のスキルのディレクトリ>/scripts/progress-note.sh --request "<依頼の原文>" --end <full|draft|commit> --stage "<この手順書と段>" --done "<確かめた command と結果>" --next "draft PR を作る"`。圧縮や中断のあとは、これを読んで続ける。
   - `simplify` スキルを Skill tool で呼び、branch の diff を掃除する。追加行が 0（`git diff --numstat <base>...HEAD` の 1 列目がどれも 0）なら呼ばず、todo に `n/a: 追加行 0` と書く。
   - `tools/no-comments.md` を Read で読み、その手順を最後の報告まで行う。変更は「commit」する。
7. `playbooks/opening-a-pr.md` を「PR」まで通しで行い、draft PR を作る。PR は component ごとか、安全なまとまりごとに分ける。本文は `tools/unslop.md` に通す。続けて「PR のあと」を行う。
8. `babysit` を呼び、CI が green で未解決の thread がなくなるまで見張る。
9. `playbooks/shipping.md` を Read で読み、1 から行う。merge したときも、止まったときも、続けて `playbooks/reflect.md` の「毎回の記録」を行い、報告を出す。
   - shipping の 1 で owner が `kkhys` でなかったとき：ready にも merge にもしない。`bash <入口のスキルのディレクトリ>/../babysit/scripts/pr-watch.sh --pr <URL> --once` の snapshot で、`ci.is_green` が true でないか、`reviews.unresolved_thread_count` が 0 でなければ、見張りは green に着いていない。検証役を起動せず、止まっている理由を報告する。green に着いていて、`verification` の `## Verifier` に今の head（snapshot の `pr.head_sha`）での判定がなければ、Agent tool を `subagent_type: "base:verifier"` で 1 回だけ起動する。kickoff は PR の URL と head の SHA の 2 行だけで、`worker.md` の行も `model` も付けない。返った block を `artifact-templates.md` の `## Verifier` のとおりに `verification` に書き足し（`verification` がない PR では報告にだけ載せる）、判定を報告に書く。`FAIL` は内容を報告して止まり、直しには戻らない。

報告：移した component、それぞれの diff の結果、baseline の道具の場所、残っているもの。最後に、6 から 9 の段ごとに、呼んだスキルや道具と結果を 1 行ずつ書く。
