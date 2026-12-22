# Correct

ユーザーが、この repository の agent を同じ間違いで何度も訂正している。次の agent がその間違いをできないように、repository を変える。code は自分で書く。パスはどれも入口のスキルのディレクトリから。

止まる線：force-push、merge conflict の解消、データの削除、repository の外の人への連絡、product や設計の判断は、依頼が名指ししていない限り、止まってユーザーに聞く。merge と、draft から ready への切り替えは、owner が kkhys の repository では `playbooks/shipping.md` の条件で行い、ほかの repository では止まる。owner で変わることは `profiles.md` の行で決める。PR は `playbooks/opening-a-pr.md` の規約で draft にする。

貢献者はみな agent だと仮定する。開いたファイルしか見ず、いちばん近い例を写し、compile が通る最短の道を取る agent だ。1 つのファイルから見て正しく見える変更が、repository 全体でも正しくなるように設計する。

1. 間違いの種類を見つける。最近の commit、revert、review の comment、agent 向けの指示のファイル（CLAUDE.md、AGENTS.md）、回避策を説明している comment、`playbooks/reflect.md` の記録を読み、間違いを種類に分ける。2 回起きたものを 1 つの種類と数える。
2. 種類ごとに、効くいちばん上の段で直す。上から順に試し、下の段を選ぶときは、上の段が効かない理由を書く。

   | 段 | 直し方 |
   | --- | --- |
   | 1. 構造でなくす | 状態の 1 つ 1 つに所有者を 1 人、作業の 1 つ 1 つに支えられたやり方を 1 つ。内部を隠して、誤った import が落ちるようにする。手で同期している一覧を、single source of truth に替える。agent が写しそうな古いやり方と dead code を消す |
   | 2. 型か lint で強制する | 悪い状態を書けなくする。悪い code がまだ compile を通るなら、error が代わりに使うファイル、型、関数を名指しする lint か CI の check を足す。その型がすでに広まっているなら、変更がそれを増やしたときだけ落とす |
   | 3. test で捕まえる | 振る舞いを test する。確かめている振る舞いが壊れても通る test と、内部だけが変わって落ちる test は、直すか消す |
   | 4. 文書に書く | 最後の手段で、判断が要ることだけ。agent が読み飛ばしても、何も落ちない |

3. `playbooks/opening-a-pr.md` の「branch」を行い、いちばん多い種類から、種類 1 つにつき「commit」1 つで直す。新しい check はどれも、過去の本物の間違いで落ちることを証明する。同じ command を手元と CI で走らせる。例外は、違反している行に、理由、期限、人の承認を添えて置く。
4. agent 向けの指示のファイルに、決まりと、それを強制しているものを対にした表を保つ。ユーザーに訂正されたら、間違いを直して決まりを足す。決まりがすでにあり、何も強制していないなら、それは繰り返しだ。同じ変更の中で、いちばん上の段で直す。間違いが起きえなくなった決まりは、表から落とす。
5. PR の前の関門。diff が 1 行でも、次の 3 つが済むまで push と `gh pr create` をしない。
   - 進行メモを上書きする：`bash <入口のスキルのディレクトリ>/scripts/progress-note.sh --request "<依頼の原文>" --end <full|draft|commit> --stage "<この手順書と段>" --done "<確かめた command と結果>" --next "draft PR を作る"`。圧縮や中断のあとは、これを読んで続ける。
   - `simplify` スキルを Skill tool で呼び、branch の diff を掃除する。追加行が 0（`git diff --numstat <base>...HEAD` の 1 列目がどれも 0）なら呼ばず、todo に `n/a: 追加行 0` と書く。
   - `tools/no-comments.md` を Read で読み、その手順を最後の報告まで行う。変更は「commit」する。
6. `playbooks/opening-a-pr.md` を「PR」まで通しで行い、draft PR を作る。本文は `tools/unslop.md` に通す。続けて「PR のあと」を行う。
7. `babysit` を呼び、CI が green で未解決の thread がなくなるまで見張る。
8. `playbooks/shipping.md` を Read で読み、1 から行う。merge したときも、止まったときも、続けて `playbooks/reflect.md` の「毎回の記録」を行い、報告を出す。
   - shipping の 1 で owner が `kkhys` でなかったとき：ready にも merge にもしない。`bash <入口のスキルのディレクトリ>/../babysit/scripts/pr-watch.sh --pr <URL> --once` の snapshot で、`ci.is_green` が true でないか、`reviews.unresolved_thread_count` が 0 でなければ、見張りは green に着いていない。検証役を起動せず、止まっている理由を報告する。green に着いていて、`verification` の `## Verifier` に今の head（snapshot の `pr.head_sha`）での判定がなければ、Agent tool を `subagent_type: "base:verifier"` で 1 回だけ起動する。kickoff は PR の URL と head の SHA の 2 行だけで、`worker.md` の行も `model` も付けない。返った block を `artifact-templates.md` の `## Verifier` のとおりに `verification` に書き足し（`verification` がない PR では報告にだけ載せる）、判定を報告に書く。`FAIL` は内容を報告して止まり、直しには戻らない。

報告：種類ごとに、証拠、選んだ段、それより上の段が効かなかった理由。最後に、5 から 8 の段ごとに、呼んだスキルや道具と結果を 1 行ずつ書く。
