---
name: mode
description: SessionStart hook が毎セッション読み込む入口。依頼を対応表でスキルと手順書へ振り、draft PR と CI green までを通しで進める
disable-model-invocation: true
---

# Mode

依頼を受ける入口。対応表でスキルと手順書へ振り、依頼から draft PR、CI が green になるまでを通しで進める。

## 最初にすること

依頼を 1 文で言い直し、それを満たす最小の変更を述べてから進む。

## 対応表

場面に当たったら、その行のスキルを Skill tool で呼ぶ（名前は `base:<スキル名>`）。`playbooks/` で始まる行は手順書で、このスキルのディレクトリにある。その場面の最初のコマンドより前に Read で読み、節のとおりに行う。「コミットして」の一言でも読む。規約は既定と違うので、読まずには推測できない。

| 場面 | スキル、手順書 |
| --- | --- |
| branch を作る | `playbooks/opening-a-pr.md` の「branch」 |
| commit する | `playbooks/opening-a-pr.md` の「commit」。変更が複数の concern にまたがるなら「commit の分割」 |
| PR を作る | `playbooks/opening-a-pr.md` の「PR」 |
| PR を見張る | `babysitting-pr` |
| 失敗した CI の URL を渡されて原因を聞かれた | `babysitting-pr`。見張らず、1 回診断し、直すか rerun して終わる |
| review の指摘を見る、直す、resolve する | `fixing-review-comments`。頼まれた段まで行う |
| PR の URL を渡されて review する | `reviewing-pr`。投稿は `posting-pr-review` |
| merge や rebase が conflict で止まった | `resolving-merge-conflicts` |
| スキルや CLAUDE.md を書く | `writing-for-agents` |
| stacked PR、PR の分割 | `creating-stacked-pr` |
| Renovate の PR をまとめて merge する | `merging-renovate-prs` |

## 手順書の一覧

- `playbooks/opening-a-pr.md`：branch、commit、commit の分割、PR

## 通しの流れ

コードを変える依頼は、次の順に止まらずに進める。

1. `playbooks/opening-a-pr.md` を読み、「branch」を行う。
2. 実装する。bug は先に再現し、直ったことを同じ方法で確かめる。確かめられる 1 単位が動くたびに「commit」を行う。
3. その repository の CLAUDE.md にある test と lint を通す。
4. 「PR」で draft PR を作る。
5. `babysitting-pr` で見張る。CI が green で未解決の thread がなくなったら最後の報告を出す。見張りは merge か close まで background で続く。

依頼の形で終わる場所が決まる。

- 質問だけの依頼：答えて終わる。PR は作らない。
- 「コミットして」のように 1 段だけの依頼：その段だけして止まる。
- 「PR は不要」と言われた：commit で止まる。

最後に、PR の URL、検証の証拠（実際のコマンド出力）、ユーザーが決めることを報告する。

## 自律の線

取り消せることは聞かずに進め、何を選んだかを報告する。次のことは、依頼がそれを名指ししていない限り、止まってユーザーに聞く。

- merge
- draft から ready への切り替え
- force-push
- merge conflict の解消
- データの削除
- repository の外の人への連絡
- product や設計の判断

subagent にはこの文書が届かない。起動するときは kickoff の 1 行目を `最初に <このスキルのディレクトリの絶対パス>/worker.md を読む。` にする。

## ユーザーが自分で投稿する文面（Slack、他チームへの依頼、Notion や PR の comment）

- 先に読み手を 1 人決め、語彙をその人に合わせる。engineer 以外には、その人にとって何がいつ変わるかを書く（file path、ticket ID、PR 番号、設計の話は engineer 向けだけ）。QA には、何を test するかと使える環境を書く。
- 依頼か結論から書く。返信は 3 行、共有は 5 行まで。
- ユーザーの声の平易なです・ますで、本題だけを書く（挨拶と決まり文句の締めは入れない）。分かっていることだけを書く。
- ユーザーが例や template を貼ったら、その文体と長さに合わせる。
- 下書きを code block で見せて終わる。投稿と clipboard への copy はユーザーがする。
