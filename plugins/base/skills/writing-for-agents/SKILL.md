---
name: writing-for-agents
description: >-
  agent が読む文書（skill、CLAUDE.md / AGENTS.md、agent 定義、reference）を
  書くときの lever 集。
when_to_use: >-
  SKILL.md、CLAUDE.md、AGENTS.md、agent 定義、reference を作る前と直す前に必ず読む。
  「スキルを書いて」「スキルを改善」「description を直して」「発火しない」
  "write a skill"。skill の発火が不安定なとき、文書を削るか分けるときも。
argument-hint: "[path of a document to audit (optional)]"
paths: "**/SKILL.md,**/CLAUDE.md,**/AGENTS.md,**/agents/*.md"
---

# Writing for Agents

agent が読む文書を書くための reference。skill でも、`AGENTS.md` / `CLAUDE.md` でも、pointer の先の文書でも、書き方は同じだ。同じ lever がどの文書も predictable にする。predictable とは、agent が毎回同じ output を出すことではなく、毎回同じ process をたどること。

文書が skill なら `references/skill-mechanics.md` を読む。invocation の選び方、invocation による分割、router skill を扱う。frontmatter の key、サイズの上限、description の切り詰めは、この marketplace の CLAUDE.md にある。下書きと eval のループは `skill-creator` にある。

`$ARGUMENTS` が文書を指しているなら、下の lever に照らして見出しごとに audit し、修正を提案する。

## Context pointer

context pointer は、agent の context の中に置く参照だ。context の外にある材料を名指しし、そこへ届く条件を表す。skill の description も、`AGENTS.md` で文書の名前を挙げる 1 行も、context pointer だ。agent がいつ、どれだけ確実に材料へ届くかを決めるのは、pointer の先ではなく pointer の言い回しだ。必須の材料が弱い言い回しの pointer の先にあるなら、それは variance の bug だ。まず言い回しを研ぎ、それで駄目なときだけ材料を inline する。

pointer の仕事は 2 つ。材料が何かを述べることと、そこへ届くきっかけになる branch を並べること（branch とは、その文書が扱う別々の場合）。常に読み込まれる pointer は 1 語ごとに毎ターン cost がかかるので、本文より厳しく削る。

- leading word を先頭に置く。leading word が trigger として働くのは pointer の中だ。
- trigger は branch ごとに 1 つ。同じ branch を言い換えた同義語は、同じ branch を 2 回書いているにすぎない。本当に別々の branch だけを残す。
- 本文がすでに持っている identity は削る。

## 2 つの load

文書や pointer を 1 つ足すたびに、2 つの予算のどちらかを使う。

- Context load：常に読み込まれる材料が agent の window にかける cost。`AGENTS.md` の 1 行、skill の description など、毎ターン context に載るものすべて。発火してもしなくても token と attention を使う。
- Cognitive load：人間にかかる cost。どの文書があり、どれをいつ使うかを覚えておくこと。人間が index になる。最小化すべき cost ではなく、人間が主導権を持つための代金だ。人間の判断が効くところで使い、効かないところでは無くす。

pointer 経由でしか届かない材料は、pointer 自身の 1 行と引き換えに context load を免れる。pointer が 1 つも無い材料は、すべて cognitive load に乗る。

## Information hierarchy

文書の内容は 2 種類で、自由に混ざる。step（agent が順に行う動作）と reference（必要なときに引く定義、ルール、事実）だ。中心になる判断は、それぞれを information hierarchy のどこに置くか。information hierarchy は、agent がどれだけすぐに必要とするかで並べた ladder だ。

1. In-file step：主となる段。agent がすることを順に書く。
2. In-file reference：必要なときに引く。対等なルールを平らに並べてよい。
3. Disclosed reference：別ファイルに出したもの。context pointer で届き、pointer が発火したときだけ読み込まれる。

下ろす量が少なければ上が膨らみ、多ければ agent が実際に必要とする材料が隠れる。この綱引きが判断のすべてだ。

progressive disclosure は、ladder を下へ動かすこと。本体のファイルから出して pointer の先に置き、上を読みやすく保つ。主な目的は token の節約ではなく、hierarchy を守ることだ。disclosure の判定基準でいちばんきれいなのは branch だ。すべての branch が必要とするものは inline し、一部の branch しか届かないものは pointer の先へ出す。disclose すべきだった in-file reference は step を埋もれさせ、step に注意が向くかどうかを coin-flip にする。

co-location は、ファイルの中でこれと対になる考え方だ。ある概念の定義、ルール、注意点を散らさず、1 つの見出しの下に置く。1 か所を読めば隣も一緒に入ってくる。（duplication とは別物だ。duplication は 1 つの意味を 2 か所で繰り返す。散らすと、1 つの意味が多くの場所に断片化する。）

