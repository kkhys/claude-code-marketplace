# 要修正の review の本文

下の block を写し、`<…>` を埋める。見出しは一字一句このまま使う。当てはまらない見出し（1 回目の `## Previous findings`）と、中身のない行は、置かない。決まりは `../../mode/playbooks/review-format.md` にある。

```markdown
(aside)

![Claude Code needs fix](https://img.shields.io/badge/Claude_Code-needs_fix-d73a49?style=flat-square)

<直してほしい振る舞いを利用者の目線で 1 文>修正をお願いします。

## Findings

- `path:line` <件名>

## Previous findings

N 件: 修正済み A、未修正 B（`path:line`）

## Verification

- Scope: <動かして確認、N ケース中 M 合格 | コードのみ確認（理由）>
- Not verified: <動かせなかったもの、読めなかったもの>
- Evidence: [review-verification](<アーティファクトの URL>)

<details><summary>Checked (N)</summary>

- <何を見て、どうだったか。1 項目 1 文>

</details>
```

- `(aside)` の行は、Devin が関わる PR のときだけ置く。
- `## Findings` は 1 件 1 行で、件名だけを書く。5 件を超えたら、重い順に 5 件と「ほか N 件」。
- バッジは、実際に読んだエージェントの分だけ、1 行に並べる。
- アーティファクトが使えないときは、`Evidence` の行を置かず、ケースの表を `<details><summary>Manual QA (M/N passed)</summary>` の中に入れる。

`COMMENT` で送信する review は、同じ形でバッジを `commented`（色 `6e7781`）にし、`## Findings` を置かない。判定の文は次のどちらかにする。

- comment が `question` だけ：「<N> 点、確認させてください。」
- stack で下の層の修正を待つ：「この差分に指摘はありません。承認は下の PR の修正を待ちます。」
