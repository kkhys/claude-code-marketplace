---
name: writing-for-agents
description: >-
  agent が読む文書 (skill、CLAUDE.md / AGENTS.md、agent 定義、reference) を
  書くときの lever 集。
when_to_use: >-
  SKILL.md、CLAUDE.md、AGENTS.md、agent 定義、reference を作る前と直す前に必ず読む。
  「スキルを書いて」「スキルを改善」「description を直して」「発火しない」
  "write a skill"。skill の発火が不安定なとき、文書を削るか分けるときも。
argument-hint: "[path of a document to audit (optional)]"
paths: "**/SKILL.md,**/CLAUDE.md,**/AGENTS.md,**/agents/*.md"
---

# Writing for Agents

agent が読む文書を書くための reference。skill でも、`AGENTS.md` / `CLAUDE.md` でも、
pointer の先にある文書でも同じだ。包み方は違っても書き方は変わらない。同じ lever が
どの文書も predictable にする。predictable とは、agent が毎回同じ output を出すこと
ではなく、毎回同じ process をたどることだ。

文書が skill なら `references/skill-mechanics.md` を読む。invocation の選び方、
invocation による分割、router skill を扱っている。frontmatter の key、サイズの上限、
description の切り詰めのルールは、この marketplace の CLAUDE.md にある。下書きと
eval のループは `skill-creator` にある。

`$ARGUMENTS` が文書を指しているなら、下の lever に照らして見出しごとに audit し、
修正を提案する。

## Context pointer

context pointer とは、agent の context の中に置かれた参照で、context の外にある
材料の名前を挙げ、そこへ届く条件を表すものだ。skill の description がその 1 つで、
`AGENTS.md` の中で文書の名前を挙げる 1 行も同じものだ。agent がいつ材料に届くか、
どれだけ確実に届くかを決めるのは、pointer の先ではなく pointer の言い回しだ。
必須の材料が弱い言い回しの pointer の先にあるなら、それは variance の bug だ。
まず言い回しを研ぎ、それで駄目なときだけ材料を inline する。

pointer の仕事は 2 つある。材料が何であるかを述べることと、そこへ届くきっかけに
なる branch を並べることだ (branch とは、その文書が扱う別々の場合のこと)。
常に読み込まれる pointer は 1 語ごとに毎ターン cost がかかるので、本文よりも
さらに厳しく削る:

- leading word を先頭に置く。leading word が trigger として働くのは pointer の中だ。
- trigger は branch ごとに 1 つ。1 つの branch を言い換えただけの同義語は、
  同じ branch を 2 回書いているにすぎない。本当に別々の branch だけを残す。
- 本文がすでに持っている identity は削る。

## 2 つの load

文書や pointer を 1 つ足すたびに、2 つの予算のどちらかを使う:

- Context load: 常に読み込まれる材料が agent の window にかける cost。
  `AGENTS.md` の 1 行、skill の description など、毎ターン context に載っている
  ものすべてで、発火してもしなくても token と attention を使う。
- Cognitive load: 人間にかかる cost。どの文書があり、どれをいつ使うかを覚えておく
  ことだ。人間が index になる。これは最小化すべき cost ではない。人間が主導権を
  持つための代金だ。人間の判断が効くところで使い、効かないところでは無くす。

pointer 経由でしか届かない材料は、pointer 自身の 1 行と引き換えに context load を
免れる。pointer が 1 つも無い材料は、すべて cognitive load に乗る。

## Information hierarchy

文書は 2 種類の内容でできている。step (agent が順に行う動作) と reference
(必要なときに参照する定義、ルール、事実) で、自由に混ざる。中心になる判断は、
それぞれを information hierarchy のどこに置くかだ。これは agent がどれだけすぐに
必要とするかで並べた ladder である:

1. In-file step: 主となる段。agent がすることを順に書く。
2. In-file reference: 必要なときに参照する。ここでは、対等なルールを平らに並べた
   形で問題ない。
3. Disclosed reference: 別ファイルに出したもの。context pointer で届き、
   pointer が発火したときだけ読み込まれる。

下ろす量が少なすぎると上が膨らみ、多すぎると agent が実際に必要とする材料を
隠してしまう。この綱引きが判断のすべてだ。

progressive disclosure は、ladder を下へ動かすことだ。本体のファイルから出して
pointer の先に置き、上を読みやすく保つ。主な目的は token の節約ではなく、
hierarchy を守ることにある。disclosure のいちばんきれいな判定基準は branch だ。
すべての branch が必要とするものは inline し、一部の branch しか届かないものは
pointer の先へ出す。disclose すべきだった in-file reference は step を埋もれさせ、
step に注意が向くかどうかを coin-flip にしてしまう。

co-location は、ファイルの中でこれと対になる考え方だ。ある概念の定義、ルール、
注意点を散らさずに 1 つの見出しの下に置く。1 か所を読めば隣も一緒に入ってくる。
(duplication とは別物だ。duplication は 1 つの意味を 2 か所で繰り返す。
散らすのは、1 つの意味を多くの場所に断片化する。)

