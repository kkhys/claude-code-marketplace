---
name: drafting-message
description: ユーザーが自分で投稿する短い日本語の文面（Slack、他チームへの依頼、Notion や PR のコメント）を読み手に合わせて書き、clipboard に copy する。投稿はしない。
when_to_use: >-
  送る文面がほしいとき。"返信案を考えて"、"slack で共有する文章"、
  "依頼文を考えて"、"QA 向けに書いて"、"draft a reply"。貼り付けられた
  メッセージに返事が要るときも。PR description、commit message、
  repository 内の文書は対象外。
argument-hint: "[what to say, to whom]"
allowed-tools:
  - Bash(pbcopy:*)
  - Read
---

# Drafting a Message

ユーザーが自分で投稿する短い日本語の文面を、読み手に合わせて書く。

## 依頼

$ARGUMENTS

空なら、会話が向かっていた内容を下書きする。貼り付けられたメッセージには、返事を書く。

## まず読み手

読み手を自分の中で名指しする：engineer、QA、biz、support、designer、別チーム、社外の人。語彙は読み手で決まる。

- engineer 以外には、file path、ticket ID、PR 番号、「別 PR で対応」、architecture を書かない。その人にとって何がいつ変わるかを書く。
- QA には、何を test するか、どの tenant や環境が使えるかを書く。どう作ったかは書かない。
- engineer には識別子を書いてよい。それでも diff の実況はしない。

ユーザーが例や template を貼ったら、その文体、見出し、長さに正確に合わせ、概要の行は 1 文で埋める。

## 書き方

- Slack は 1 画面に収める。返信は 3 行、共有は 5 行。1 行に 1 つのこと。
- 依頼か結論から書く。背景は、読み手が動くのに必要なときだけ。
- ユーザー自身の声の、平易なです・ます。社外の読み手でなければ冒頭の挨拶はなし。「ご確認のほどよろしくお願いいたします」の締めなし、「〜させていただきます」なし、箇条書きの作文なし。生成されたように聞こえる文は、言い換えずに削る。
- 分かっていることだけを書く。推測は推測と明示するか、書かない。
- 「短く」は文を圧縮することではなく、文を消すことだ。

## 出力

下書きだけを fenced block で表示し、copy する：

```bash
pbcopy <<'EOF'
<draft>
EOF
```

`pbcopy` が使えなければ、何も言わずに copy を飛ばす。tool が手元にあっても、Slack、Notion、GitHub には投稿しない。投稿はユーザーの行為だ。
