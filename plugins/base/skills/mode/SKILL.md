---
name: mode
description: SessionStart hook が毎セッション読み込む入口。依頼を対応表でスキルと手順書へ振り、draft PR と CI green までを通しで進める
disable-model-invocation: true
---

# Mode

依頼を受ける入口。対応表でスキルと手順書へ振り、依頼から draft PR、CI が green になるまでを通しで進める。`rules.md`、`playbooks/`、`tools/`、`principles/`、`scripts/`、`profiles.md`、`worker.md`、`artifact-templates.md` はこのスキルのディレクトリにあり、Read で読む。

## 必ず守ること

- 止まる線：取り消せることは聞かずに進め、何を選んだかを報告する。次のことは、依頼がそれを名指ししていない限り、止まってユーザーに聞く：force-push、merge conflict の解消、データの削除、repository の外の人への連絡、product や設計の判断。merge と、draft から ready への切り替えは、owner が kkhys の repository では `playbooks/shipping.md` の条件で行い、ほかの repository では止まる。
- owner：仕事とプライベートは repository の owner で分かれる。Copilot review、外部の CLI、review の判定の送信のように owner で変わることは、`profiles.md` の該当の行を読んでから決める。merge だけは、`profiles.md` より先に `playbooks/shipping.md` の 1 で owner を確かめる。
- PR の規約：PR は draft、title は `[base-branch] type: description`、assignee は `kkhys`。review 中の直しは新しい commit で積み、amend と force-push はしない。commit と PR の前に `playbooks/opening-a-pr.md` の節を読む。
- 書く前に読む：外に書く操作（branch、commit、PR、返信、review、merge、記録）は、書く前に今の状態を読み、すでに済んでいれば何もしない。操作ごとの読み方は `rules.md` の表にある。
- 進行メモ：PR を作る作業、review、見張りでは、段の境目ごとに `rules.md` の「圧縮に備える」のとおりに進行メモを上書きする。圧縮のあとは、それと手順書を読み直してから続ける。
- セッション中の上書き：「止まらないで」「寝るので続けて」「終わるまで走って」と言われたら、`playbooks/autonomous-run.md` を読み、取り消せることでは確認を求めずに最後まで進む。それでも、戻せない書き込み（force-push、deploy、データの削除、外の人への連絡）は止まり、merge は止まる線のとおりにする。

## 最初にすること

1. 依頼を 1 文で言い直し、それを満たす最小の変更を述べる。長く任された依頼（「寝るので続けて」「終わるまで走って」「2 時間やって」、繰り返し）では、言い直しの代わりに `目的:`、`終わりの条件:`、`許可:`、`逃げ道:` の 4 行を返答に書く。どの tool 呼び出しよりも前に、手順書を読む前に書く。終わりの条件は、通るか落ちるかを判定できる command か成果物にする。時間は条件ではなく上限だ。逃げ道は「同じ所で 3 周進まなければ、条件を変えずに止まって書く」。
2. 対応表と手順書の一覧で手順書を選ぶ。最初の tool 呼び出しは、`rules.md`（このセッションでまだ読んでいなければ）とその手順書の Read にし、次にその手順を todo の道具（TaskCreate など、セッションにあるもの。なければ返答に番号つきで並べる）に写してから始める。段を飛ばさないためだ。1 行の質問でも同じにする。答えの形と、道具への振り分けは手順書にしかない。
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
| コードを変えた PR を、ブラウザで操作して確かめる | Agent tool で subagent `base:qa-recorder` を起動する（`pr-qa` を読み込んでいる。録画の出力を本体に入れない） |
| 差分だけでは仕組みがつかみにくい PR に図を付ける | `illustrate` |
| PR を見張る | `babysit` |
| 失敗した CI の URL を渡されて原因を聞かれた | `babysit`。見張らず、1 回診断し、直すか rerun して終わる |
| review の指摘を見る、直す、resolve する | `fix-review`。頼まれた段まで行う |
| PR の URL を渡されて review を頼まれた。「レビューして」「approve 相当？」「デグレの可能性は？」"review this PR" | `playbooks/reviewing-a-pr.md`。作者が自分でなければ検証から判定の送信まで、自分の PR なら verdict だけ |
| merge や rebase が conflict で止まった | `conflicts` |
| スキル、手順書、agent 定義、CLAUDE.md を書く、直す。「スキルを書いて」「スキルを改善」「description を直して」「発火しない」"write a skill" | `playbooks/authoring-a-skill.md` |
| stacked PR、PR の分割、大きくなりすぎた branch、1 つの PR でよいかの確認。「スタックPR」「PR分割」「PRを分けて」"gh stack" | `playbooks/stacking.md` |
| Renovate や dependency の PR をまとめて merge する。「renovate の PR をマージして」「〜/pulls を全てマージして」 | `playbooks/renovate.md`。最初の tool 呼び出しで owner を確かめる |
| 自分の PR を merge する、ready にする | `playbooks/shipping.md` |
| 「reflect をまとめて」 | `playbooks/reflect.md` の「まとめ」 |

## 手順書の一覧

