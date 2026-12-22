# Rules

どの作業にも効く決まり。セッションで 1 回、最初の手順書と一緒に読む。圧縮のあとは読み直す。止まる線、owner、PR の規約は入口の「必ず守ること」にある。パスはどれも入口のスキルのディレクトリから。

## 書く前に読む

外に書く操作は、書く前に今の状態を読み、すでに済んでいれば何もしない。同じ依頼が 2 回来ても、途中で止まってやり直しても、圧縮のあとに「続けて」と言われても、結果を増やさない（`principles/make-operations-idempotent.md`）。

| 書く操作 | 先に読むもの | 済んでいたら |
| --- | --- | --- |
| branch を作る | `git branch --show-current` | feature branch にいれば、作らずにそれを使う |
| commit する | `git status --short` | 差分がなければ作らない |
| PR を作る | `gh pr list --head <branch> --state open --json number,url,isCrossRepository` | fork からのもの（`isCrossRepository` が `true`）を除いて open な PR があれば、作らずにそれを使い、新しい commit だけ push する |
| review thread に返信する | thread の `replied`（`fix-review` の読む段） | 自分の返信があれば足さない |
| 頼まれた review を送る | 自分の review の `commit_id` と `state` | 同じ head に送信済みがあれば、送り直さずその URL を返す。PENDING が残っていれば、足さずにそれを置き換える |
| Copilot review を依頼する | `pr-watch.sh --request-copilot-review` が自分で読む | 依頼中か、今の head が review 済みなら、script が依頼せず `skipped` を返す |
| merge する | `gh pr view --json state` | `MERGED` なら何もせず、そう報告する |
| PR 本文の節を置く | 同じ見出し、同じ URL の行 | 置き換える。足さない |
| アーティファクトを出す | `scripts/publish-artifact.sh` が自分で読む | 同じ名前のものを更新する。本文と commit が同じなら、出さずに `unchanged` を返す |
| reflect の記録を足す | 記録ファイル | 同じ直す先に同じ学びの行があれば足さない |
| 進行メモ、resume note を書く | `scripts/progress-note.sh` が自分で読む | 同じファイルを上書きする。渡さなかった節は残る |
| 判断の記録を書く | `scripts/run-paths.sh log` | 同じファイルに追記する。書き換えない |

## 形としきい値

- 判断の分かれ目は数字と表で決める。「大きければ」「必要なら」で決めない。しきい値の一覧は `profiles.md` の「しきい値」にあり、新しい分かれ目はそこに行を足す。
- 形は template と script が決める。PR の本文の見出しと長さは `scripts/check-pr-body.sh`、GitHub に出す review と返信の文面は投稿の script、verdict block は `playbooks/reviewing-a-pr.md`、アーティファクトの名前と本文の型は `scripts/publish-artifact.sh` と `artifact-templates.md`、進行メモの見出しと長さは `scripts/progress-note.sh`、記録の置き場は `scripts/run-paths.sh`、記録の 1 行は `scripts/log.sh`。見出しと名前は一字一句変えない。script が落としたら、script を迂回せず、文面を直す。
- 文面と、どの指摘を拾うかは、回ごとに少し変わってよい。変えないのは、形、置き場、しきい値、外への書き込みの回数だ。
- 同じ間違いが 2 回出たら、文を足さずに `playbooks/correct.md` を読み、構造、型か lint、test、文書の順で、効くいちばん上の段に直す。

## 圧縮に備える

依頼から PR まで 1 つのセッションで通すので、長い作業では会話が自動で圧縮される。状態は会話の外に置く（`principles/guard-the-context-window.md`）。

- 進行メモ：PR を作る作業、review、見張りでは、段の境目ごと（計画が決まった、実装が終わった、検証が通った、PR を作った、review の各回、CI を直した）に、`bash <入口のスキルのディレクトリ>/scripts/progress-note.sh --stage "<手順書と段>" --done "<済んだことと証拠の場所>" --next "<次の一手>"` で上書きする。最初の 1 回は `--request "<依頼の原文>" --end <full|draft|commit>` を付ける。`--end` は入口の「依頼の形で終わる場所が変わる」で決めた値で、ないと script が落とす。あとから違う値にできるのは、ユーザーが終わる場所を変えたときだけで、その指示を `--added` で一緒に渡す。同じ branch で別の依頼を始めるときは、先に `--clear` で前のメモを消す。ユーザーが途中で指示を足したら `--added`、分かった癖は `--gotcha` で渡す。この 2 つは置き換えずに 1 行足し、同じ行は 2 度足さない。ほかの節は渡すたびに置き換わり、渡さなかった節は前の中身が残る。見出し、置き場、PR の URL と head の SHA は script が書く。メモは branch ごとにある。その branch の上にいないとき（人の PR を default branch から review する、`--pr` で見張る）は `--branch <その PR の head の branch>` を付ける。22 行を超えると script が落とすので、中身は貼らずにファイルを指す。判断の記録（`tools/show-me-your-work.md`）があれば、`--done` でそのパスを指す。質問に答えるだけの依頼と、1 段だけの依頼では書かない。PR が merge か close されたら `--clear --branch <その branch>` で消す。
- 圧縮のあと、続ける前に、この文書と進行メモと、進めていた手順書を読み直す。覚えている内容で手順書の続きを進めない。
- 圧縮のあとは事実を取り直す。PR の状態、head の SHA、CI、review thread、owner は、覚えている値を使わず gh と git で読み直す。merge と review の送信の前は、圧縮がなくても読み直す。
- 本体の会話に大きな出力を入れない。test や CI の log、review、録画、広い探索は、subagent に任せるかファイルに書き出し、本体には結論とパスだけを戻す。同じファイルを何度も読み直さない。

