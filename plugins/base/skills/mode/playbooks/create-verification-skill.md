# 検証のスキルを作る、保つ

その repository での確かめ方（起動の仕方、確かめる画面や command、login の要否）を、その repository の `.claude/skills/verify-<app>/` にスキルとして書き残す。公式の `run` スキルは、repository に起動用のスキルがあれば先にそれを使うので、これが `run` と `recording-pr-qa` の土台になる。パスはどれも入口のスキルのディレクトリから。

止まる線：force-push、merge conflict の解消、データの削除、repository の外の人への連絡、product や設計の判断は、依頼が名指ししていない限り、止まってユーザーに聞く。merge と、draft から ready への切り替えは、owner が kkhys の repository では `playbooks/shipping.md` の条件で行い、ほかの repository では止まる。owner で変わることは `profiles.md` の行で決める。PR は `playbooks/opening-a-pr.md` の規約で draft にする。

入口は、確かめ方を手探りで見つけた作業の最後に、報告の中で「スキルにして残すか」を 1 行で提案する。owner が `kkhys` の repository なら、聞かずに下の「作る」を行って draft PR にする。それ以外は、ユーザーの答えを待つ。`.claude/skills/verify-*/` がすでにあれば、作らずに「保つ」を行う。

## 作る

書く相手は人ではなく、次の agent だ。その app を見たことのない agent が、作業の途中で、何も知らずに読む。

1. ユーザーではなく repository に聞く。観察できないことだけをユーザーに聞く。
   - 面：使う人が実際に触るものは何か。web UI、CLI や TUI、desktop app、API、library。複数あれば主なものを選び、残りを書き留める。
   - 起動：手元でどう始まるか。repository が自分で文書にしている dev の command（package の scripts、Makefile、README）を優先する。port、環境変数、seed のデータ、認証を控える。
   - 操作：agent がどう programmatic に触れるか。まず既存の道具（Playwright の spec、PTY の helper、curl できる endpoint、debug の port）。なければ汎用のやり方：web と Electron は browser、CLI と TUI は tmux か PTY、service は素の HTTP。
   - 観察：どんな証拠が取れるか。screenshot、端末の記録、response の body、log、exit code、DB の状態。
   - 分離：2 つの instance を並べて動かせるか（port、データのディレクトリ、profile）。できないなら、スキルにそう書く。共有の instance を二重に操作して壊すより、断るほうがよい。

   checkout がそのままでは build も起動もできないなら、先にそれを直すか、正確に報告する。壊れた土台に対して書いたスキルは、誤った手順を教える。
2. `.claude/skills/verify-<app>/SKILL.md` を書く。frontmatter は `name: verify-<app>` と、app、面、いつ使うかを名指しする `description`。書く前に `base:writing-for-agents` を Skill tool で呼ぶ。節は次の 6 つで、どれも 1 で実際に見つけたことで埋め、placeholder を残さない。
   - Launch：検証のために app を始める正確な command と、準備ができたことの見分け方（log の行、prompt）。空のデータのディレクトリから、migration と seed を含めて、使える状態まで届くこと。準備ができたとは、process が応えることではなく、使えることだ。止め方も書く。短命な CLI や TUI では、build を 1 回行い、操作のたびに分離した PTY か tmux の session を始める。
   - Doctor：「この instance は操作する価値があるか」に答える、読み取りだけの確認を 1 つ。process が上がっているか、正しい build か、port は自分のものか、認証は有効か。何かおかしいときに最初に走らせる。
   - Drive：この repository の本物の selector と command で書いた操作のやり方。座標や tab の順番ではなく、安定した手がかり（ARIA の label、data 属性、prompt の文字列、route の path）を使う。
   - Evidence：証明のために何を取り、どこに置くか。基準も書く：内部の setter や test 用の endpoint ではなく、本物の使う人の道を通す。最後の画面だけでなく、操作とその結果の状態を取る。見えるものと一緒に、副作用（書かれたファイル、入った行、送られた message）を確かめる。mock は、本番の境界がすでに外のシステムを切り離している所だけ。dry-run は、名前を信じず、何を飛ばすかを観察して確かめる。
   - Cleanup：実行が作った instance の片づけ方。process の名前で kill しない。自分が始めたものだけを止める。証拠は消さず、スキルが名指しする場所に残す。
   - Helpers：スキルが持つ script は実行可能にし、呼び方を本文に示す。
