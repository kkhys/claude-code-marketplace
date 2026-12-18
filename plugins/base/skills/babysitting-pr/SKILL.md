---
name: babysitting-pr
description: >-
  PR が本当に merge できるようになるまで見張る。CI、review thread、merge state を
  long-poll し、CI の失敗と review comment を自分で直し、Copilot review を
  指摘が止まるまで再依頼する。
when_to_use: >-
  PR を 1 回確認するのではなく、見張り続けてほしいとき。「PR 監視して」
  「CI 見張ってて」「マージできるようになるまで見てて」"babysit the PR"。
  PR を開いた直後に merge 可能まで任せたいとき、Copilot の指摘が止まるまで
  直し続けてほしいときも。
argument-hint: "[PR number | PR URL]"
allowed-tools:
  - Bash(gh:*)
  - Bash(git:*)
  - Bash(bash:*)
  - Read
  - Edit
  - Write
  - Glob
  - Grep
  - Agent
  - Skill
---

# Babysitting a PR

1 つの PR を、手を離さずに終わりの状態まで運ぶ。静かな snapshot 1 つには何の意味もない。check は queue に入り、Copilot の review は push の数分後に届き、mergeability は遅れて計算される。仕事が終わるのは、下の terminal condition が実際に満たされたときだけ。

## PR の状況

!`gh pr view --json number,title,url,state,isDraft,mergeStateStatus 2>/dev/null || echo "No open PR found for the current branch"`

## 「done」の意味

目標は、babysitting を始めた時点の draft 状態で決まる。

| 開始時 | Terminal condition |
|---|---|
| Ready for review | CI が green、merge conflict なし、未解決の review thread なし、Copilot loop が閉じている、`mergeable` が `MERGEABLE` |
| Draft | CI が green、未解決の review thread なし、Copilot loop が閉じている |

レビュアーの approval は、あえて条件に入れていない。green で conflict がなく review も片づいているのに、必須の approval で `BLOCKED` になっている PR は、人間にしか動かせないところまで来ている。ready と報告して止まる。poll を続けない。

次のときも止まる。

- PR が merge または close された。terminal state をすぐ報告する
- ユーザーが要る blocker がある。merge conflict、rerun の予算切れ、Copilot の回数上限、product や design の判断が要る review feedback、`gh` の認証や push の失敗、worktree にある無関係な未 commit の変更

それ以外はすべて途中の状態だ。push も、rerun も、green になった CI も。snapshot がたまたま落ち着いて見えても、最終 summary は出さない。

## watcher

`pr-watch.sh` は PR の状態を 1 つの JSON snapshot にまとめ、`terminal` の判定、`blockers` の一覧、`actions` の一覧を付ける。mergeability を生の field から導き直さず、この導出済みの field を信頼する。上の terminal のルールを実装していて、`scripts/test-pr-watch.sh` が検証している。

```bash
# One snapshot (start here to learn the current state)
bash "${CLAUDE_SKILL_DIR}/scripts/pr-watch.sh" --once

# Block until something actually changes (the normal way to wait)
bash "${CLAUDE_SKILL_DIR}/scripts/pr-watch.sh" --wait

# Trimmed logs for every failed job on the head SHA
bash "${CLAUDE_SKILL_DIR}/scripts/pr-watch.sh" --failed-logs

# Rerun only the failed jobs (budget: 3 cycles per head SHA)
bash "${CLAUDE_SKILL_DIR}/scripts/pr-watch.sh" --retry-failed

# Ask Copilot for a fresh review of the current head SHA (cap: 5 rounds)
bash "${CLAUDE_SKILL_DIR}/scripts/pr-watch.sh" --request-copilot-review
```

現在の branch 以外の PR を見るときは `--pr <number|url>` を付ける。

`--wait` は 30 秒ごとに poll し、状態の fingerprint が変わるとすぐ返る。変化がなければ 7 分後に `timed_out: true` で返る。**Bash tool の `timeout` を `450000` にして呼ぶ。** 既定の 2 分では long-poll が殺され、待つたびに呼び出しが無駄になる。long-poll のおかげで、1 時間の監視が 100 回ではなく数回の tool 呼び出しで済む。

