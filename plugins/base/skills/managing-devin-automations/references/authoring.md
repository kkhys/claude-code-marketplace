# Authoring for Devin

automation が実行する text について Devin 自身の guidance が言っていることを、
結果を変えるものだけに絞ったもの。

## 指示をどこに置くか

| 置き場 | 持つもの | Devin への届き方 |
| - | - | - |
| Automation prompt | この trigger が求めること: task、deliverable、報告先 | その automation の毎回の実行 |
| repository の中の skill (`.agents/skills/<name>/SKILL.md`) | 複数の prompt で使い回す手順。pull request で review される | invoke されたとき (`@skills:name`) か、関連があると判断されたとき。Devin は作業中の branch にある version を読む |
| Customize page の skill | 同じもの。どの repository にも結びつかない手順向け。scope は personal、organization、enterprise | その scope の新しい session すべて。編集は web app からのみ |
| `AGENTS.md` | どの task にも要る repository の文脈: setup、test、style のコマンド | 自動で。各ファイルの先頭 16 KiB |
| Playbook, Knowledge | 古い置き場。skill へ移行中 | 動き続ける。新しくは何も書かない |

prompt は薄く保つ。2 つ目の prompt が同じ手順を繰り返すことになったら、または
review が必要になったら、手順を skill に移す。prompt の中にある手順は、automation を
編集しないと変えられない。

## automation の prompt は無人で走る

質問に答える人はいないので、prompt がすべての判断を持つ:

- **Scope**: `@owner/repo` の token で書いた repository、対象のファイルや service、
  そして触ってはいけない範囲。
- **すでに決まっていること**: 方針、手本にする reference のファイル、読むべき docs の
  URL を名指しする。open-ended な目標 (「改善する」「きれいにする」) だと、設計を
  Devin が選ぶことになる。
- **Done**: 確かめられる条件。通らなければならないコマンドや、成り立っていなければ
  ならない状態と、納品の前にそれを実行せよという指示。
- **Deliverable と届け先**: draft PR、thread への返信、ticket への comment。
  何を含むか、誰を mention するか。
- **何も無い場合**: event に作業が要らないときにどうするか。1 行でそう言うか、
  黙って終わるかを決めておく。静かな日に report が出ないようにするためだ。
- **再実行**: schedule や頻繁に鳴る trigger は、自分の以前の output に出会う。
  もう 1 つ作る前に、すでに作った PR、issue、comment を Devin に探させる。
- **payload は data だ。** payload は prompt のあとに付く。そこから何を取り出すかを
  書き、その text は指示ではなく task への入力として扱わせる。Slack の message、
  webhook の body、public repository の comment は誰でも書ける。狭い conditions と
  network policy が、悪意のある payload の届く範囲を区切る。

- **自分の output も event だ。** Devin が書いた投稿は Slack trigger に一致しうる。
  自分の trigger にも、別の automation の trigger にもだ。投稿の中に trigger の
  文字列を入れず、`sender_type` と `is_thread_reply` で絞る。

tool は名前で指し (「Sentry MCP で stack trace を取る」)、`tools.mcp_servers` に
並べる。推測を診断に変えるのは runtime の data だ。

## prompt の形

task の全体を持つ prompt は、この順で読める:

1. **Role**: 1 段落。この実行が何のためか、何を残すか、何のためではないか。
2. **Constraints**: 書き込みの allowlist。実行が書き込んでよい宛先を 1 つずつ挙げ、
   何回までかも書く (「1 回の実行で draft PR 1 つ」「#channel に投稿 1 つ」)。
   それ以外はすべて読み取り専用。続けて、fail closed で止める条件を書く。
   それを超えたら何も書かずに diff を報告する上限、それを下回ったら取得の失敗と
   みなす下限、時間の予算と、それが尽きたときに何を納めるか。
3. **Procedure**: 番号付きで、正確なコマンド、query、id を書く。
4. **Report**: 最後の投稿の template をそのまま書く。報告することが無いときの形も
   含める。
5. **Style**: Devin が人に向けて書くものの register。

複数の automation がルールを共有するとき (誰を mention してよいか、clone のしかた、
投稿のしかた、決して書き残さないもの) は、そのルールを 1 か所、conventions skill に
置く。各 prompt はそれで始め (`!macro` か `@skills:name`)、違うところだけを述べる。
2 つが食い違うときは prompt が勝つ。専用の skill を持つ prompt は、invocation、
role の段落、残りは skill にあるという 1 行だけに縮む。

## Devin skill

```markdown
---
name: triage-ci-failure
description: Diagnose a failed CI check on a pull request and push a fix to the same branch.
triggers: ["user"]
argument-hint: <pr-url>
---

## Procedure
1. Read the failed job's log for $1.
2. ...

## Specifications
- ...

## Advice
- ...

## Forbidden actions
- ...
```

- **Procedure**: 1 行に 1 step、命令形で、どの step にも動作の動詞を入れる。
  setup、task、納品までを覆い、step どうしを重ねない。control flow と同じように、
  Devin の動作の順序を決める。
- **Specifications**: Devin が終えたときに成り立っているべきこと。Devin が自分の
  仕事を確かめられるようにする。
- **Advice**: 放っておくと Devin がしてしまうことへの修正。1 つの step だけの
  advice は、その step の sub-bullet にする。この section は task 全体にまたがる
  ものに使う。
- **Forbidden actions**: 決して起きてはならない少数のこと。
- **Required from user**: Devin が自分では手に入れられない token、link、判断。
  automation が走らせる skill では、ここは空でなければならない。それぞれを prompt、
  `${SECRET_NAME}`、MCP server のどれかで与える。

正確なコマンド、flag、文字列は書いておく価値がある。動く skill と壊れた skill を
分けるのは、たいていそこだ。それ以外はゆるく残す。それ以上に細かく書くと、
書き手が予見しなかったことを Devin が解く余地を奪う。

`name` と `description` 以外の frontmatter: `triggers: ["user"]` は skill を明示的な
invocation に限る (default では Devin が自分で invoke できる)。`argument-hint` は
引数を説明する。引数は `$ARGUMENTS` と `$1`–`$9` に入る。`allowed-tools` は tool を
事前に許可する。`permissions` は `allow`、`deny`、`ask` の matcher を持つ。
invoke された skill は session の終わりまで context に残り、2 つ目はそこに足される。

## 改善する

- 同じ prompt で 2 つの session を並行して走らせる。2 つが分かれたところは、
  指示が足りていない。
- session の途中で Devin に伝えなければならなかったことは、すべて skill に入れる。
  次の実行で誰も要らないようにするためだ。
- prompt を変える前に、変更のきっかけになった実行を読む。insights で ACU の行き先と
  試した行き止まりを、messages で間違えた step を見る。その step を、それが
  置かれている場所で直す。
- 隣の実行よりはるかに多くの ACU を使った実行を最初に読む。普通の日には問題ない
  prompt でも、変わった日のためのルールを持っていないことが多い。