sprawl は失敗の型だ。どの行も生きていて重複が無いのに、文書がただ長すぎる。余分な長さの上で attention が薄まる。直し方は ladder だ。reference を pointer の先に disclose し、branch か sequence で分けて、それぞれの道筋が必要なものだけを運ぶようにする。

## Step と completion criteria

どの step も completion criterion で終わる。作業が終わったことを agent に知らせる条件だ。これを lever にする性質が 2 つある。

- Clarity：agent が done と not-done を見分けられるか。あいまいな境界（「理解に達した」）は premature completion、つまり step の早すぎる切り上げを招く。先に見えている step（post-completion step）が引っ張り、criterion の clarity がそれに逆らう。まず境界を研ぐ。それでもあいまいさが残り、実際に急ぐ様子が見えたときに限り、sequence を分けて後の step を隠す。隠すのが効くのは本物の context boundary（hand-off か subagent への dispatch）をまたぐときだけで、inline の呼び出しでは効かない。
- Demand：どれだけを求めるか。「変更した model をすべて説明できている」は徹底した作業を強いるが、「変更一覧を作る」は強いない。demand は legwork を引き出す。legwork とは、独立した step としては書かれず、言い回しの中に潜んでいる掘り下げのこと。demand が掛かるのは step だけではない。「すべての step を終えた」が sequence を縛るように、「すべてのルールを適用した」は平らな reference の本文を縛る。

最も強い criterion は、確かめられて、かつ exhaustive なものだ。

## いつ分けるか

文書を 2 つに分けると、2 つの load のどちらかを使う。切る価値があるときだけ分ける。

- Sequence で：post-completion step のせいで agent が目の前の step を急ぎそうなところで、step の並びを分ける。逆にも注意する。sequence を合わせると、各 step から後の step が見え、premature completion を招く。
- Invocation で：skill に固有の話。`references/skill-mechanics.md` を見る。

## Leading word

leading word は、model の pretraining にすでに住んでいる、小さくまとまった概念だ（lesson、fog of war、tracer bullets）。agent が文書を実行しながら考える道具になる。文としてではなく token として繰り返すと、model がすでに持っている prior を呼び込み、最少の token でふるまいの一帯をまるごと固定する。作った言葉は prior を呼び込まない。pretrained な言葉がただでくれるものを、定義の token で払うことになる。だから、まず既存の言葉を探す。

leading word は 2 か所で固定する。本文では execution。その言葉が出るたびに、agent は同じふるまいに手を伸ばす。pointer では invocation。同じ言葉が自分の prompt、文書、codebase にあると、agent はその言葉を材料に結びつけ、より確実に届く。

leading word に置き換えられる言い直しを探す。"fast, deterministic, low-overhead" は tight（a tight loop）に、"a loop you believe in" は red（the loop goes red on the bug, or it doesn't）にできる。token が減り、引っかかりは鋭くなる。どの文書にもいくつかあると思って探す。

この lever の隣にある失敗の型が negation だ。禁止で舵を取ると、禁じたふるまいを context に引き込み、かえって出やすくする。禁止が、それをやれという指示として半分読まれるからだ。肯定形で prompt する。目標のふるまいを述べ、禁じたいものは口にしない。禁止が居場所を得るのは、肯定形で言えない hard guardrail のときだけ。そのときも肯定形の目標と対にして、attention がやるべきことに着地するようにする。

## Pruning

- 1 つの意味は single source of truth に置く。duplication は保守と token の cost がかかり、その意味を ladder の上で本来の段より目立たせる。（leading word の意図しない裏返しでもある。leading word は token をわざと繰り返すが、意味は繰り返さない。）
- 環境も source of truth だ。`package.json` の scripts、設定ファイル、ディレクトリ構成、`--help` の出力がそうだ。それを書き写した文書は cache で、調べるのが高くつくときだけ load に見合う。cache するのは、agent が見ても分からないもの。書かれていない慣習、選択の理由、どの設定も白状しない落とし穴だ。ファイル 1 つ、コマンド 1 つで調べられることは環境に任せる。そこなら古くならない。
- 1 行ずつ relevance を確かめる。その行は、文書がすることにまだ関わっているか。pruning の規律が無いと、行き着く先は sediment だ。足すのは安全に感じ、消すのは危なく感じるので、古い層が積もる。短い文書のほうが relevant に保ちやすい。
- no-op を 1 文ずつ探す。model が default でもう従っている指示は、何も言わないために load を払っている。判定は、default と比べてふるまいが変わるかどうか。model によって変わるので、議論ではなく文書を走らせて決める。落ちた文は、語を削るのではなく文ごと消す。この判定は leading word の採点にも使える。default に勝てないほど弱い言葉（be thorough）は no-op で、直し方は別の技法ではなく、もっと強い言葉（relentless）だ。
