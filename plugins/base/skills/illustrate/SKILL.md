---
name: illustrate
description: PR の仕組みを、賢い 15 歳に通じる、絵が中心の 1 枚にして、PR のアーティファクト in-pictures に置く
when_to_use: PR の差分だけでは仕組みがつかみにくいとき（流れや構造が変わった、離れた場所が連動して変わった）。ユーザーが「PR に図を付けて」「illustrate で」と名前で頼んだとき。1 分で読める差分（typo、bump、rename）には使わない。PR と関係のない説明の図は対象外
argument-hint: "[PR number | PR URL] [--comment]"
allowed-tools:
  - Bash(gh:*)
  - Bash(git:*)
  - Bash(bash:*)
  - Read
  - Write
  - Edit
  - Glob
  - Grep
---

# Illustrating a PR

この PR を、15 歳に話すように説明する。相手は stack を知っているが、この変更は何も知らない engineer。大きな絵 1 枚、言葉はごくわずか、日本語で。

## PR の状況

- Argument: $ARGUMENTS
- 現在の branch の PR: !`gh pr view --json number,title,url,headRefOid,baseRefName,changedFiles,additions,deletions 2>/dev/null || echo "none"`

引数が PR を名指ししていれば、現在の branch より優先し、その PR の同じ field を取得する。引数の `--comment` は、手順 4 の置き場所をアーティファクトから comment に変える。

## 手順

1. 変更を読む。`gh pr view <pr> --json title,body,files,commits`、`gh pr diff <pr>`、触られたファイル。branch が checkout されていれば working tree を読み、そうでなければ `git fetch` して `git show <headRefOid>:<path>` を読む。どの振る舞いが変わるか、なぜか、レビュアーが見落としそうな 1 点は何かを言えたら完了。1 分で読める diff（typo、bump、rename）には絵を描かず、そう伝えて止まる。

2. 描く。自己完結した HTML page を scratchpad に `in-pictures.html` として書く。CSS と SVG は inline、font は system のもの、外部からは何も取得しない。script は書かない（`<script>`、`onclick` のような handler、`javascript:` の URL）。body の最初の要素は下の札で、一字一句このまま置く（左が灰色の「Claude Code」、右が紫の「generated」。バッジの画像は外部から取得することになるので使わない）。見出しは `Before / After` と `Flow` のうち合うものだけを、この順に置く。Artifacts タブの表示は幅約 1000 px なので、canvas の幅は 1000 px、本文の文字は 16 px 以上にする。明るい背景でも暗い背景でも読める色にする（`color-scheme: light dark`）。

   ```html
   <p style="display:flex;margin:0 0 16px;font:11px/20px Verdana,Geneva,sans-serif;color:#fff"><span style="padding:0 6px;background:#555">Claude Code</span> <span style="padding:0 6px;background:#8250df">generated</span></p>
   ```

3. local の Chrome で render する。device scale は 2、`--window-size` は canvas に合わせる。

   ```bash
   "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --hide-scrollbars \
     --window-size=1000,900 --force-device-scale-factor=2 \
     --screenshot=<dir>/panel.png file://<dir>/in-pictures.html
   ```

   そのあと PNG を Read する。何も切れておらず、label が線にも互いにも重ならず、言葉より先に絵から主張が読み取れたら完了。

4. 置く。PR は URL で指定する。

   - アーティファクト（既定）：`bash "${CLAUDE_SKILL_DIR}/../mode/scripts/publish-artifact.sh" <url> in-pictures <dir>/in-pictures.html --commit <headRefOid>` で出す。返る 1 行は `created`、`updated`、`unchanged` のどれかと、number、URL だ。続けて、`gh pr view <url> --json body --jq .body` で現在の body を取り、`## What changed` の節の最後の行に `- 図: [in-pictures](<URL>)（HTML。開いて目のアイコンで表示）` を、body の言語に直して置いて、`gh pr edit <url> --body-file <full body>` で直す。`## What changed` がない body（PR template のもの）では、template が証拠を置くと決めている見出し（`## Screenshot(s)` など）の最後、それもなければ本文の最後に置く。同じ URL の行がすでにあれば足さない。以前の実行が残した `## In pictures` の節は消す。ほかは何も変えない。
   - script が 1 で終わったら、page が型に合っていない。出た理由のとおりに直して、やり直す。型が違うと言われたら（以前の実行が Markdown で出していた）、`gh pr-artifact delete <url> in-pictures --yes` で自分の古いものを消してから出し直し、本文のリンクを新しい URL に替える。
   - script が 2 で終わったとき（アーティファクトが使えない）だけ、今までの置き方にする。下の section をファイルに書き、画像のディレクトリから `gh pr edit <url> --body-file <full body> --attach ./panel.png` を実行する。gh（≥ 2.99）は body が参照する `./file` を upload し、参照を asset の URL に書き換える。前回の `## In pictures` があれば置き換え、なければ作者の文章のあとに足す。
   - `--comment`：画像の行だけを書いたファイルで `gh pr comment <url> --body-file <file> --attach ./panel.png`。見出しも marker も付けない。

5. 日本語で報告する。絵を置いた URL と、その headline。

## section の形式

アーティファクトが使えないときだけ使う。

```markdown
## In pictures

![Claude Code generated](https://img.shields.io/badge/Claude_Code-generated-8250df?style=flat-square)

![<headline>](./panel.png)
```

バッジの行の次は必ず空行にする。ほかには何も書かない。絵がすべてを語る。
