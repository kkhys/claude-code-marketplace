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

この PR を 15 歳に説明するように説明する。相手は、stack は知っているがこの
変更は何も知らない engineer。大きな絵 1 枚、言葉はごく少なく、日本語で。

## PR の状況

- Argument: $ARGUMENTS
- 現在の branch の PR: !`gh pr view --json number,title,url,headRefOid,baseRefName,changedFiles,additions,deletions 2>/dev/null || echo "none"`

PR を名指しする argument は、現在の branch より優先する。その PR について
同じ field を取得する。argument の `--comment` は、手順 4 で description
ではなく comment を選ぶ。

## 手順

1. 変更を読む。`gh pr view <pr> --json title,body,files,commits`、
   `gh pr diff <pr>`、そして触られた file。branch が checkout されていれば
   working tree を、そうでなければ `git fetch` して
   `git show <headRefOid>:<path>` を読む。どの振る舞いが変わるか、なぜか、
   レビュアーが見落としそうな 1 点は何かを言えたら完了。1 分で読める diff
   （typo、bump、rename）には絵を描かない。そう伝えて止まる。

2. 描く。自己完結した HTML page を scratchpad に書く。CSS と SVG は
   inline、font は system のもの、外部からは何も取得しない。canvas の
   大きさは自由に決めてよい。GitHub は PR の画像を幅約 900 px で表示する
   ので、1600 px の canvas なら本文の文字は 30 px 以上にする。

3. local の Chrome で、device scale 2、`--window-size` を canvas に合わせて
   render する：

   ```bash
   "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --hide-scrollbars \
     --window-size=1600,900 --force-device-scale-factor=2 \
     --screenshot=<dir>/panel.png file://<dir>/panel.html
   ```

   そのあと PNG を Read する。何も切れておらず、label が線にも互いにも
   重ならず、言葉より先に絵から主張が読み取れたら完了。

4. 置く。下の section を file に書き、画像のディレクトリから gh（≥ 2.99）を
   実行する。PR は URL で指定する。gh は body が参照する `./file` を
   それぞれ upload し、参照を asset の URL に書き換える。

   - Description（既定）：
     `gh pr view <url> --json body --jq .body` で現在の body を取る。前回の
     実行が残した `## In pictures` section があれば置き換え、なければ作者の
     文章のあとに追加する。ほかは何も変えない。そのうえで
     `gh pr edit <url> --body-file <full body> --attach ./panel.png`。
   - `--comment`：`gh pr comment <url> --body-file <section> --attach ./panel.png`。
     見出しは付けない。

   text は書いたとおりに投稿する。`[from Claude Code]` の marker は付けない。

5. 日本語で報告する。絵が置かれた URL と、その headline。

## Section の形式

```markdown
## In pictures

![<headline>](./panel.png)
```

ほかには何も書かない。絵がすべてを語る。