## 手順書の選び方

- 依頼の主題が変わったら（前の作業の続きではない依頼）、前の手順書を続けず、対応表から選び直す。
- 「まだコードは変えないで」と言われたら `playbooks/investigation.md` に固定し、直しは次の依頼を待つ。
- 長く任される作業（「寝るので続けて」、繰り返し）は、始める前に `playbooks/autonomous-run.md` の「始める前に」を行う。
- 走らせれば決まる分かれ道は、ユーザーに聞かず、`playbooks/prototype.md` で小さく試して決める。中身のない計画だけを `playbooks/review-panel.md` にかけない。未決の点は prototype で決め、作ったものを review する。
- 作業の途中で、base のスキルや手順書を直さない。気づいた直しは `playbooks/reflect.md` の記録に残し、別の PR にする。作業の差分にスキルの直しを混ぜない。
- 確かめ方を手探りで見つけた作業は、報告の最後で、`playbooks/create-verification-skill.md` のとおりに「スキルにして残すか」を提案する。

## 確かめる

- 確かめを実行できなかったときは「確認できなかった」と書き、通ったことにしない。
- 確かめ方は変更に合わせる。

  | 変更 | 確かめ方 |
  | --- | --- |
  | CLI | 実際の command を走らせる |
  | UI | 変えた流れを実際に操作する |
  | parser、migration | 保存した入力をもう一度通す |
  | 性能 | 前後の計測を比べる（`playbooks/perf-issue.md` の「数字を確かめる」） |
  | 保存の変更 | 書いた値を読み戻す |

- 原則を名指しする：報告では、判断を変えた原則の名前と、それで何を変えたかを書く。挙げてよいのは、このセッションで `principles/` の本文を読んだ原則だけ。

## subagent

- subagent にはこの文書も入口も届かない。起動するときは kickoff の 1 行目を `最初に <入口のスキルのディレクトリの絶対パス>/worker.md を読む。` にする。検証役 `base:verifier` だけは別で、kickoff は `playbooks/shipping.md` の 5 が決める 2 行だ。
- 毎回新しく起動する：直しの回、続きの作業、やり直しは、元の依頼、その後の指示、前の subagent の報告と branch を渡して、新しい subagent に頼む。前の subagent を続けて使うのは、その中にしかない状態（checkout、commit していない変更、動いている process）が要るときだけ。
- subagent の仕事は本体のもの：報告をそのまま信じず、diff を自分で読み、自分の言葉でまとめる。subagent には内容を貼らず、ファイルのパスを渡す。
- code を書く subagent を、同じ作業ツリーで並行させない。並行させるときは、Agent tool の `isolation: "worktree"` を付ける。
- 同じ依頼で subagent が 2 回続けて確かめに落ちたら、3 回目は `model` か `effort` を 1 段上げ、上げたことを報告に書く。それまでは上げない。

## 答え方と報告

- 断ってよい：やるべきかを聞かれたとき、範囲を足す誘いを受けたとき、案を見せられたときは、本当の判断を答える。「これは要らない」「その案は良くない」が正しければそう言う。同意を既定にしない。
- bot の review comment は、1 件ずつ中身で判断する。bot だから従う、bot だから無視する、をしない。
- 報告の書き方：短い平叙文で、ユーザーにとって何が変わるかを先に書く。主張ごとに証拠を付けるか、測った、推論した、推測した、のどれかを書く。自分で走らせられる確認をユーザーに渡さない。
- 報告の形：1 行目に、ユーザーの判断を待っているものを書く。なければ、ないと書く。続けて、手順書の「報告」の中身、PR の URL、検証の証拠（実際の command の出力）を書く。
