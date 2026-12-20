# アーティファクトに置く

手順 6 の最初に読む。ケースの一覧、スクリーンショット、MP4 を PR の Artifacts タブに置き、PR の本文か review には、結果の文とリンクだけを書く。名前、リンクを置く見出し、本文の型は mode のスキルが決めている。書く前に次の 2 つを読む。

- `${CLAUDE_SKILL_DIR}/../mode/artifact-templates.md`：本文の型と、どの型にも共通の決まり
- `${CLAUDE_SKILL_DIR}/../mode/playbooks/opening-a-pr.md` の「証拠」：名前、リンクの行の形、template のある repository での置き場

## 出す

1. 素材を見る。公開の repository（`gh repo view <owner>/<repo> --json visibility`）で、秘密の情報や顧客のデータが写ったスクリーンショットや動画は載せない。写っていれば、置かずに止まり、どのファイルに何が写っているかを伝える。アーティファクトを消しても、upload したファイルは URL を知っていれば開ける。
2. ファイルを置いたディレクトリに、`artifact-templates.md` の verification の型で `verification.md` を書く。中身の言語は PR の body の言語に合わせるので、書く前に body を読む。書き直して出し直すと、版が 1 つ増える。`## Cases` はケースの表、`## Checks` は呼び出し元が渡した check と結果（なければ置かない）、`## Recording` は `![](./qa.mp4)`、`## Screenshots` は番号付きの caption と `![<n> <state>](./<n>-<state>.png)`。`Head` は `headRefOid` の短い形。`Environment` には手順 2 で選んだ環境と理由を書く。確認していないことは `Not verified` に書く。
3. 名前を決める。ユーザー自身の PR は `verification`。ユーザーが review する PR（`--review`、または `author.login` が viewer と違う）は `review-verification`。作者の `verification` と分けるためだ。
4. 出す。`--commit` は、確かめた `headRefOid` だ。

   ```bash
   bash "${CLAUDE_SKILL_DIR}/../mode/scripts/publish-artifact.sh" <url> <name> verification.md \
     --commit <headRefOid> --attach ./<n>-<state>.png --attach ./qa.mp4
   ```

   1 行が返る。`created`、`updated`、`unchanged` のどれかと、number、URL。同じ head で、本文も添付の中身も同じなら `unchanged` で、何も upload されない。
5. 見た目が変わる変更なら、`references/ui-diff.md` のとおりに `ui-diff` も出す。

script が 1 で終わったら、本文が型に合っていない。理由のとおりに `verification.md` を直してやり直す。2 で終わったら、アーティファクトには置けない。拡張がない、機能が無効、権限がない、upload の失敗のどれかだ。そのときだけ、SKILL.md の手順 6 にある今までの方法（body に `gh pr edit --attach`、review に `place-qa-review.sh`）で置く。それも通らなければ（対象の repository に write 権限がない）、録画したファイルの場所をユーザーに伝え、文字の結果だけを書く。

## PR の本文に書く（ユーザー自身の PR）

現在の body を取り（`gh pr view <url> --json body --jq .body`）、次の部分だけを変えた `qa-body.md` を書いて、`gh pr edit <url> --body-file qa-body.md` で置く。添付はアーティファクトにあるので、`--attach` は付けない。同じ URL の行がすでにあれば、その行を置き換える。足さない。

- `## Verification` がある body：その節の最後に、結果の 1 行と、リンクの 1 行を置く。

  ```markdown
  - ブラウザで 3 ケースを確認し、すべて期待どおり
  - 証拠: [verification](https://github.com/OWNER/REPO/pull/123/artifacts/1)
  ```

- `### Test Cases (Human-Verified)` と `## Screenshot(s)` を持つ template：Human-Verified の checkbox、not-checked の一覧、`## Testing Environment(s)` の印は、SKILL.md の手順 6 のとおりに今までと同じ形で埋める。`## Screenshot(s)` には証拠の block の代わりに、上の 2 行を節の最後に置く。`base:qa-recorder` として、ユーザーが確かめる前に置くときは、Human-Verified の一覧のすぐ上に、アーティファクトと同じバッジの行（`artifact-templates.md` の「どの型にも共通」）と、その次の空行を置く。人が確かめた印に見えるからだ。
- どちらの見出しもない body：本文の最後に 2 行を置く。
- `ui-diff` を出したときは、`## What changed` の最後（template のある body では上と同じ場所）に `- 画面の前後: [ui-diff](<URL>)（HTML。開いて目のアイコンで表示）` を置く。

## review に書く（ユーザーが review する PR）

review の本文には、ケースの一覧と結果を文で書き、最後にアーティファクトへのリンクを置く。表、画像、動画は本文に置かない。

```markdown
## Manual QA

- 1. <case>: <observed>（pass）
- 2. <case>: <observed>（fail。期待は <expected>）
- 証拠: [review-verification](https://github.com/OWNER/REPO/pull/123/artifacts/2)
```

- 人が `/base:pr-qa --review` と打ったとき：この section を `qa-body.md` に書き、ファイルを付けずに `bash "${CLAUDE_SKILL_DIR}/scripts/place-qa-review.sh" <url> qa-body.md` で、ユーザーの pending review に置く。
- `base:qa-recorder` として `playbooks/reviewing-a-pr.md` から呼ばれたとき：review には触らない。アーティファクトの number と URL を返す。review の本文の `Evidence` は本体が書く。
- 指摘ごとの証拠は、その行の comment から、アーティファクトのリンクに見出しとケースの番号を添えて指す（`[review-verification の Cases 3](<URL>)`）。アーティファクトの見出しには anchor が付かないので、見出しへの直リンクは張れない。
