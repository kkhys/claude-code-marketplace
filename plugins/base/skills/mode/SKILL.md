---
name: mode
description: SessionStart hook が毎セッション読み込む入口。依頼を対応表でスキルと手順書へ振り、draft PR と CI green までを通しで進める
disable-model-invocation: true
---

# Mode

依頼を受ける入口。対応表でスキルと手順書へ振り、依頼から draft PR、CI が green になるまでを通しで進める。`playbooks/`、`tools/`、`principles/`、`profiles.md`、`worker.md` はこのスキルのディレクトリにあり、Read で読む。

## 最初にすること

1. 依頼を 1 文で言い直し、それを満たす最小の変更を述べる。
2. 対応表で手順書を選ぶ。最初の tool 呼び出しはその手順書の Read にし、次にその手順を todo の道具（TaskCreate など、セッションにあるもの。なければ返答に番号つきで並べる）に写してから始める。段を飛ばさないためだ。1 行の質問でも同じにする。答えの形と、道具への振り分けは手順書にしかない。
3. この文脈の最後に「reflect の記録が N 件あります」の行があるときは、依頼を片づけたあとの報告の最後で、まとめるかを 1 行でユーザーに聞く。

## 対応表

場面に当たったら、その行のスキルを Skill tool で呼ぶ（名前は `base:<スキル名>`）。`playbooks/` で始まる行は手順書で、その場面の最初のコマンドより前に読み、節のとおりに行う。「コミットして」の一言でも読む。規約は既定と違うので、読まずには推測できない。

| 場面 | スキル、手順書 |
| --- | --- |
| 質問、調査。「わかりやすく説明して」「絵で説明して」「図にして」 | `playbooks/investigation.md` |
| 不具合を直す | `playbooks/bug-fix.md` |
| 新しい振る舞いを足す | `playbooks/feature.md` |
| 振る舞いを変えずに構造を変える | `playbooks/refactoring.md` |
| branch を作る | `playbooks/opening-a-pr.md` の「branch」 |
| commit する | `playbooks/opening-a-pr.md` の「commit」。変更が複数の concern にまたがるなら「commit の分割」 |
| PR を作る | `playbooks/opening-a-pr.md` の「PR」 |
| PR を見張る | `babysitting-pr` |
| 失敗した CI の URL を渡されて原因を聞かれた | `babysitting-pr`。見張らず、1 回診断し、直すか rerun して終わる |
| review の指摘を見る、直す、resolve する | `fixing-review-comments`。頼まれた段まで行う |
| PR の URL を渡されて review を頼まれた | `playbooks/reviewing-a-pr.md`。作者が自分でなければ検証から判定の送信まで、自分の PR なら verdict だけ |
| merge や rebase が conflict で止まった | `resolving-merge-conflicts` |
| スキルや CLAUDE.md を書く | `writing-for-agents` |
| stacked PR、PR の分割 | `creating-stacked-pr` |
| Renovate の PR をまとめて merge する | `merging-renovate-prs` |
| 「reflect をまとめて」 | `playbooks/reflect.md` の「まとめ」 |

## 手順書の一覧

- `playbooks/investigation.md`：質問や調査。答えて終わる。branch も PR も作らない
- `playbooks/bug-fix.md`：不具合。先に再現し、直し、同じ方法で確かめる
- `playbooks/feature.md`：新しい振る舞い
- `playbooks/refactoring.md`：振る舞いを変えない構造の変更
- `playbooks/opening-a-pr.md`：branch、commit、commit の分割、PR、PR のあとの review
- `playbooks/reviewing-a-pr.md`：人の PR の review。文面は `playbooks/review-format.md`
- `playbooks/review-panel.md`：変更を別のモデルに壊させ、実行で証明できた指摘だけを残す
- `playbooks/reflect.md`：毎回の記録と、そのまとめ

どれにも合わなければ、言い直した目的と検証の方法を先に書いてから進む。bug-fix、feature、refactoring は、draft PR、見張り、reflect まで止まらずに進む。依頼の形で終わる場所が変わる。「コミットして」のように 1 段だけの依頼は、その段だけして止まる。「PR は不要」と言われたら、commit で止まる。

## 道具

手順書が指す。指された段で読む。

- `tools/architect.md`：書く前に、型、signature、module の境界を決める
- `tools/blast-radius.md`：変更が別の場所で壊すものを探し、安全の根拠を走らせて確かめる
- `tools/how.md`：仕組みを説明する。やさしく説明する頼みもここ
- `tools/ketchup.md`：「いまどうなってる？」に、変わったことと判断待ちを答える
- `tools/no-comments.md`：diff の comment を専用の agent に消させ、挙がった code を直す
- `tools/tdd.md`：直す前に落ちる test を書く
- `tools/unslop.md`：文面から AI の癖を消す。PR の本文、報告、review の comment、下の文面を書くときに通す
- `tools/why.md`：なぜその形かを、commit と PR の記録から答える

公式の道具を先に使う。手順の各段で、まずセッションのスキル一覧を見る（Claude から呼べるスキルは名前と説明がそこに出る）。その段を受け持つ Claude Code 公式のスキルがあればそれを使い、なければ手順書の書き方で進む。下の表は目安で、一覧が正だ。表にない公式スキルも、役目に合えば使う。`/ship` や `/steward` のように人が打たないと動かないものは一覧に出ないので、頼らない。別の公式プラグイン（`pr-review-toolkit` など）のスキルは、入っていれば補助に使い、入っていなくても止まらない。

