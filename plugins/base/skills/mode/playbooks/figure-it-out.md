# Figure it out

どの手順書にも合わない作業（大きな migration、野心的で何段もある変更、ユーザーが席を外してあとで review する作業）では、手順書を設計する。code より先の成果物は、作業の流れそのものだ。厳しさを作業に合わせ、科学的に進め、ユーザーがあとで監査できる判断の跡を残す段の並びを作る。パスはどれも入口のスキルのディレクトリから。

止まる線：force-push、merge conflict の解消、データの削除、repository の外の人への連絡、product や設計の判断は、依頼が名指ししていない限り、止まってユーザーに聞く。merge と、draft から ready への切り替えは、owner が kkhys の repository では `playbooks/shipping.md` の条件で行い、ほかの repository では止まる。owner で変わることは `profiles.md` の行で決める。PR は `playbooks/opening-a-pr.md` の規約で draft にする。

下の A から E を todo に写してから始める。

## A. 枠を決める

先に足場を固め、それから約束する。次の 3 つを言えるまで、走り始めない。

- 完了の定義。反証できる述語にする（`principles/prove-it-works.md`）。
- 範囲。数で書く：おおよその単位の数と手間、足場を固める中で見つかった障害。
- 厳しさの水準。高いほうに寄せる。戻れない判断と、影響の広い段は厳しく、取り消せて影響の小さい段はゆるく。厳しさとは関門と成果物のことで、「がんばる」ことではない。

長い実行に入る前に、枠と tradeoff を見せる。取り消せる作業は進めるが（`principles/never-block-on-the-human.md`）、数時間かかる実行は 1 回だけ確認を取る。長く任された作業なら、`playbooks/autonomous-run.md` の「始める前に」の 4 つもここでそろえる。

## B. 流れを設計する

単独で着地できる最小の単位に分ける。いちばん危ない未知から先に並べる。足場と検証は feature より前に置く（`principles/foundational-thinking.md`）。

- 作業の前に検証の道具を作り、変更前の状態から baseline を取る。確認が「古い値と新しい値」として読めるようにするためだ。
- 戻れない設計の判断には `tools/architect.md` を使い、案が割れるなら `playbooks/arena.md` を読む。形がすでに具体的な機械的な作業では飛ばす。決まった設計にもう 1 回 arena をかけるのは作りすぎだ（`principles/laziness-protocol.md`）。
- 何を並行にするかを決める。並行にするのは継ぎ目をまたぐものだけで、独立した単位が 3 つ以上あるときに `playbooks/swarm.md` を読む。書く worker には 1 つずつ別の worktree を与える（`principles/separate-before-serializing-shared-state.md`）。
- 設計した段の一覧を書き出す。ユーザーが review するのはこの一覧だ。

設計した段を、C と D の間の具体的な項目として todo に足し、1 つずつ C の規律で実行する。D の記録は最後にまとめず、段が着地するたびに 1 行書く。

## C. loop を回す

単位はどれも実験だ。仮説を述べ、最小の変更を入れ、本物に対して述語で測り、進んだら残し、進まなければ戻す。確認を最後にまとめず、次の単位の前に 1 つずつ確かめる（`principles/sequence-verifiable-units.md`）。

- 自己申告ではなく、成果物を調べて確かめる。あまりに簡単に通ったら、システムより先に観測の方法を疑う。
- 任せた作業には判定役を付ける。worker が関門をすり抜けたら、やり直させて取り決めを固める。関門そのものが誤っているなら、迂回せず、関門を別の変更で直す。
- 判定は VERIFIED、NOT VERIFIED、INCONCLUSIVE のどれか。INCONCLUSIVE は合格ではない。否定の結果を隠さない。

## D. 監査の跡を残す

`tools/show-me-your-work.md` で記録する。この手順書の作業はたいてい、レビュアーが PR で読めるように記録を commit するだけの大きさがある。記録と diff があって初めて、ユーザーは戻ってきて作業を信用できる。

## E. 確かめて返す

全体を、道具の上だけでなく本物の product の上で、A の述語に照らして確かめる。繰り返し出た訂正は、関門、lint の規則、check、script として埋め込む（`principles/encode-lessons-in-structure.md`）。code を変えたなら、`playbooks/feature.md` の「PR の前の関門」から最後の段までを行う。

報告：設計した手順、厳しさの水準とその理由、判断の記録のパス、述語に照らして確かめたこと、まだ開いていること。最後に `tools/show-me-your-work.md` の「注意」の節を置く。
