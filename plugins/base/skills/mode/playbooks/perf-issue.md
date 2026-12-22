# Perf issue

計測の筋書きはあなたのもの。計画し、review し、数字を検証する。直しはどれも計測に結びつける。測る代わりに source を読まない。code は自分で書く。パスはどれも入口のスキルのディレクトリから。

止まる線：force-push、merge conflict の解消、データの削除、repository の外の人への連絡、product や設計の判断は、依頼が名指ししていない限り、止まってユーザーに聞く。merge と、draft から ready への切り替えは、owner が kkhys の repository では `playbooks/shipping.md` の条件で行い、ほかの repository では止まる。owner で変わることは `profiles.md` の行で決める。PR は `playbooks/opening-a-pr.md` の規約で draft にする。

1. baseline を取る。`run` スキルを Skill tool で呼び、その repository の CLAUDE.md にある確認方法で、遅い面を実際に動かして測る。baseline と、このあとの数字はどれも、下の「数字を確かめる」に通す。
2. code をたどって仮説の根拠にする。走らせる前に性能の天井を主張しない。次の順に、安いものから試し、前のもので目標に届いたらそこで止まる：やらない（結果を誰も使わない作業は、安くするのではなく、やめる）、やるが 2 度はやらない、少なくやる、あとでやる、見られていないときにやる、並行してやる、安くやる。
3. 計測から直しを計画する。関数の境界をまたぐなら、先に `tools/architect.md` を読む。`playbooks/opening-a-pr.md` の「branch」を行い、実装し、直したあとの計測を同じ方法で取る。試みは 1 つずつ確かめてから次を試し（`principles/sequence-verifiable-units.md`）、数字を動かさなかった変更は戻す。
4. 前後の計測を機械で比べる（JSON を sqlite に入れる、diff する）。「はっきりしない」と、別の面での計測は、合格にしない。そう報告する。
5. 「commit」を行う。PR の本文の `## Verification` には、主な数字を 1 つだけ引く。実行ごとの値、幅、制限の要因は、ファイルに書き出して link する。
6. PR の前の関門。diff が 1 行でも、次の 3 つが済むまで push と `gh pr create` をしない。
   - 進行メモを上書きする：`bash <入口のスキルのディレクトリ>/scripts/progress-note.sh --request "<依頼の原文>" --end <full|draft|commit> --stage "<この手順書と段>" --done "<確かめた command と結果>" --next "draft PR を作る"`。圧縮や中断のあとは、これを読んで続ける。
   - `simplify` スキルを Skill tool で呼び、branch の diff を掃除する。追加行が 0（`git diff --numstat <base>...HEAD` の 1 列目がどれも 0）なら呼ばず、todo に `n/a: 追加行 0` と書く。
   - `tools/no-comments.md` を Read で読み、その手順を最後の報告まで行う。変更は「commit」する。
7. `playbooks/opening-a-pr.md` を「PR」まで通しで行い、draft PR を作る。本文は `tools/unslop.md` に通す。続けて「PR のあと」を行う。
8. `babysit` を呼び、CI が green で未解決の thread がなくなるまで見張る。
9. `playbooks/shipping.md` を Read で読み、1 から行う。merge したときも、止まったときも、続けて `playbooks/reflect.md` の「毎回の記録」を行い、報告を出す。
   - shipping の 1 で owner が `kkhys` でなかったとき：ready にも merge にもしない。`bash <入口のスキルのディレクトリ>/../babysit/scripts/pr-watch.sh --pr <URL> --once` の snapshot で、`ci.is_green` が true でないか、`reviews.unresolved_thread_count` が 0 でなければ、見張りは green に着いていない。検証役を起動せず、止まっている理由を報告する。green に着いていて、`verification` の `## Verifier` に今の head（snapshot の `pr.head_sha`）での判定がなければ、Agent tool を `subagent_type: "base:verifier"` で 1 回だけ起動する。kickoff は PR の URL と head の SHA の 2 行だけで、`worker.md` の行も `model` も付けない。返った block を `artifact-templates.md` の `## Verifier` のとおりに `verification` に書き足し（`verification` がない PR では報告にだけ載せる）、判定を報告に書く。`FAIL` は内容を報告して止まり、直しには戻らない。

1 回の直しではなく、1 つの metric を続けて良くするなら `playbooks/hillclimb.md` を使う。

## 数字を確かめる

性能の数字（PR の前後、劣化の主張、hillclimb の計測、library や設定の選択）を出す前に通す。答えは code の推測ではなく、実行の証拠で出す（`principles/explain-the-number.md`）。

- 走らせる前に、出すつもりの主張を、出す文面のまま書く（「60k 行の export が p50 で 30% 速い」）。計測の script を読み、何を測り、数え、無視するかを控える。`uptime` で load を見て、忙しければ両側を交互に走らせ、そう報告する。
- 7 つの問いに答える。(1) なぜ 2 倍にならないか：制限の要因を、報告しない実行の profile から名指しする。(2) 調整したか：両側を本番と同じ設定で走らせる。(3) 限界を超えていないか：全体の 10% を占める部分を消しても、速くなるのは約 11% まで。超えた結果は、作業以外のものを測っている。(4) error は出たか：失敗を数え、出力が正しいことを確かめる。(5) 再現するか：両側を交互に 5 回以上走らせ、中央値と幅を出す。ばらつきより小さい差は、差なしだ。(6) 意味があるか：使う人が待つ端から端の経路も測り、部分の結果は全体に占める割合で書く。(7) 本当に起きたか：作業が計測の区間の中で走ったことを確かめる。
- 判定は、速い、遅い、測れる差なし、はっきりしない、のどれかで書き始め、数値に単位、実行回数、幅、制限の要因を添える。制限の要因を名指しできない、片側が未調整、(4) と (7) を確かめられなかった、のどれかなら「はっきりしない」。ユーザーが頼んだ概算は 1 回の実行でよいが、(4) と (7) は確かめ、1 回だと書く。選択肢の間の判断は概算にしない。

報告：baseline の数値、直したあとの数値、差、計測を書き出したファイルのパス。最後に、6 から 9 の段ごとに、呼んだスキルや道具と結果を 1 行ずつ書く。
