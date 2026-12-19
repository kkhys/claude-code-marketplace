# 人の PR を review する

PR の URL を渡されて review を頼まれ、作者が自分でないときの手順。読む、動かして確かめる、証拠を作る、PENDING の review を作る、条件を満たせば判定を送信する、までを通しで行う。判断が要るものだけユーザーに聞く。

review はあなたのもの。ただし相手の code はあなたのものではない。相手の branch に push しない。code を直さない。パスはどれも入口のスキルのディレクトリから。

## 止める線

- 相手の branch に push しない。code を直さない。
- 9 の条件と読み直しを済ませずに送信しない。
- 見張り（`babysitting-pr`）の中では、approve も送信もしない。
- 同じ head に 2 回送信しない。review、PENDING、証拠は、足さずに置き換える。

## 手順

1. 読む。
   - `gh pr view <url> --json number,title,body,author,labels,baseRefName,headRefName,headRefOid,reviewRequests` と `gh api user --jq .login`（自分の login）を取る。作者が自分なら、この手順書は使わない。`base:reviewing-pr` で verdict block を出して終わり、何も送信しない。
   - この手順で review をすでに送ったかを読む（9 の `reviews` の command）。数えるのは、本文が Claude Code のバッジか `[from Claude Code]` で始まる送信済みの review だけだ。ユーザーが画面から返信した comment も、GitHub は同じ login の review として記録する。その review の `commit_id` が今の `headRefOid` と同じなら、review をやり直さず、送り直さず、その review の URL（`html_url`）と判定を報告して終わる。head が進んでいれば「2 回目以降の review」の節で進める。
   - Skill tool で `base:reviewing-pr` を PR の URL で呼ぶ。その「対象」で stack の一連を集め、「review」の決まり（diff の先を読む、case のある指摘だけを残す）を 3 と 5 で使う。verdict block は 7 まで出さない。
   - 本文に issue やチケットの URL があり、このセッションにその接続（Notion など）があれば、それで仕様を読む。読めなければ「仕様は未確認」と書いて進む。
2. PR の head を別の worktree に取り出す。`git worktree add --detach <dir> origin/<base>` のあと、その中で `gh pr checkout <number>` を実行する。今のディレクトリがその repository の clone でなければ、先に `gh repo clone <owner>/<repo> <一時ディレクトリ>` で取ってくる。以後の読む、動かす、script の実行は、すべてこの worktree で行う。取り出した commit（`git rev-parse HEAD`）を控える。これが「検証した commit」だ。PR の code を動かしてよいのは、head の branch がその repository の中にあるときだけだ（`gh pr view <url> --json isCrossRepository` が `false`）。そこへ push できるのは、書き込み権限のある人と bot だけだからだ。fork からの PR は、テストも app も動かさず、読むだけで確かめる。そのときは 9 の「検証を実行できなかった」に当たるので、PENDING で止まって聞く。
3. `base:reviewing-pr` の「review」にある `code-review` の呼び出しを、ここで行う。Skill tool で、PR 番号を対象に呼ぶ。stack は `--stack` を付ける。深さは PR の大きさと危なさで選ぶ：50 行未満は `low`、ふつうは `medium`、危ない変更（`playbooks/review-panel.md` の表の最後の行）か 400 行超は `high`。`max` と `ultra` は使わない。`--comment` と `--fix` は付けない。
4. `playbooks/review-panel.md` を読み、その表で選んだ相手にも読ませる。PR のラベルや本文から、作成に使われたエージェントが分かるときは、それと違う系統のモデルに読ませる。Claude が作った PR なら、外部の CLI に送ってよい repository では、表が「頼まない」でも外部の CLI を 1 つ足す。
5. 集まった指摘を 1 つずつ確かめる。該当の行を読み直し、動かせるものは worktree でテストか `run` スキルを使って再現する。指摘は 2 つに分けて持つ：実行で証明できたものと、行を読んで確かめただけのもの。再現できなかったものは「再現手順は未確認」と書く。手順を作り上げない。違っていた指摘は捨てる。
6. 証拠を作る。判定は PR 全体に出すので、検証は 2 の commit で実際に実行する。
   - approve 相当に見えるなら、review の観点からテストケースを作って実行する。要修正なら、指摘を再現する。
   - 仕様と合っているかを、PR の本文とチケットから確かめる。
   - 画面の変更は録画する。Agent tool を `subagent_type: "base:qa-recorder"` で起動する。kickoff は、`worker.md` を読ませる行、PR の URL、`--review`、2 の commit、`<入口のスキルのディレクトリ>/../recording-pr-qa` の絶対パス。subagent は録画をアーティファクト `review-verification` に置き、ケースごとの合否と、その number と URL だけを返す。review には触らない。
   - 画面の変更でなければ、実行した command と結果を `artifact-templates.md` の型でファイルに書き、`bash <入口のスキルのディレクトリ>/scripts/publish-artifact.sh <PR の URL> review-verification <file> --commit <2 の commit>` で出す。
   - どちらも、返った URL を 8 の本文の `Evidence` に置く。置けなかったとき（script が 2 で終わった、subagent が `BLOCKED: publish` を返した）は、`playbooks/review-format.md` の「証拠の置き場」の、アーティファクトが使えないときの形にする。
