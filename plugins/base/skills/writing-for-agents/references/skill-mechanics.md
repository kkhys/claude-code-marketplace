# Skill mechanics

`writing-for-agents` のうち skill に固有の枝で、書く文書が skill のときに何が変わるかを
扱う。書き方のそれ以外はすべて `SKILL.md` の共通の reference にある。frontmatter の
key とサイズの上限は、この marketplace の CLAUDE.md にある。

## Invocation

選択肢は 2 つで、2 種類の load を引き換えにする:

- model-invoked な skill は `description` を持つので、agent が自分の判断で起動でき、
  ほかの skill からも届く。名前を打って呼ぶこともできる。model-invocation は
  いつでもユーザーからの呼び出しを含む。description は skill の最上位の
  context pointer で、常に読み込まれたままになる。見つけてもらえる代わりに、
  context load を払い続ける。中身がすべて reference の model-invoked な skill は、
  複数の skill が共有する reference の置き場にもなる。ほかの skill はその skill を
  invoke して届く。Mechanics: `disable-model-invocation` を書かず、model 向けの
  `description` と、trigger の枝を持つ `when_to_use` を書く (`SKILL.md` の
  pointer のルールがそのまま当てはまる)。
- user-invoked な skill は description を agent の手の届かないところへ外す。
  名前を打つ人間だけが invoke でき、ほかの skill からは呼べない。context load は
  ゼロだが、cognitive load を使う。その skill があることを覚えておく index は
  あなた自身だ。Mechanics: `disable-model-invocation: true` を設定する。
  `description` は人間向けになり、1 行の要約にして trigger の一覧を外し、
  `when_to_use` は書かない。
- 3 つ目の mode の `user-invocable: false` は、skill を model から届くままにして
  `/` メニューからは外す。ユーザーの操作として意味を持たない背景知識に使う。

model-invocation を選ぶのは、agent が自力でその skill に届く必要があるときか、
ほかの skill が届く必要があるときだけにする。手で起動するだけなら user-invoked にして、
context load を払わない。

2 つの user-invoked な skill がどちらも必要とする共有の reference は、どちらにも
置けない。description が無いので、互いに相手を起動できないからだ。skill の仕組みの
外にある普通のファイルへ出す。どの skill からも指せる外部の reference になる。

## Invocation による分割

model-invoked な skill を切り出すのは、それ単独で trigger になるべきはっきりした
leading word があるとき (実際に自分の prompt で使っている trigger word のこと) か、
ほかの skill がそこへ届く必要があるときだ。常に読み込まれる description が 1 つ増える
分の context load を払うので、単独で届くことにそれだけの価値がなければならない。

## Router skill

user-invoked な skill が覚えきれないほど増えたら、積み上がった cognitive load は
router skill で解消する。ほかの skill の名前と、それぞれをいつ使うかを並べた
user-invoked な skill 1 つで、人間は多数の代わりに 1 つだけ覚えればよくなる。
router はヒントを出せるだけで、起動はできない。user-invoked な skill には
description が無いので、人間以外は届かない。
