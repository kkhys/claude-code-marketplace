# 承認の review の本文

下の block を写し、`<…>` を埋める。見出しは一字一句このまま使う。中身のない行（`Not verified`、`Evidence`）と、中身のない折りたたみは、行ごと置かない。決まりは `../../mode/playbooks/review-format.md` にある。

```markdown
(aside)

<a href="https://lgtm.kkhys.me/<id>"><img src="https://lgtm.kkhys.me/<id>.<format>" alt="LGTM!!" width="400" /></a>

![Claude Code approved](https://img.shields.io/badge/Claude_Code-approved-2ea44f?style=flat-square)

問題ありません。<決め手を 1 文>。

## Verification

- Scope: <動かして確認、N ケース中 M 合格 | コードのみ確認（理由）>
- Not verified: <動かせなかったもの、読めなかったもの>
- Evidence: [review-verification](<アーティファクトの URL>)

<details><summary>Checked (N)</summary>

- <何を見て、どうだったか。1 項目 1 文>

</details>
```

- `(aside)` の行は、Devin が関わる PR のときだけ置く。
- 画像は、`ids.json` が取れなかったら置かない。
- バッジは、実際に読んだエージェントの分だけ、1 行に並べる。
- アーティファクトが使えないときは、`Evidence` の行を置かず、ケースの表を次の折りたたみに入れる。

```markdown
<details><summary>Manual QA (M/N passed)</summary>

| # | ケース | 期待 | 実測 | 結果 |
| --- | --- | --- | --- | --- |

</details>
```