7. `base:reviewing-pr` の verdict block を書く。見出しは一字一句変えない。この block は最後の報告にもそのまま載せる。bot が起動した session では、最後の message しか人に届かない。
8. PENDING の review を作る。自分の PENDING の review がこの PR にすでにあれば（9 の `reviews` の読み方で分かる）、先に片づける。本文に Claude Code のバッジがあるものは前回のこの手順の残りなので、`gh api --method DELETE repos/<owner>/<repo>/pulls/<number>/reviews/<id>` で消し、消したことを報告に書く。バッジのないものはユーザーが書きかけた下書きなので、触らずに止まって聞く。`playbooks/review-format.md` を読んで文面を作り、Skill tool で `base:posting-pr-review` を呼んで投稿する。本文に判定と確かめた範囲、指摘は行ごとの comment。録画をアーティファクトに置けなかったときだけ、このあとで `bash <入口のスキルのディレクトリ>/../recording-pr-qa/scripts/place-qa-review.sh` で、review の本文に録画を置く。順番は変えられない。GitHub は 1 人に PENDING の review を PR ごとに 1 つしか許さず、投稿の script は新しく作るからだ。
9. 送信するかを決める（次の節）。
10. worktree を消す（`git worktree remove <dir>`）。2 で clone したなら、それも消す。

## 9. 送信

`profiles.md` の「頼まれた review の判定の送信」の行が自動で、下の共通の条件をすべて満たすときだけ、8 の review を送信する。1 つでも満たさなければ、PENDING のまま止まり、ユーザーに聞く。

共通の条件：

- 検証を、2 の commit で実際に実行できた。
- PR の作者が自分でない。
- 自分が reviewer に指定されているか、ユーザーがこの会話で review を頼んだ。
- この PR への自分の送信済みの review が 3 回未満。

判定：

| 送信 | 条件 |
| --- | --- |
| `APPROVE` | 再現できる bug がなく、`[critical]` が残っていない。comment は `optional` だけか、ない |
| `REQUEST_CHANGES` | 実行で再現できた指摘（`needs fix`）が 1 つ以上ある |
| `COMMENT` | comment が `question` だけ。または stack で、この差分に指摘はないが下の層に `REQUEST_CHANGES` がある |

ユーザーに聞く場面（PENDING のまま止まる）：

- 戻せない変更を含む。認証、課金、データの削除、DB の migration。
- 4 回目の自動 review になる。
- 重そうなのに再現できなかった指摘がある。
- 仕様があいまいで、PR とチケットが食い違う。
- 良し悪しが主観で決まる（音声の品質など）。
- 検証を実行できなかった。

