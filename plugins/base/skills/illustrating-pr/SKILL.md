---
name: illustrating-pr
description: PR を engineer 向けの eli15 の絵 1 枚にして、gh --attach で PR description（または comment）に置く
argument-hint: "[PR number | PR URL] [--comment]"
disable-model-invocation: true
allowed-tools:
  - Bash(gh:*)
  - Bash(git:*)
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

引数が PR を名指ししていれば、現在の branch より優先し、その PR の同じ field を取得する。引数の `--comment` は、手順 4 の置き場所を description から comment に変える。

## 手順

1. 変更を読む。`gh pr view <pr> --json title,body,files,commits`、`gh pr diff <pr>`、触られたファイル。branch が checkout されていれば working tree を読み、そうでなければ `git fetch` して `git show <headRefOid>:<path>` を読む。どの振る舞いが変わるか、なぜか、レビュアーが見落としそうな 1 点は何かを言えたら完了。1 分で読める diff（typo、bump、rename）には絵を描かず、そう伝えて止まる。

2. 描く。自己完結した HTML page を scratchpad に書く。CSS と SVG は inline、font は system のもの、外部からは何も取得しない。canvas の大きさは自由。GitHub は PR の画像を幅約 900 px で表示するので、1600 px の canvas なら本文の文字は 30 px 以上にする。

3. local の Chrome で render する。device scale は 2、`--window-size` は canvas に合わせる。

   ```bash
   "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --hide-scrollbars \
     --window-size=1600,900 --force-device-scale-factor=2 \
     --screenshot=<dir>/panel.png file://<dir>/panel.html
   ```

   そのあと PNG を Read する。何も切れておらず、label が線にも互いにも重ならず、言葉より先に絵から主張が読み取れたら完了。

4. 置く。下の section をファイルに書き、画像のディレクトリから gh（≥ 2.99）を実行する。PR は URL で指定する。gh は body が参照する `./file` をそれぞれ upload し、参照を asset の URL に書き換える。

   - description（既定）：`gh pr view <url> --json body --jq .body` で現在の body を取る。前回の実行が残した `## In pictures` section があれば置き換え、なければ作者の文章のあとに足す。ほかは何も変えない。そのうえで `gh pr edit <url> --body-file <full body> --attach ./panel.png`
   - `--comment`：`gh pr comment <url> --body-file <section> --attach ./panel.png`。見出しは付けない

   text は書いたとおりに投稿する。`[from Claude Code]` の marker は付けない。

5. 日本語で報告する。絵を置いた URL と、その headline。

## section の形式

```markdown
## In pictures

![<headline>](./panel.png)
```

ほかには何も書かない。絵がすべてを語る。
