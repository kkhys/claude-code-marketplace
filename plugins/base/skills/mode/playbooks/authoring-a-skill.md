# スキルを書く、直す

スキルの声はあなたのもの。対象は、スキル、手順書、原則、agent 定義、CLAUDE.md、AGENTS.md。パスはどれも入口のスキルのディレクトリから。

止まる線：force-push、merge conflict の解消、データの削除、repository の外の人への連絡、product や設計の判断は、依頼が名指ししていない限り、止まってユーザーに聞く。merge と、draft から ready への切り替えは、owner が kkhys の repository では `playbooks/shipping.md` の条件で行い、ほかの repository では止まる。owner で変わることは `profiles.md` の行で決める。PR は `playbooks/opening-a-pr.md` の規約で draft にする。

1. 書く。セッションのスキル一覧に公式の `skill-creator` があれば、Skill tool で呼んで書く。なければ https://code.claude.com/docs/en/skills の形式に従う。Claude Code に固有の事実（frontmatter の効き方、置き換え、fork と background）は `references/skill-mechanics.md` にある。
2. 確かめる。frontmatter に `name` と `description` がある。参照するファイルが存在する。スキル同士の相対パスが解決する。plugin の中の文書なら、`claude plugin validate` が marketplace と plugin（この marketplace では `plugins/base`）の両方で `--strict` で通る。
3. 構造を変えたとき（発火の言葉、手順の順番、分け方）は、発火すべき依頼と発火すべきでない依頼で試す。plugin に `evals/` があればそこにケースを足して `claude plugin eval` で走らせ、なければ新しいセッション（`claude -p`）で試す。言い回しだけの変更なら飛ばす。
   - model を走らせる確認（`claude plugin eval`、`claude -p`）は、直しのたびに走らせ直さず、`simplify` と review の直しを入れ終えた head で 1 回行う。`claude -p` は `bash <入口のスキルのディレクトリ>/scripts/headless-run.sh run` で起動する。`headless-run.sh status <出力のディレクトリ>` が `stale` と出す結果は、今の head の確認に数えない。
4. `playbooks/opening-a-pr.md` を通す。

迷ったら消す。判断を変える文だけを残す。することを書き、理由は省く。理由は、ないと決まりが分かりにくいときだけ書く。調子は範囲に合わせる。型、README、設定のように構造の側にある事実は、書き写さずにそこを指す（`principles/encode-lessons-in-structure.md`）。ほかのスキルや手順書はパスで指し、中身を繰り返さない。何度も出るのに書かれていない流れは、新しい手順書として提案する。

## 公式のスキルにない lever

- pointer（スキルの description、対応表の行、文書を名指しする 1 行）の言い回しが、材料に届くかを決める。必ず要る材料が弱い言い回しの先にあるなら、まず言い回しを研ぎ、それで駄目なときだけ inline する。
- pointer に書くのは、材料が何かと、届くきっかけになる branch（その文書が扱う別々の場合）だ。trigger は branch ごとに 1 つにし、同じ branch の言い換えは並べない。
- 足す 1 行は、context load（常に読み込まれ、毎ターン払う）か cognitive load（pointer がなく、人が覚えておく）のどちらかを使う。常に読み込まれる行は、本文より厳しく削る。
- すべての branch が要るものは inline し、一部の branch しか届かないものは別のファイルに出す。1 つの概念の定義、決まり、注意は、1 つの見出しの下に集める。
- step は completion criterion で終える。done と not-done を見分けられる境界にし（clarity）、「変えたものをすべて」のように求めて掘り下げを引き出す（demand）。いちばん強いのは、確かめられて exhaustive なものだ。
- 後の step が見えていると、目の前の step を早く切り上げる。まず境界を研ぐ。後の step を隠して効くのは、subagent への dispatch のような本物の context boundary をまたぐときだけだ。
- leading word（model がすでに知っている、まとまった概念の言葉）を、本文と pointer で同じ token のまま繰り返す。作った言葉は定義の token を払う。default に勝てない弱い言葉（be thorough）は、強い言葉に替える。
- 肯定形で書く。禁止は、禁じたふるまいを context に引き込む。禁止を書くのは、肯定形で言えない hard guardrail のときだけで、やるべきことと対にする。
- 必ず行わせたい段は、PR の前の関門か、入口の「最初にすること」の段に置く。あとから読む文書にだけ書いた段は、実行されない。
- 順番を守らせるときは、「この手順書を読んだあとの最初の tool 呼び出しは B 1 つだけ」と書く。入口の行が別のものを先に読ませていれば、その行も合わせて直す。
- 止めたいときは、しない行為と、戻らない先を名指しする。「欠けを報告して止まる」だけでは、欠けを埋めに行く。
- 分かれ道の行には、仕様にある条件を全部、読める値の確認として書く。段の位置が条件を含むと考えて、1 つも省かない。

報告：書いたものの要約、設計の主な判断、確かめた結果。
