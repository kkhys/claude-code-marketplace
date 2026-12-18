---
name: babysitting-pr
description: >-
  PR が本当に merge できる状態になるまで見張る。CI、review thread、merge state を
  long-poll し、CI の失敗と review comment を自分で直し、Copilot review を
  指摘が止まるまで再依頼する。
when_to_use: >-
  PR を 1 回確認するのではなく見張り続けてほしいとき。「PR 監視して」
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

1 つの PR を、途中で手を離さずに終わりの状態まで運ぶ。静かな snapshot が 1 つ
取れても何の意味もない。check は queue に入り、Copilot の review は push の数分後に
届き、mergeability は遅延して計算される。下の terminal condition が実際に
満たされたときだけ、仕事は終わる。

## PR Context

!`gh pr view --json number,title,url,state,isDraft,mergeStateStatus 2>/dev/null || echo "No open PR found for the current branch"`

## 「done」の意味

babysitting を始めた時点の PR の draft 状態が、目標を決める:

| 開始時 | Terminal condition |
|---|---|
| Ready for review | CI が green、merge conflict なし、未解決の review thread なし、Copilot loop が閉じている、`mergeable` が `MERGEABLE` |
| Draft | CI が green、未解決の review thread なし、Copilot loop が閉じている |

reviewer の approval は、あえて条件にしていない。green で conflict が無く review も
片づいているのに、必須の approval で `BLOCKED` になっている PR は、人間にしか
動かせないところまで来ている。ready と報告して止まる。いつまでも poll しない。

次のときも止まる:

- PR が merge または close された。terminal state をすぐ報告する。
- ユーザーが必要な blocker がある。merge conflict、rerun の予算切れ、Copilot の
  round 上限、product や design の判断が要る review feedback、`gh` の認証や push の
  失敗、worktree にある無関係な未 commit の変更。

それ以外はすべて途中の状態だ。push も、rerun も、green になった CI もそうだ。
snapshot がたまたま落ち着いて見えたからといって、最終 summary を出してはならない。

## Watcher

`pr-watch.sh` は PR の状態を 1 つの JSON snapshot にまとめ、`terminal` の判定、
`blockers` の一覧、`actions` の一覧を付ける。生の field から mergeability を
導き直さず、この導出済みの field を信頼する。上の terminal のルールを実装しており、
`scripts/test-pr-watch.sh` で検証されている。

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

現在の branch 以外の PR を対象にするときは `--pr <number|url>` を付ける。

`--wait` は 30 秒ごとに poll し、状態の fingerprint が変わるとすぐ返る。変化が
無ければ 7 分後に `timed_out: true` で返る。**Bash tool の `timeout` を `450000` に
して呼ぶこと。** default の 2 分の timeout では long-poll が殺され、待つたびに
呼び出しが無駄になる。long-poll があるから、1 時間の監視が 100 回ではなく
数回の tool 呼び出しで済む。

rerun と Copilot round の counter は state file に残るので、予算は呼び出しを
またいで保たれる。ユーザーがやり直したいときは `--reset-state` で消す。

snapshot の schema と、その裏にある生の `gh` コマンドは
`references/watcher-output.md` にある。下の loop に出てこない field が必要に
なったら読む。

## Preflight

1. `--once` で snapshot を取る。ユーザーが PR の番号か URL を指定したなら
   `--pr $ARGUMENTS` を付ける。引数が無ければ、現在の branch から PR を推定する。
   `pr.state` が `OPEN` でなければ、報告して止まる。
2. `pr.is_draft` を控える。これが session 全体の目標を決める。
3. `local.dirty` が true なら `git status` を調べる。無関係な未 commit の変更が
   あると編集は安全でない。止まって尋ねる。この skill のどの手順も、誰かの
   作業中の変更を捨ててはならない。
4. `local.on_head_branch` が false なら、PR の head branch を checkout する。
   修正はすべて review 中の branch に載せる。

## Loop

各 iteration は 1 つの snapshot をもとに動き、多くて 1 つのことをして、新しい
snapshot を取る。順序に意味があるので、上から順にたどる:

1. `stop_pr_merged` / `stop_pr_closed` → 報告して止まる。
2. `blockers` が空でない → 動けるだけの詳しさで blocker を報告して止まる。
   その場しのぎで回り込まない。
3. `process_review_comment` → review feedback に対応する (次の節)。review の修正を
   rerun より先にするのは、修正の commit が head SHA を置き換えるからだ。これから
   捨てる SHA で check を rerun すると、CI の時間を無駄にする。
4. `diagnose_ci_failure` → 分類してから、直すか rerun する
   (`references/ci-heuristics.md` を見る)。
5. `update_branch` → base branch が先に進んだ。merge して取り込む (下を見る)。
6. `request_copilot_review` → Copilot に再依頼して見張りを続ける。
7. `stop_mergeable` / `stop_draft_review_clean` → terminal の summary を報告して
   止まる。
8. `wait` → もう一度 `--wait`。

push、rerun、review の依頼のあとは、新しい snapshot を取ってすぐ step 1 に戻る。
push は仕事の途中であって、終わりではない。

`--wait` が変化なしの `timed_out: true` で返ったら、1 行の heartbeat (経過時間と、
何を待っているか) を出してまた待つ。更新はまばらに保つ。報告するのは状態の
*変化* であって、poll のたびではない。

## Review comment

snapshot の `reviews.threads` は、`PENDING` の review に付いた comment をすでに
除いている。それは誰かのまだ送っていない下書きで、それに対応すると、書き手が
公開していない feedback を表に出してしまう。

