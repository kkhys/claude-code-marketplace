# Skill mechanics

`playbooks/authoring-a-skill.md` の 1 が指す、Claude Code に固有の事実。書く文書が skill のときに何が変わるかを扱う。公式の `skill-creator` はここにあることを持たない。出どころは https://code.claude.com/docs/en/skills と https://code.claude.com/docs/en/sub-agents で、食い違ったら公式に合わせる。

## Invocation

選択肢は 2 つで、2 種類の load を引き換えにする。

- model-invoked な skill は `description` を持つ。agent が自分の判断で起動でき、ほかの skill からも届き、名前を打って呼ぶこともできる（model-invocation はユーザーからの呼び出しを常に含む）。description は skill の最上位の context pointer で、常に読み込まれている。見つけてもらえる代わりに、context load を払い続ける。中身がすべて reference の model-invoked な skill は、複数の skill が共有する reference の置き場にもなる。ほかの skill はその skill を invoke して届く。Mechanics：`disable-model-invocation` を書かず、model 向けの `description` と、trigger の枝を持つ `when_to_use` を書く（`playbooks/authoring-a-skill.md` の pointer の lever がそのまま当てはまる）。
- user-invoked な skill は、description を agent の手の届かないところへ外す。invoke できるのは名前を打つ人間だけだ。Skill tool からは呼べず、agent 定義の `skills` での読み込みもできない。context load はゼロだが、cognitive load を使う。その skill があることを覚えておく index はあなた自身だ。Mechanics：`disable-model-invocation: true` を設定する。`description` は人間向けの 1 行の要約にして trigger の一覧を外し、`when_to_use` は書かない。
- 3 つ目の mode の `user-invocable: false` は、skill を model から届くままにして `/` メニューから外す。ユーザーの操作として意味を持たない背景知識に使う。

model-invocation を選ぶのは、agent が自力でその skill に届く必要があるときか、ほかの skill が届く必要があるときだけ。手で起動するだけなら user-invoked にして、context load を払わない。

2 つの user-invoked な skill がどちらも必要とする reference は、どちらにも置けない。description が無く、互いに相手を起動できないからだ。skill の仕組みの外にある普通のファイルへ出す。どの skill からも指せる外部の reference になる。

## Invocation による分割

model-invoked な skill を切り出すのは、単独で trigger になるべきはっきりした leading word があるとき（実際に自分の prompt で使っている trigger word のこと）か、ほかの skill がそこへ届く必要があるときだ。常に読み込まれる description が 1 つ増える分の context load を払うので、単独で届くことにそれだけの価値が要る。

## Router skill

user-invoked な skill が覚えきれないほど増えたら、積み上がった cognitive load は router skill で解消する。ほかの skill の名前と、それぞれをいつ使うかを並べた user-invoked な skill 1 つだ。人間は多数の代わりに 1 つだけ覚えればよい。router はヒントを出せるだけで、起動はできない。user-invoked な skill には description が無いので、人間以外は届かない。

## frontmatter の効き方

- `model` が効くのは、人が `/名前` で打った turn だけだ。Claude が呼んだときは、セッションのモデルのまま進む。モデルを分けたい役目は、スキルではなく agent 定義の `model` と `effort` に書く。
- `allowed-tools` は制限ではない。スキルが呼ばれているあいだ、確認なしで使える道具の事前承認だ。載っていない道具も、権限の設定のとおりに使える。禁じるのは `disallowed-tools`。
- `description` と `when_to_use` は、合わせて 1,536 文字で切られる。一覧全体の予算は context の 1% で、あふれると、呼ばれることの少ないスキルの説明から落ちる。主な使いどころを `description` の先頭に書く。
- 圧縮のあとに残るのは、スキルごとに直近の呼び出しの先頭 5,000 token で、全体で 25,000 token まで。必ず守る決まりは `SKILL.md` の先頭に置く。
- `context: fork` のスキルは会話の履歴を見ない。`background` の既定は `true` で、呼んだ側が同じ turn で結果を使うなら `false` にする。
- plugin の agent 定義では、`hooks`、`mcpServers`、`permissionMode` は無視される。`tools` は許可の一覧で、省くとすべての道具を引き継ぐ。`maxTurns` に達すると、出力は途中のものとして返る。`isolation: worktree` の worktree は、親の HEAD ではなく default branch から作られる。

## 置き換え

`$ARGUMENTS`、`$N`、`${CLAUDE_SKILL_DIR}`、`${CLAUDE_PROJECT_DIR}`、`${CLAUDE_SESSION_ID}`、`${CLAUDE_EFFORT}` と、`` !`cmd` `` の実行結果の差し込みは、スキルが呼ばれて本文が読み込まれるときに働く。Read で開いた `SKILL.md` は、ファイルの文字のままだ。だから、Read で読ませる文書（手順書、道具、原則）は、パスを入口のスキルのディレクトリから書き、要る command を本文に書く。スクリプトを `${CLAUDE_SKILL_DIR}` で指すスキルは、Skill tool で呼べる設定（`disable-model-invocation` なし）のまま残す。
