# アーティファクトの本文の型

PR のアーティファクトに置く文書の型。どの名前をいつ作り、リンクを本文のどこに置くかは `playbooks/opening-a-pr.md` の「証拠」にある。出すのは `scripts/publish-artifact.sh` で、ここは中身の形だけを持つ。

## どの型にも共通

- 1 行目はバッジ `![Claude Code generated](https://img.shields.io/badge/Claude_Code-generated-8250df?style=flat-square)` だけの行で、2 行目は必ず空行にする。ユーザーが中身を確かめる前に置かれるので、誰が作ったかを先に言う。形は `playbooks/review-format.md` の「バッジ」で、名前は `Claude Code`、判定は `generated`、色は `8250df`。HTML は外部から何も取得しないので、body の最初の要素を、同じ見た目の札（下の「in-pictures」の 1 行）にする。script は、バッジと空行で始まらない本文と、札のない page を出さない。script は本文の最後に `<!-- publish-artifact: … -->` の 1 行を足す。次に出すとき、同じ入力から出したものかをこの行で見分けるので、自分では書かない。
- 見出しは英語で、一字一句このまま、この順に置く。中身は PR の言語で書く。当てはまらない見出しは置かない。ここにない見出しを足さない。
- 同じ結果からは、何度作っても同じ本文になるように書く。日時、かかった時間、一時ディレクトリの path、乱数、空いていた port のように、実行のたびに変わる値を入れない。出力を貼るときは、時刻と秒数の行を削ってから貼る。表の行はケースの番号順に並べる。
- 見た目は `playbooks/review-format.md` の「見た目」に従う。違いは 1 つ。表を折りたたみの外に置いてよい。
- 画像と動画は本文のファイルと同じディレクトリに置き、`![<n> <state>](./<file>.png)`、単独の段落の `![](./qa.mp4)` と書いて、`--attach` で渡す。`<img>` の tag は書き換えられず、壊れた画像になる。画像は 10 MB まで。HTML には添付できないので、`data:` の URL で埋める。
- 公開の repository に、秘密の情報や顧客のデータが写った素材を載せない。アーティファクトを消しても、upload したファイルは URL を知っていれば開ける。写り込むときは載せずに、ユーザーに聞く。

## verification と review-verification

````markdown
![Claude Code generated](https://img.shields.io/badge/Claude_Code-generated-8250df?style=flat-square)

## Summary

- Result: <N> ケース中 <M> 合格
- Head: `<短い SHA>`
- Not verified: <確かめられなかったものと、その理由>

## Environment

- Runtime: <browser、OS、runtime とその版>
- Command: `<起動や実行の command>`
- URL: <確かめた URL>

## Cases

| # | Case | Expected | Actual | Result |
| --- | --- | --- | --- | --- |
| 1 | <人ができる操作 1 つ> | <期待> | <見えた事実と数字> | pass |

## Checks

| Check | Result |
| --- | --- |
| `<走らせた command>` | <12 件すべて通過> |

## Reproduction

<bug を直す前に落ちた手順と、その出力>

## Performance

<前後の数字。単位、実行回数、幅>

## Recording

![](./qa.mp4)

## Screenshots

<n>. <state>

![<n> <state>](./<n>-<state>.png)

<details>
<summary>Output</summary>

```
<実行の出力。長いときは最後の 40 行>
```

</details>

## Verifier

```
<検証役が返した block を、VERDICT の行からそのまま>
```
````

- `Result` の列は `pass` か `fail`。`Actual` は見えた事実と数字（件数、ms、文字列）で書き、「正しく動いた」と書かない。
- テストや command だけで確かめた PR は、`## Cases` を置かず、`## Checks` と `Output` で示す。`Summary` の `Result` は check の数で書く（`3 check 中 3 合格`）。
- `Not verified` は、なければ行ごと置かない。あるのに隠さない。
- `## Verifier` は、`playbooks/shipping.md` の 5 で、merge しない repository では手順書の shipping の段で、本体が書き足す。検証役 `base:verifier` が返した block を、言い換えずに 1 つの code fence に入れる。`FAIL` も書く。block の形は `agents/verifier.md` が持ち、判定は `VERDICT:` の行、判定した SHA は `head:` の行にある。今の本文は `gh pr-artifact view <アーティファクトの URL> --json body --jq .body > <file>` でファイルに落とし（URL は `scripts/publish-artifact.sh --check <PR の URL> verification` が返す）、最後の `<!-- publish-artifact: … -->` の行を除き、`## Verifier` がすでにあれば置き換えてから、head の SHA を `--commit` に付けて同じ名前で出し直す。
- `## Reproduction` は bug の修正、`## Performance` は性能の変更のときだけ置く。この 2 つのために別の名前のアーティファクトを作らない。

## decisions

```markdown
![Claude Code generated](https://img.shields.io/badge/Claude_Code-generated-8250df?style=flat-square)

<何の作業で、いくつの判断をしたかを 1 文>

| # | Decision | Chosen | Alternative | Why | Revert |
| --- | --- | --- | --- | --- | --- |
| 1 | <決めたこと> | <選んだ案> | <選ばなかった案> | <理由と、その証拠（commit、`path:line`、計測）> | <戻し方> |

## Open

- <決まっていないこと。ユーザーの判断を待つもの>
```

`tools/show-me-your-work.md` の記録があれば、その行から作る。TSV をそのまま貼らず、形を決めた判断だけを選び、読める文に直す。`ts` の列は入れない。

## in-pictures

HTML の page 1 枚で、`base:illustrate` が作る。body の最初の要素は次の札で、一字一句このまま置く。左が灰色の「Claude Code」、右が紫（`#8250df`）の「generated」で、inline の CSS だけで描く。

```html
<p style="display:flex;margin:0 0 16px;font:11px/20px Verdana,Geneva,sans-serif;color:#fff"><span style="padding:0 6px;background:#555">Claude Code</span> <span style="padding:0 6px;background:#8250df">generated</span></p>
```

見出しは `Before / After`（変更の前と後を 1 枚で）と `Flow`（変わった流れの図）の 2 つで、この順に、合うものだけを置く。絵は 1 枚で足りることが多い。

## ui-diff

HTML なので、型は `../pr-qa/references/ui-diff.html` にあり（body の最初の要素は in-pictures と同じ札）、`../pr-qa/scripts/build-ui-diff.py` がそこから作る。作り方は `../pr-qa/references/ui-diff.md`。