feedback の round ごとに:

1. `reading-unresolved-pr-comments` を invoke して修正計画を得る。各 comment の
   奥にある意図を読むので、次の review round で修正が突き返されにくくなる。
2. `fixing-review-comments` を invoke して、実装、検証、commit、push、各 thread への
   返信を行う。push の前に project の test と linter を走らせ、新しい commit を
   普通の push で載せる。
3. 対応した thread の ID を渡して `resolving-pr-comments` を invoke する。必ず
   明示した一覧で行い、一括 resolve はしない。未解決の thread をすべて resolve すると、
   あえて残したものまで閉じてしまう。

babysitting は対応した thread を resolve する。これは `fixing-review-comments` の
default のルール「resolve するのは reviewer の権利」に対する、意図した例外だ。
ユーザーが頼んだのは収束する loop で、対応済みの thread が開いたままだと
terminal condition に永遠に届かない。

comment が自分では下せない判断を求めているときは、その thread を直さず、返信せず、
resolve もしない。product や design の判断、方針への異論、あいまいな依頼がそうだ。
返信の案を添えて表に出し、止まる。ここで推測すると、ユーザーが頼んでいない
コードと、ユーザーをある立場に縛る返信ができてしまう。

## Copilot review loop

Copilot が review に参加しているときは、指摘が止まるまで loop を回し続ける:

1. Copilot の comment にほかの feedback と同じように対応し、push する。
2. review を再依頼する: `--request-copilot-review`。新しい head SHA には、その SHA の
   review が要る。repository が review-on-push を有効にしていない限り、Copilot は
   自動では再 review しない。
3. 新しい SHA に対する Copilot の review (`copilot.reviewed_head_sha`) を待ち、
   見つかったものに対応する。
4. Copilot が head SHA を review して未解決の comment が無くなるまで繰り返す。

snapshot が再依頼を求めるのは、Copilot がすでに参加しているときだけだ。いま依頼中か、
少なくとも 1 回 review したことがある場合である。Copilot が関わったことのない PR に
Copilot を足してはならない。

Copilot は 1 round に数分かかるので、ほかに変化が無い `review_pending: true` は
普通だ。待ち続ける。guard は 3 つあり、どれも黙って飲み込まずに表に出す:

- Copilot は、dismiss されたものも含めて、すでに出した comment を繰り返す。
  ある round の feedback が、この branch ですでに対応したものだけなら、loop は
  収束したとみなし、そう伝えて再依頼をやめる。
- 5 round (`copilot.rounds_cap`) を過ぎたら、止まって報告する。収束しない loop は
  ユーザーが知るべき情報であって、回し続けるものではない。
- `copilot_review_stalled` は、依頼が 15 分 (`copilot.stall_after_seconds`) たっても
  review されていないという意味だ。届かない依頼は何も変えないので、watcher が
  検知できるものが無い。その repository で Copilot code review が有効か、quota が
  残っているかを確かめる。

repository で Copilot code review が使えないために `--request-copilot-review` が
失敗したら、1 回だけそう記し、Copilot loop なしで babysitting を続ける。

## Comment の attribution

comment はユーザー自身の token で投稿されるので、GitHub ではユーザーのものとして
表示される。だからすべて `[from Claude Code]` で始める。そうしないと reviewer は、
agent の返信をユーザー本人の約束として読む。reply と review の script はこれを
先頭に付ける。素の `gh pr comment` を使うときは自分で付ける。

## Merge conflict と古くなった branch

`update_branch` (`BEHIND`) は安全に対応できる。base branch を head branch に
merge して push する。履歴は書き換わらない。

```bash
git fetch origin && git merge "origin/<base_ref>" && git push
```

本物の conflict (`merge_conflict`) は blocker だ。他人の conflict を解くことは
2 つの意図のどちらかを選ぶことで、間違えると作業を黙って巻き戻す。conflict して
いるファイルを報告して止まる。

## Git の安全

- PR の head branch だけで作業する。
- 新しい commit を足す。babysitting の間は amend も rebase もしない。review 中の
  ものについて `formatting-commit` が定めているルールだ。force-push をすると、
  既存の review comment が行から外れ、reviewer が feedback の反映を確かめるための
  round ごとの diff が消える。
- message の形式は `formatting-commit` に従う。修正の round ごとに commit 1 つで、
  その round で直したものだけを含める。
- 普通の `git push` で push する。reject されたら、ほかの誰かが push している。
  force せず、fetch して snapshot を取り直し、考え直す。

loop のほかの部分がどれだけ自律的でも、次は範囲外だ。PR の merge、close と reopen、
draft と ready-for-review の切り替え。これらは作業が終わったという宣言で、
それができるのはユーザーだけだ。terminal state で止まって報告する。

## 報告

監視中は、状態の変化ごとに 1 行。ある SHA で CI が初めて green になったら、
1 回だけそう言う。poll のたびに繰り返すと signal が埋もれる。

最終 summary (いつもどおり日本語で):

- 終了理由 (terminal state or blocker)
- 最終 SHA と CI 状況
- マージ可能性 / コンフリクト状況
- push した修正 (commit ごとに 1 行)
- flaky リトライ回数 / Copilot レビューラウンド数
- 残っている未解決項目、および人間の対応が必要なこと

## References

- CI の失敗の分類と、直す / rerun する / 止まるの decision tree:
  `references/ci-heuristics.md`
- snapshot の schema、state file の構成、裏にある `gh` コマンド:
  `references/watcher-output.md`