送信の直前に、gh で 3 つを読み直す。会話の初めに読んだ値は使わない。

```bash
gh pr view <url> --json author,headRefOid --jq '[.author.login, .headRefOid]'
gh api "repos/<owner>/<repo>/pulls/<number>/reviews?per_page=100" \
  --jq '[.[] | select(.user.login == "<自分の login>")] | {submitted: map(select(.state != "PENDING")) | length, pending: map(select(.state == "PENDING")) | map(.id)}'
```

作者が自分でない、`headRefOid` が 2 の commit と同じ、`submitted` が 3 未満。3 つとも成り立てば、`pending` の id を使って送信する。1 つでも成り立たなければ、review を PENDING のまま残して止まり、ユーザーに聞く。head が進んでいたときも同じだ。review を作り直さず、検証をやり直して送信することもしない。進んだ commit と、増えた差分の要約を報告の 1 行目に書く。

```bash
gh api --method POST repos/<owner>/<repo>/pulls/<number>/reviews/<review id>/events -f event=<APPROVE|REQUEST_CHANGES|COMMENT>
```

## stack のとき

- 下の PR から順に見る。各 PR は、その親との差分だけを対象にする。指摘は、それを持ち込んだ PR に付ける。
- stack 全体として成り立つかは別に見る。いちばん上を取り出して動かし、途中の層が壊したものを上の層が直しているだけ、という形になっていないかを確かめる。
- review は PR ごとに 1 つ。対象は、自分が reviewer に指定されている PR だけ。ほかの層は文脈として読む。
- 判定は PR ごとに出す。その PR の差分に再現できる指摘があれば `REQUEST_CHANGES`。指摘がなく、下の層がすべて approve 相当なら `APPROVE`。指摘はないが下の層に `REQUEST_CHANGES` があるなら `COMMENT` で送信し、「この差分に指摘はありません。承認は下の PR の修正を待ちます。」と書く。
- rebase のあとに差分が変わっていなければ（`git patch-id` が同じなら）、前の判定をそのまま使い、見直さない。3 回の上限は PR ごとに数える。
- 証拠は、振る舞いが出そろういちばん上の層で撮る。途中の層だけで見える振る舞いがあるときは、その層でも撮る。

## 2 回目以降の review

自分の送信済みの review がすでにある PR では、次のように変える。

- `code-review` は PR 全体にもう一度かける。1 回目の見落としと、新しい差分と変わっていない code のかみ合わせを拾うためだ。それとは別に、前回 review した commit から今の head までの差分を重点的に読む。前回の commit は、自分の最後の review の `commit_id` から取る（上の `reviews` の応答にある）。rebase されていたら `git range-diff` で比べる。差分が触る呼び出し元とテストは読む。
- 前回の指摘を 1 つずつ、同じ再現の手順で確かめ直す。直ったもの、直っていないもの、直し方が別の問題を生んだもの、に分けて書く。
- 前回から変わっていない部分に、新しい指摘を足さない。例外は、実行で再現できる bug を見つけたときだけで、前回見落としたことを書く。
- 検証（テスト、動作の確認、必要なら録画）は今の head でやり直す。証拠は同じ名前で出し直す。
- 差分が元の PR の半分を超えるか、設計が変わっていたら、1 回目と同じ扱いにし、変わっていない部分への指摘の制限も外す。そうしたことを報告に書く。

## 報告

1 行目は、ユーザーに決めてほしいことがあればそれを書く。なければ、判定と、送信したか PENDING で止めたかを書く。続けて、7 の verdict block を省かずに載せ、そのあとに review の URL、証拠の場所、読ませたモデル（`playbooks/review-panel.md` の最後の 1 行）、検証した commit を書く。review の文面について言われたこと（長い、短い、読みにくい）は、`playbooks/reflect.md` の「毎回の記録」に残す。