rerun と Copilot の回数の counter は state file に残るので、予算は呼び出しをまたいで保たれる。ユーザーがやり直したいときは `--reset-state` で消す。

snapshot の schema と、裏で呼ぶ生の `gh` コマンドは `references/watcher-output.md` にある。下の loop に出てこない field が要るときに読む。

## preflight

1. `--once` で snapshot を取る。ユーザーが PR の番号か URL を指定したなら `--pr $ARGUMENTS` を付ける。引数がなければ、現在の branch から PR を推定する。`pr.state` が `OPEN` でなければ、報告して止まる
2. `pr.is_draft` を控える。session 全体の目標がこれで決まる
3. `local.dirty` が true なら `git status` を調べる。無関係な未 commit の変更があると、編集は安全でない。止まって尋ねる。この skill のどの手順も、誰かの作業中の変更を決して捨てない
4. `local.on_head_branch` が false なら、PR の head branch を checkout する。修正はすべて review 中の branch に載せる

## loop

各反復は、1 つの snapshot をもとに多くて 1 つのことをし、新しい snapshot を取る。順序に意味があるので、上からたどる。

1. `stop_pr_merged` / `stop_pr_closed` → 報告して止まる
2. `blockers` が空でない → 対処できるだけの詳しさで blocker を報告して止まる。その場しのぎで回り込まない
3. `process_review_comment` → review feedback に対応する（次の節）。review の修正を rerun より先にするのは、修正の commit が head SHA を置き換えるから。これから捨てる SHA で check を rerun すれば、CI の時間が無駄になる
4. `diagnose_ci_failure` → 分類してから、直すか rerun する（`references/ci-heuristics.md`）
5. `update_branch` → base branch が先に進んだ。merge して取り込む（下の節）
6. `request_copilot_review` → Copilot に再依頼して見張りを続ける
7. `stop_mergeable` / `stop_draft_review_clean` → terminal の summary を報告して止まる
8. `wait` → もう一度 `--wait`

push、rerun、review の依頼のあとは、新しい snapshot を取ってすぐ手順 1 に戻る。push は仕事の途中で、終わりではない。

`--wait` が変化なしの `timed_out: true` で返ったら、1 行の heartbeat（経過時間と、何を待っているか）を出してまた待つ。更新はまばらにする。報告するのは状態が変わったときで、poll のたびではない。

## review comment

snapshot の `reviews.threads` は、`PENDING` の review に付いた comment をすでに除いている。誰かがまだ送っていない下書きで、対応すれば、書き手が公開していない feedback を表に出してしまう。

feedback の回ごとに、次の順で進める。

1. `reading-unresolved-pr-comments` を呼んで fix plan を得る。各 comment の奥の意図まで読むので、次の回の review で修正が突き返されにくい
2. `fixing-review-comments` を呼び、実装、検証、commit、push、各 thread への返信まで進める。push の前に project の test と linter を走らせ、新しい commit を通常の push で載せる
3. 対応した thread の ID を渡して `resolving-pr-comments` を呼ぶ。必ず ID の一覧を明示し、一括 resolve はしない。未解決の thread をすべて resolve すると、あえて残したものまで閉じてしまう

babysitting は対応した thread を resolve する。`fixing-review-comments` の既定のルール「resolve するのはレビュアーの権利」への、意図した例外だ。ユーザーが頼んだのは収束する loop で、対応済みの thread が開いたままでは terminal condition に届かない。

自分では下せない判断を求める comment は、直さず、返信せず、resolve もしない。product や design の判断、方針への異論、あいまいな依頼がそれに当たる。返信の案を添えてユーザーに示し、止まる。推測で進めると、ユーザーが頼んでいない code と、ユーザーをある立場に縛る返信が残る。

## Copilot review loop

Copilot が review に参加しているなら、指摘が止まるまで loop を回す。