3. feature map を作る。`.claude/skills/verify-<app>/features/README.md`（baseline の前提、操作の決まり、証明と skip の報告、feature の一覧）と、使う人から見える feature ごとに 1 ファイル。最初は route、command、menu、docs から上位 3〜5 個。各ファイルは H1 と、使う人から見た振る舞いの 1 段落で始め、H2 を一字一句この 4 つ、この順に置く：`Sub-features`、`How to get to it (user POV)`、`Driving it with <harness>`、`Gotchas`。3 つ目は `Preconditions:` で始め、使う人の操作、正確な command、観察できる結果を組にして並べる。seed に前提が足りず道を通せないなら、失敗として報告し、理由を `Gotchas` に書く。通すために道を弱めない。
4. 渡す前に、できたスキルを証明する。自分の指示を端から端まで 1 回走らせる：launch、doctor、feature を 1 つ操作、証拠を取る、cleanup。cleanup のあとに、証拠が名指しした場所に残っていることを確かめる。落ちた所は直し、失敗した回のあとにも cleanup を走らせる。1 度も実行していないスキルは下書きで、成果物ではない。本物の代わりの環境で証明したなら、代わりの環境がやってくれた準備を並べ、未確認と書く。
5. `playbooks/opening-a-pr.md` で draft PR にする（文書とスキルだけの変更なので「PR のあと」の review は省く）。

## 保つ

feature map は、app が変わった瞬間に古くなる。「検証のスキルを点検して」と言われたとき、または `.claude/skills/verify-*/` がある repository で確かめ方が食い違ったときに行う。厳しさの単位は feature だ。すべての feature ファイルを source から見直し、すべての feature を実際に動かす。

結果は 3 つのどれかで、どれかを言う。`clean`：すべての feature を source と実物で見て、出すものがない。branch も PR も作らない。`changed`：証明できた文書、道具、map の直しを 1 つの PR で出す。`blocked`：見終えられなかったか、証明できた直しを安全に出せなかった。何が止めたかを正確に言う。

編集するのは検証のスキルのディレクトリだけ。product の code は直さない。map が書いている振る舞いを app がしなくなっていたら、文書のずれ（map を直す）か、product の劣化（報告する。文書で覆い隠さない）のどちらかだ。

1. 対象を見つける。launch と drive の節と feature map を持つスキル。候補が複数なら聞き、なければ止まって「作る」を指す。
2. index を整える。README と兄弟のファイルを突き合わせ、欠け、余り、重複、切れた項目を直す。
3. source の波。feature ファイルごとに、読み取りだけの subagent を 1 つ、並行で起動する。それぞれ、その feature がどう動くかを source から説明し、文書のずれを出典つきで挙げ、実物で確かめる手順を 1 つ返す。subagent は app を動かさず、ファイルも直さない。
4. 突き合わせる。重なる手順を、できるだけ少ない app の状態にまとめる。挙がったずれを抜き取りで確かめる。最近の変更から、map に欠けている面を探す。欠けていると言う前に、具体的な source の path を求める。
5. 実物の回。source がきれいに見えても行う。操作はすべて本体が持つ。すべての feature を 1 回以上動かし、3 つを守る：驚く動きのあとは doctor を通すまで操作しない。取った証拠はどの cleanup のあとも残る。操作が始めたものは、役目が終わったら残さない。doctor の失敗がスキルのずれなら、直して 1 回だけやり直し、それでも落ちたら `blocked`。届かない feature は、具体的な前提（認証、権限、OS、外の状態）と試した道を添えて `verified-unreachable` とする。
6. 仕分ける。使う人から見た説明の誤りや欠けは文書のずれで、直す。動いているのに道具が操作できないものは道具の欠けで、直して実物でもう一度動かす。app が本当に壊れているものは product の欠けで、ユーザーに記録して渡し、この PR には入れない。
7. `changed` なら、変えたファイルをすべて読み直してから、証明できた直しを 1 つの draft PR にする。`clean` と `blocked` は PR を作らず、結果と、見た範囲を正直に報告する。

報告：作ったときは、スキルのパス、6 つの節の要点、map に入れた feature、4 で走らせた command と残った証拠の場所、未確認の準備。保ったときは、3 つの結果のどれか、見た feature、届かなかった前提、確かめたずれ。