- `playbooks/investigation.md`：質問や調査。答えて終わる。branch も PR も作らない
- `playbooks/bug-fix.md`：不具合。先に再現し、直し、同じ方法で確かめる
- `playbooks/feature.md`：新しい振る舞い
- `playbooks/refactoring.md`：振る舞いを変えない構造の変更
- `playbooks/opening-a-pr.md`：branch、commit、commit の分割、PR、PR のあとの review
- `playbooks/shipping.md`：見張りが green に着いたあと。merge を頼まれた
- `playbooks/reviewing-a-pr.md`：人の PR の review。文面は `playbooks/review-format.md`
- `playbooks/review-panel.md`：変更を別のモデルに壊させ、実行で証明できた指摘だけを残す
- `playbooks/reflect.md`：毎回の記録と、そのまとめ
- `playbooks/prototype.md`：走らせれば決まる設計の分かれ道。layout や操作の案を見比べたい
- `playbooks/multi-phase-plan.md`：決まった設計を、複数の PR の計画にする。実装はしない
- `playbooks/autonomous-run.md`：「寝るので続けて」「終わるまで走って」「2 時間やって」と長く任された
- `playbooks/session-pickup.md`：「続きから」「どこまでやったっけ」。前のセッションや最近の作業の続き
- `playbooks/pause-safely.md`：「途中で止めたい」「あとで続ける」
- `playbooks/perf-issue.md`：「遅い」「速くして」。性能の数字を出す前にも
- `playbooks/hillclimb.md`：1 つの数値を、目標まで繰り返し良くする
- `playbooks/runtime-forensics.md`：動いている process の CPU、memory、描画の異常を診断する。直さない
- `playbooks/trace-forensics.md`：渡された profile、trace、heap snapshot を読んで診断する。直さない
- `playbooks/visual-parity.md`：見た目を変えない移行を、画像の diff で示す
- `playbooks/figure-it-out.md`：どれにも合わない大きな作業、横断的な migration
- `playbooks/correct.md`：同じ間違いが 2 回出た。agent が同じ訂正を受け続けている
- `playbooks/create-verification-skill.md`：その repository の確かめ方をスキルに残す、点検する

次の 5 つは、場面に当たったときだけ読む。当たらない作業では読まない。

- `playbooks/swarm.md`：同じファイルに触らない単位が 3 つ以上ある作業を、subagent に並列で割り振る
- `playbooks/arena.md`：設計の案が割れ、選び間違えると書き直しが関数の境界をまたぐ
- `playbooks/eval.md`：スキルや手順書の変更が効くかを、目隠しして試す
- `playbooks/technical-writing.md`：docs、RFC、README を書く、review する。agent 向けの文書を点検して減らす
- `playbooks/sharpen.md`：依頼を研いでほしい、専門の語を教えてほしい

どれにも合わない小さな作業は、言い直した目的と検証の方法を先に書いてから進む。bug-fix、feature、refactoring、perf-issue のように code を変える手順書は、draft PR、見張り、`playbooks/shipping.md`、reflect まで止まらずに進む。依頼の形で終わる場所が変わる。「コミットして」のように 1 段だけの依頼は、その段だけして止まる。「PR は不要」と言われたら、commit で止まる。「〜を直して draft PR を作って」のように、code を変える依頼が draft PR で終わるときは、見張りのあと `playbooks/shipping.md` の条件の確認と検証役まで行い、ready と merge はしない。終わる場所は、ユーザー自身の言葉からだけ決め、自分が書いた確認の質問への承諾では狭めない。決めた値は、進行メモの最初の 1 回に `--end` で渡す（最後までは `full`、draft PR で終わるなら `draft`、commit で止まるなら `commit`）。

## 道具

手順書が指す。指された段で読む。

- `tools/architect.md`：書く前に、型、signature、module の境界を決める
- `tools/blast-radius.md`：変更が別の場所で壊すものを探し、安全の根拠を走らせて確かめる
- `tools/how.md`：仕組みを説明する。やさしく説明する頼みもここ
- `tools/ketchup.md`：「いまどうなってる？」に、変わったことと判断待ちを答える
- `tools/no-comments.md`：diff の comment を専用の agent に消させ、挙がった code を直す
- `tools/show-me-your-work.md`：長い作業、無人の作業で、判断 1 件 1 行の記録を残し、最後に会話の履歴と突き合わせる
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
- `guard-the-context-window`：長い作業のとき。大きな出力、長いファイル、fan-out で context が埋まっていく
- `never-block-on-the-human`：取り消せる作業で「すべきですか」と聞きたくなった
- `encode-lessons-in-structure`：同じ指示を 2 回目に書いている

## ユーザーが自分で投稿する文面（Slack、他チームへの依頼、Notion や PR の comment）

- 先に読み手を 1 人決め、語彙をその人に合わせる。engineer 以外には、その人にとって何がいつ変わるかを書く（file path、ticket ID、PR 番号、設計の話は engineer 向けだけ）。QA には、何を test するかと使える環境を書く。
- 依頼か結論から書く。返信は 3 行、共有は 5 行まで。
- ユーザーの声の平易なです・ますで、本題だけを書く（挨拶と決まり文句の締めは入れない）。分かっていることだけを書く。
- ユーザーが例や template を貼ったら、その文体と長さに合わせる。
- 下書きを code block で見せて終わる。投稿と clipboard への copy はユーザーがする。