1. Copilot の comment に、ほかの feedback と同じように対応して push する
2. `--request-copilot-review` で review を再依頼する。新しい head SHA には、その SHA の review が要る。repository が review-on-push を有効にしていない限り、Copilot は自動では再 review しない
3. 新しい SHA への Copilot の review（`copilot.reviewed_head_sha`）を待ち、出た指摘に対応する
4. Copilot が head SHA を review し、未解決の comment がなくなるまで繰り返す

snapshot が再依頼を求めるのは、Copilot がすでに参加しているときだけ。いま依頼中か、1 回以上 review したことがある場合だ。Copilot が関わったことのない PR に、Copilot を足さない。

Copilot の review は 1 回に数分かかるので、ほかに変化のない `review_pending: true` は普通だ。待ち続ける。guard は 3 つあり、どれも黙って飲み込まずに表に出す。

- Copilot は、dismiss されたものも含め、すでに出した comment を繰り返す。ある回の feedback がこの branch で対応済みのものだけなら、loop は収束したとみなす。そう伝えて再依頼をやめる
- 5 回（`copilot.rounds_cap`）を過ぎたら、止まって報告する。収束しない loop はユーザーが知るべき情報で、回し続けるものではない
- `copilot_review_stalled` は、依頼から 15 分（`copilot.stall_after_seconds`）たっても review されていないことを表す。届かない依頼は何も変えないので、watcher には検知できる変化がない。repository で Copilot code review が有効か、quota が残っているかを確かめる

repository で Copilot code review が使えず `--request-copilot-review` が失敗したら、1 回だけそう伝え、Copilot loop なしで babysitting を続ける。

## comment の attribution

comment はユーザー自身の token で投稿され、GitHub ではユーザーのものとして表示される。だから、すべて `[from Claude Code]` で始める。印がなければ、レビュアーは agent の返信をユーザー本人の約束として読む。reply と review のスクリプトは、この印を先頭に付ける。素の `gh pr comment` では自分で付ける。

## merge conflict と古くなった branch

`update_branch`（`BEHIND`）は安全に対応できる。base branch を head branch に merge して push する。履歴は書き換わらない。

```bash
git fetch origin && git merge "origin/<base_ref>" && git push
```

本物の conflict（`merge_conflict`）は blocker だ。他人の conflict を解くのは 2 つの意図のどちらかを選ぶことで、間違えれば作業を黙って巻き戻す。conflict しているファイルを報告して止まる。

## git の安全

- PR の head branch だけで作業する
- 新しい commit を足す。babysitting の間は amend も rebase もしない。review 中のものに `formatting-commit` が定めるルールだ。force-push すると、既存の review comment が行から外れ、レビュアーが feedback の反映を確かめる回ごとの diff が消える
- message の形式は `formatting-commit` に従う。修正 1 回につき commit 1 つで、その回に直したものだけを入れる
- 通常の `git push` で push する。reject されたら、ほかの誰かが push している。force せず、fetch して snapshot を取り直し、考え直す

loop のほかの部分がどれだけ自律的でも、次は範囲外だ：PR の merge、close と reopen、draft と ready-for-review の切り替え。どれも作業が終わったという宣言で、宣言できるのはユーザーだけだ。terminal state で止まって報告する。

## 報告

監視中は、状態の変化ごとに 1 行。ある SHA で CI が初めて green になったら、1 回だけそう伝える。poll のたびに繰り返すと signal が埋もれる。

最終 summary（いつもどおり日本語で）：

- 終了理由（terminal state か blocker）
- 最終 SHA と CI 状況
- マージ可能性 / コンフリクト状況
- push した修正（commit ごとに 1 行）
- flaky リトライ回数 / Copilot レビューラウンド数
- 残った未解決項目と、人間の対応が要ること

## reference

- CI の失敗の分類と、直す / rerun する / 止まるの decision tree：`references/ci-heuristics.md`
- snapshot の schema、state file の構成、裏で呼ぶ `gh` コマンド：`references/watcher-output.md`
