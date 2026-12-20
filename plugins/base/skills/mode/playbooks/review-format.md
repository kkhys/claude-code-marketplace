# Review の文面

GitHub に載せる review の形。`playbooks/reviewing-a-pr.md` の 8 で読む。会話に出す verdict block はそのままで、ここが決めるのは PR に載る文面だ。owner が誰の repository でも同じ形を使う。

作者が最初の画面で知りたいのは 3 つ。判定、自分がすること、どこまで確かめてもらえたか。それ以外は、開けば読める場所（折りたたみ、アーティファクト、行ごとの comment）に置く。同じことを 2 か所に書かない。指摘の中身は行ごとの comment に、証拠はアーティファクトに、本文には件名と link だけを書く。

長さの上限：本文は折りたたみの外で 12 行、行ごとの comment は折りたたみの外で 4 文。空行、バッジの行、見出し、折りたたみの中は数えない。超える分は `<details>` に入れるか削る。

## 本文

テンプレートを Read で読み、当てはめる。見出しは一字一句そのまま使い、中身は日本語で書く。

- 承認：`../post-review/references/review-approve.md`
- 要修正と、`COMMENT` で送信する review：`../post-review/references/review-request-changes.md`

上から順に次のものが並ぶ。当てはまらない行と見出しは、置かない。

1. `(aside)`。Devin が関わる PR のときだけ。単独の 1 行。
2. LGTM の画像。承認のときだけ。
3. 判定。バッジだけの行、空行、決め手の 1 文。承認は「問題ありません。<決め手>。」、要修正は、直してほしい振る舞いを利用者の目線で 1 文（「〜のときは〜するよう修正をお願いします。」）。
4. `## Findings`。要修正のときだけ。1 件 1 行で「`path:line` 件名」。中身は行ごとの comment にあるので書かない。5 件を超えたら、重い順に 5 件と「ほか N 件」。diff にないファイルの指摘は行ごとの comment を付けられないので、中身を折りたたみ `Outside the diff (N)` に書く。
5. `## Previous findings`。2 回目以降だけ。1 行で「3 件: 修正済み 2、未修正 1（`path:line`）」。
6. `## Verification`。`Scope` は確かめた範囲（「動かして確認、17 ケース中 16 合格」か「コードのみ確認（画面と実行時の挙動に差分がないため）」）。`Not verified` は動かせなかったもの、読めなかったもの。あるのに隠さない。`Evidence` は証拠への link。
7. 折りたたみ `Checked (N)`。1 項目 1 文の箇条書きで、何を見てどうだったか。feature flag が OFF のときに見えるものと、main に入ったあとの本番への影響は、差分が関わるときだけ書く。読んだエージェントが複数なら、中でバッジごとに分ける。

LGTM の画像は、次で 1 つ選ぶ。取れなければ画像なしで進む。

```bash
curl -fsS -m 10 https://lgtm.kkhys.me/api/ids.json | jq -r '.entries | .[(now * 1000 | floor) % length] | "\(.id) \(.format)"'
```

```html
<a href="https://lgtm.kkhys.me/<id>"><img src="https://lgtm.kkhys.me/<id>.<format>" alt="LGTM!!" width="400" /></a>
```

## 行ごとの comment

```markdown
<バッジ>

<利用者に何が起きるか。1 文>
<原因の場所と、直す方向。1〜2 文> [<根拠の名前>](<URL>)

<details><summary>Repro</summary>

<再現の手順>

</details>
```

- 1 文目は、利用者に何が起きるかを、登場人物と操作の順で書く（「A が顧客と通話中に B がささやきで参加すると、A の文字起こしに B の発言が出ません。」）。
- 2〜3 文目は、原因の場所と、直す方向。書き換えた code を長く貼らない。置き換えが 1〜3 行であいまいさがないときだけ suggestion block を付ける。
- 根拠（仕様、公式ドキュメント、API の定義）があれば link を 1 つ。
- 再現の手順が 3 行を超えるなら `Repro` の折りたたみに入れる。
- `[critical]` は、`needs fix` の中で特に重いものだけ、1 文目の頭に付ける。ほかの severity の tag は付けない。
- 1 つの問題に 1 つの comment。同じ原因の指摘が複数の行にあるときは、最初の行に書き、ほかの行は「同じ原因です（上の comment）。」の 1 文にする。

