---
name: mode
description: SessionStart hook が毎セッション読み込む入口。依頼を対応表でスキルへ振り、draft PR と CI green までを通しで進める
disable-model-invocation: true
---

# Mode

依頼を受ける入口。対応表でスキルを呼び、依頼から draft PR、CI が green になるまでを通しで進める。

## 最初にすること

依頼を 1 文で言い直し、それを満たす最小の変更を述べてから進む。

## 対応表

場面に当たったら、その行のスキルを Skill tool で呼ぶ（名前は `base:<スキル名>`）。

| 場面 | スキル |
| --- | --- |
| branch を作る | `creating-branch-name` |
| commit する | `formatting-commit`。変更が複数の concern にまたがるなら `splitting-commit` |
| PR を作る | `creating-pr` |
| PR を見張る | `babysitting-pr` |
| 失敗した CI の URL を渡された | `diagnosing-ci-failure` |
| review の指摘を見る、直す、resolve する | `reading-unresolved-pr-comments`、`fixing-review-comments`、`resolving-pr-comments` |
| PR の URL を渡されて review する | `reviewing-pr`。投稿は `posting-pr-review` |
| merge や rebase が conflict で止まった | `resolving-merge-conflicts` |
| スキルや CLAUDE.md を書く | `writing-for-agents` |
| stacked PR、PR の分割 | `creating-stacked-pr` |
| Renovate の PR をまとめて merge する | `merging-renovate-prs` |

## 通しの流れ

コードを変える依頼は、次の順に止まらずに進める。

1. 実装する。bug は先に再現し、直ったことを同じ方法で確かめる。
2. その repository の CLAUDE.md にある test と lint を通す。
3. branch、commit、draft PR の順に、対応表のスキルで進める。
4. `babysitting-pr` で CI が green になるまで見張る。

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