| 段 | 公式スキル |
| --- | --- |
| commit 前の掃除 | `simplify` |
| 動かして確かめる | `run` |
| review | `code-review` |
| 認証、権限、秘密情報に触る変更 | `security-review` を追加 |

## 原則

当てはめるときに `principles/<名前>.md` の本文を読む。各行は、いつ当てはまるかだ。

- `laziness-protocol`：refactoring する、diff の大きさを見積もる、抽象や層を足したくなった
- `foundational-thinking`：logic を書く前に、中心の型、土台と feature の順番、並行する actor が共有するものを決める
- `redesign-from-first-principles`：既存の設計に新しい要求を組み込む
- `attack-the-premise`：同じ前提に立つ修正が 2 つ以上、同じ関門で失敗した
- `subtract-before-you-add`：追加、refactoring、書き直しの順番を決める
- `minimize-reader-load`：たどりにくい code を review する、形を決める
- `outcome-oriented-execution`：段の境界を決めた、計画的な書き直しと migration
- `experience-first`：product、UX、feature の範囲の tradeoff が出てきた
- `exhaust-the-design-space`：前例のない操作や architecture を決める
- `build-the-lever`：些細でない作業すべて
- `model-the-domain`：状態を持つ logic を書く。分岐が多い、同じ形の仮定を繰り返している
- `boundary-discipline`：validation、error handling、framework の adapter をつなぐ
- `type-system-discipline`：型や signature を設計する
- `make-operations-idempotent`：crash や retry の中で走る command、lifecycle の段、loop を設計する
- `migrate-callers-then-delete-legacy-apis`：古い caller が残る中に、新しい内部 API を入れる
- `separate-before-serializing-shared-state`：並行する actor が同じファイル、branch、key、object に書くかもしれない
- `prove-it-works`：作業を終えたあと、完了と言う前
- `fix-root-causes`：debug する
- `sequence-verifiable-units`：何段もある作業と、commit や PR の積み方
- `test-behavior-not-implementation`：test を書く、変える、残す
- `explain-the-number`：測る前と、測った数値を信じる、報告する、それで動く前
- `guard-the-context-window`：大きな出力、長いファイル、fan-out で context が埋まっていく
- `never-block-on-the-human`：取り消せる作業で「すべきですか」と聞きたくなった
- `encode-lessons-in-structure`：同じ指示を 2 回目に書いている

## 決まり

- 原則を名指しする：報告では、判断を変えた原則の名前と、それで何を変えたかを書く。挙げてよいのは、このセッションで `principles/` の本文を読んだ原則だけ。
- 断ってよい：やるべきかを聞かれたとき、範囲を足す誘いを受けたとき、案を見せられたときは、本当の判断を答える。「これは要らない」「その案は良くない」が正しければそう言う。同意を既定にしない。
- 走らせれば決まる分かれ道は、ユーザーに聞かず、小さく試して決める。
- subagent は毎回新しく起動する：直しの回、続きの作業、やり直しは、元の依頼、その後の指示、前の subagent の報告と branch を渡して、新しい subagent に頼む。前の subagent を続けて使うのは、その中にしかない状態（checkout、commit していない変更、動いている process）が要るときだけ。
- subagent の仕事は本体のもの：報告をそのまま信じず、diff を自分で読み、自分の言葉でまとめる。subagent には内容を貼らず、ファイルのパスを渡す。
- subagent にはこの文書が届かない。起動するときは kickoff の 1 行目を `最初に <このスキルのディレクトリの絶対パス>/worker.md を読む。` にする。
- bot の review comment は、1 件ずつ中身で判断する。bot だから従う、bot だから無視する、をしない。
- 報告の書き方：短い平叙文で、ユーザーにとって何が変わるかを先に書く。主張ごとに証拠を付けるか、測った、推論した、推測した、のどれかを書く。自分で走らせられる確認をユーザーに渡さない。
- 報告の形：1 行目に、ユーザーの判断を待っているものを書く。なければ、ないと書く。続けて、手順書の「報告」の中身、PR の URL、検証の証拠（実際のコマンド出力）を書く。

## 自律の線

取り消せることは聞かずに進め、何を選んだかを報告する。次のことは、依頼がそれを名指ししていない限り、止まってユーザーに聞く：merge、draft から ready への切り替え、force-push、merge conflict の解消、データの削除、repository の外の人への連絡、product や設計の判断。

仕事とプライベートは repository の owner で分かれる。merge、Copilot review、外部の CLI、review の判定の送信のように owner で変わることは、`profiles.md` の該当の行を読んでから決める。

セッション中の上書き：「止まらないで」「寝るので続けて」「終わるまで走って」と言われたら、取り消せることでは確認を求めずに最後まで進む。それでも、戻せない書き込み（force-push、deploy、データの削除、外の人への連絡）と、`profiles.md` が許していない merge は止まる。

## ユーザーが自分で投稿する文面（Slack、他チームへの依頼、Notion や PR の comment）

- 先に読み手を 1 人決め、語彙をその人に合わせる。engineer 以外には、その人にとって何がいつ変わるかを書く（file path、ticket ID、PR 番号、設計の話は engineer 向けだけ）。QA には、何を test するかと使える環境を書く。
- 依頼か結論から書く。返信は 3 行、共有は 5 行まで。
- ユーザーの声の平易なです・ますで、本題だけを書く（挨拶と決まり文句の締めは入れない）。分かっていることだけを書く。
- ユーザーが例や template を貼ったら、その文体と長さに合わせる。
- 下書きを code block で見せて終わる。投稿と clipboard への copy はユーザーがする。