sprawl は失敗の型で、どの行も生きていて重複が無くても、文書がただ長すぎる状態を
指す。余分な長さの上で attention が薄まる。直し方は ladder だ。reference を
pointer の先に disclose し、branch か sequence で分けて、それぞれの道筋が必要な
ものだけを運ぶようにする。

## Step と completion criteria

どの step も completion criterion で終わる。作業が終わったことを agent に知らせる
条件だ。これを lever にする性質が 2 つある:

- Clarity: agent が done と not-done を見分けられるか。あいまいな境界
  (「理解に達した」) は premature completion を招く。step を早く切り上げて
  しまうことだ。先に見えている step (post-completion step) が引っ張る力になり、
  criterion の clarity がそれに逆らう力になる。まず境界を研ぐ。どうしても
  あいまいさが残り、実際に急ぐ様子が見えたときに限り、sequence を分けて後の step を
  隠す。隠すことが効くのは、本物の context boundary (hand-off か subagent への
  dispatch) をまたぐときだけで、inline の呼び出しでは効かない。
- Demand: どれだけを求めるか。「変更した model をすべて説明できている」は徹底した
  作業を強いるが、「変更一覧を作る」は強いない。demand は legwork を引き出す。
  legwork とは、独立した step としては書かれず、言い回しの中に潜んでいる
  掘り下げのことだ。demand は step だけに掛かるものでもない。「すべての step を
  終えた」が sequence を縛るのと同じように、「すべてのルールを適用した」は
  平らな reference の本文を縛る。

最も強い criterion は、確かめられて、かつ exhaustive なものだ。

## いつ分けるか

1 つの文書を 2 つに分けると、2 つの load のどちらかを使う。だから、切る価値が
あるときだけ分ける:

- Sequence で: post-completion step のせいで agent が目の前の step を急ぎそうな
  ところで、step の並びを分ける。逆にも注意する。sequence を合わせると各 step から
  後の step が見えるようになり、premature completion を招く。
- Invocation で: skill に固有の話。`references/skill-mechanics.md` を見る。

## Leading word

leading word とは、model の pretraining にすでに住んでいる小さくまとまった概念で、
agent が文書を実行しながら考える道具にするものだ (lesson、fog of war、
tracer bullets)。文としてではなく token として繰り返すと、model がすでに持っている
prior を呼び込み、最少の token でふるまいの一帯をまるごと固定する。作った言葉は
prior を呼び込まない。pretrained な言葉がただでくれるものを、定義の token で
払うことになる。だから、まず既存の言葉を探す。

leading word は 2 か所で固定する。本文では execution だ。その言葉が出るたびに、
agent は同じふるまいに手を伸ばす。pointer では invocation だ。同じ言葉が自分の
prompt、文書、codebase にあると、agent はその共有された言葉を材料に結びつけ、
より確実に届く。

leading word に置き換えられる言い直しを探す。"fast, deterministic,
low-overhead" は tight (a tight loop) に、"a loop you believe in" は red
(the loop goes red on the bug, or it doesn't) にできる。token が減り、引っかかりは
鋭くなる。どの文書にもいくつかあると思って探しにいく。

この lever の隣にある失敗の型が negation だ。禁止で舵を取ると、禁じたふるまいを
context に引き込み、出にくくするどころか出やすくする。禁止が、それをやれという
指示として半分読まれてしまう。肯定形で prompt する。目標のふるまいを述べ、
禁じたいものは口にしない。禁止が居場所を得るのは、肯定形で言えない
hard guardrail のときだけだ。そのときも肯定形の目標と対にして、attention が
やるべきことに着地するようにする。

## Pruning

- 1 つの意味は single source of truth に置く。duplication は保守と token の
  cost がかかり、その意味を ladder の上で本来の段より目立たせてしまう。
  (leading word の意図しない裏返しでもある。leading word は token をわざと
  繰り返すが、意味は繰り返さない。)
- 環境も source of truth だ。`package.json` の scripts、設定ファイル、
  ディレクトリ構成、`--help` の出力がそうだ。それを書き写した文書は cache で、
  調べるのが高くつくときだけ load に見合う。cache するのは、agent が見ても
  分からないものだ。書かれていない慣習、選択の理由、どの設定も白状しない
  落とし穴である。ファイル 1 つ、コマンド 1 つで調べられることは環境に任せる。
  そこなら古くならない。
- 1 行ずつ relevance を確かめる。その行は、文書がすることにまだ関わっているか。
  pruning の規律が無いと、行き着く先は sediment だ。足すのは安全に感じ、消すのは
  危なく感じるので、古い層が積もっていく。短い文書のほうが relevant に保ちやすい。
- no-op を 1 文ずつ探す。model が default でもう従っている指示は、何も言わない
  ために load を払っている。判定は、default と比べてふるまいが変わるかどうかだ。
  これは model によって変わるので、議論ではなく文書を走らせて決める。落ちた文は、
  語を削るのではなく文ごと消す。この判定は leading word の採点にも使える。
  default に勝てないほど弱い言葉 (be thorough) は no-op で、直し方は別の技法では
  なく、もっと強い言葉 (relentless) だ。