## バッジ

review を読んだエージェントごとに、shields.io の静的バッジを付ける。ユーザーの名前で送る review の中で、どのエージェントの判断かを示す。これが `[from Claude Code]` の代わりになる。

形は `![<名前> <判定>](https://img.shields.io/badge/<名前>-<判定>-<色>?style=flat-square)`。URL の中では、名前と判定の空白を `_` に、`-` を `--` にする。

| 場所 | 判定 | 色 | 意味 |
| --- | --- | --- | --- |
| 本文 | `approved` | `2ea44f` | 承認 |
| 本文 | `needs fix` | `d73a49` | 要修正 |
| 本文 | `commented` | `6e7781` | `COMMENT` で送信する。質問だけの review と、下の層の修正を待つ stack の層 |
| comment | `needs fix` | `d73a49` | 直すまで承認しない。実行で再現できた指摘。既定 |
| comment | `question` | `0969da` | 答えがほしい。答え次第で `needs fix` になりうる。確かめきれなかったことを指摘として言い切らないために使う。1 つの review に 2 件まで |
| comment | `optional` | `6e7781` | 直さなくても承認する。1 つの review に 1 件まで |

- 名前は、実際に読んだものだけにする：`Claude Code`、`Codex`、Cursor の CLI で使ったモデルの系統名（`Gemini` など）。読ませていないエージェントのバッジを付けない。
- 本文では、判定の文の上に、バッジだけの行として並べる。行ごとの comment では、その指摘を出したエージェントのバッジを付ける（2 つが同じ指摘なら 2 つ）。
- 判定との関係：`needs fix` が 1 件でもあれば Request changes。`question` だけなら Comment。`optional` だけなら Approve。
- nit とほめ言葉は書かないので、`nit:`、`ask:`、`praise:` のような文字の印は使わない。種類はバッジの右側だけで示す。

例：

```markdown
![Claude Code approved](https://img.shields.io/badge/Claude_Code-approved-2ea44f?style=flat-square)
![Codex needs fix](https://img.shields.io/badge/Codex-needs_fix-d73a49?style=flat-square)
```

## Devin が関わる PR

PR に `AI: Devin` のラベルがある、作者が `devin-ai-integration[bot]`、branch が `devin/` で始まる、のどれかなら、Devin が関わる PR だ。Devin は `(aside)` で始まる comment を自分への指示として拾わない。`(aside)` は単独の 1 行で、いちばん上に置く。

- review の本文は常に `(aside)` にする。直してほしいことは行ごとの comment にある。
- `(aside)` を付けない comment：Devin にそのまま直してほしい指摘。`needs fix` である、直し方が 1 通りに決まり仕様や設計の判断が要らない、直す範囲がその行の近くで閉じている、の 3 つをすべて満たすもの。何をどう直すかを 1 文で言い切る。
- `(aside)` を付ける comment：人の判断が要るもの。`question`、`optional`、直し方が複数ある `needs fix`、仕様や設計に関わる `needs fix`、認証やデータの削除のように戻せないものに触る指摘。最後の 1 文を、PR の担当者に向けた依頼にする（「〜のどちらにするか、判断をお願いします。」）。
- 迷ったら付ける。Devin が勝手に直すより、人が 1 回読むほうが安い。
- `profiles.md` の「`(aside)` の使い分け」が「常に付ける」なら、どの comment にも付ける。

## 証拠の置き場

- ケースの表（# | ケース | 期待 | 実測 | 結果）、環境、録画、スクリーンショットは、アーティファクト `review-verification` に置く。本文には `Evidence` の link と、`Scope` の集計の 1 行だけを書く。表を本文に貼らない。
- 行ごとの comment から証拠を指すときは、アーティファクトの link に、見出しとケースの番号を添える（`[review-verification の Cases 3](<URL>)`）。アーティファクトの見出しには anchor が付かないので、見出しへの直 link は張れない。
- アーティファクトが使えないとき（`scripts/publish-artifact.sh` が 2 で終わった。権限がない、機能が無効、upload の失敗）は、`Evidence` の行を置かず、同じ中身を `<details><summary>Manual QA (16/17 passed)</summary>` の中に置く。アーティファクトの 1 行目の `generated` のバッジは写さない。review は本文の判定のバッジが署名し、投稿の script は判定でないバッジを拒む。画面の録画とスクリーンショットは、pr-qa の `--review` の経路が、review の本文の `## Manual QA` に置く。
- 実測は、見えた事実と数字（件数、ms）で書く。「正しく動いた」と書かない。

## 書かないもの

- ほめ言葉、前置き、PR の本文の言い直し、diff を読めば分かる変更の説明。
- 確かめていない推測。「〜と思われます」で埋めず、確かめたか未確認かのどちらかにする。
- naming、style、任意の refactor。
- 承認のときの「念のため」の提案。直さなくても merge できるものは、最大 1 件を折りたたみの中に書く。

文体はです・ます。事実を先に、判断をあとに書く。頼む形にする（「〜するよう修正をお願いします」）。書いたら `tools/unslop.md` に通す。

## 見た目

review の本文、行ごとの comment、返信に共通の決まり。1 つの行には 1 つの役割だけを置き、強調を足さず、順番と余白で読ませる。同じ種類のものは、どの review でも同じ形にする。

- バッジの行にはバッジだけを書く。バッジのあとは空行を 1 つ入れ、文は次の段落から始める。
- バッジ同士は半角スペース 1 つで横に並べる。順番は Claude Code、Codex、そのほかは名前の順。
- `(aside)`、LGTM の画像、バッジの行、判定の文は、それぞれ別の段落にする。画像の幅は 400 に固定する。
- 見出しは `##` だけ。見出しの前後は空行。見出しに記号、絵文字、コロンを付けない。
- 太字、斜体、絵文字、引用（`>`）、水平線を使わない。
- 箇条書きは 1 段だけ。1 項目 1 行。「ラベル: 中身」の項目（`Scope` など）は句点なし、文の項目は句点あり。1 つの箇条書きの中で混ぜない。
- path、関数名、値、command は backtick で囲む。場所は `path:line`。
- link には名前を付ける（`[名前](URL)`）。URL をそのまま貼らない。
- 表は折りたたみかアーティファクトの中だけに置く。
- 折りたたみは、details と summary の行、空行、中身、空行、閉じる行、の形。summary は英語の名前と件数だけ（`Checked (3)`）。
- code は fence に入れ、前後を空行にする。4 行を超えるなら折りたたみに入れる。
- 日本語と英数字の間は半角スペース 1 つ。

投稿の script（`post-pr-review.sh` と `reply-to-review-threads.sh`）が、共通の確認（`scripts/lib/review-format.py`）を通す。

- 自分で直すもの：バッジの行のあと、見出しの前後、折りたたみの前後と中の、足りない空行。バッジの間の余分な空白と、バッジの順番。
- 投稿せずに失敗するもの：バッジの行にほかの文字がある。`##` 以外の見出し。太字。入れ子の箇条書き。折りたたみの外の表。表にないバッジの判定。長さの上限（本文 12 行、comment 4 文、返信 2 文）。`question` が 3 件以上、`optional` が 2 件以上。

失敗したら、script が挙げた場所を削るか折りたたんで、やり直す。`<details open>` は最初から開いて見えるので、折りたたみに数えない。文は段落ごとに数えるので、1 文を複数の行に折り返してよい。

この形はまだ固まっていない。ユーザーが文面や見た目について言ったこと（長い、短い、読みにくい）は reflect の記録に残し、まとめのときにこのファイルを直す。見本は kkhys/me の PR 1137 にある（close されていることがある）。
