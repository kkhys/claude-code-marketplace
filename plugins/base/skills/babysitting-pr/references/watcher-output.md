# Watcher Output Reference

`pr-watch.sh` の JSON そのものからは見えない意味と、その下で呼んでいる `gh` を
まとめる。snapshot の field 名は読めば分かる。ここは、その値を生んだルールを
知りたいときに読む。

## 導出済みの判定

`terminal`:

| 値 | 意味 |
|---|---|
| `null` | 見張りを続ける |
| `"mergeable"` | ready-for-review の PR が merge の前提条件をすべて満たした |
| `"draft_review_clean"` | draft の PR が green で、未解決の thread が無い |
| `"merged"` / `"closed"` | PR が review の cycle を離れた |

`"mergeable"` には、`mergeable == MERGEABLE` と、`merge_state_status` が `CLEAN`、
`UNSTABLE`、`BLOCKED`、`HAS_HOOKS` のどれかであることが要る。`BLOCKED` を
受け入れるのは、CI が green で開いた thread が無ければ、残っているのは人間の
approval だからだ。

`blockers` はどれもユーザーが必要だ: `merge_conflict`, `retry_budget_exhausted`,
`copilot_round_cap`, `copilot_review_stalled`。

`actions` は loop が検討する順に並ぶ: `stop_pr_merged`,
`stop_pr_closed`, `process_review_comment`, `diagnose_ci_failure`,
`retry_failed_checks`, `resolve_merge_conflict`, `update_branch`,
`request_copilot_review`, `stop_mergeable`, `stop_draft_review_clean`, `wait`。

## 知っておく価値のある field の意味

- check の bucket: `COMPLETED` でない `CheckRun` は `pending`。`SUCCESS` と
  `NEUTRAL` は `pass`。`SKIPPED` は `skipped`。それ以外はすべて `fail` で、
  `CANCELLED`、`TIMED_OUT`、`ACTION_REQUIRED` も含む。だから `ci.is_green` は
  「失敗したものが無く、まだ走っているものも無い」という意味になる。
- `ci.pending_checks` は名前だけを持ち、通った check はどこにも載らない。
  失敗しているものは `ci.failed_checks` と `--failed-logs` で見る。
- `reviews.threads` は `PENDING` の review に属する comment を除き、comment が
  すべて pending の thread は落とす。pending の review は送っていない下書きだ。
- `reviews.submitted` は、最終 summary のために、reviewer ごとの最新の判定だけを
  残す。loop は代わりに `pr.review_decision` と `copilot.*` を使う。
- `copilot.participant` は、Copilot がいま依頼中か、少なくとも 1 回 review した
  ことがあるときに true になる。loop は、Copilot が関わったことのない PR に
  Copilot を引き込まない。数えるのは review bot だけで、
  `copilot-swe-agent[bot]` は数えない。
- `copilot.request_age_seconds` は、出したままの依頼が答えられていない時間だ。
  pending のものが無いときと、state file がこの field より古いときは null になる。
  stall の blocker は、誤報を出すより fail open する。
- `local.*` は、script を実行した working copy のことを述べる。`--pr <url>` で
  別の repository の PR を見張っているときは、違う checkout の話になる。
- `new_thread_ids` は、直前の poll だけでなく、この state file にあるそれまでの
  すべての poll と比べたものだ。

## State file

`${TMPDIR:-/tmp}/claude-babysit-pr/<owner>-<repo>-<pr>.json`

```jsonc
{
  "pr": 76,
  "fingerprint": { /* last observed; compared to produce `changed` */ },
  "known_thread_ids": ["PRRT_..."],    // union across polls
  "retries": { "<head-sha>": 1 },      // rerun cycles, per SHA
  "copilot_rounds": 2,                 // review requests, per PR
  "copilot_requested_at": 1785899000,  // epoch of the last request; drives the stall blocker
  "updated_at": "2026-08-04T02:11:09Z"
}
```

予算を使う action はどれも、動くのと同じ step で counter を書く。だから、中断された
session が予算を黙って reset することはない。`--reset-state` はこのファイルを消す。
`--state-file` は、並行する watcher が 1 つのファイルを共有しないようにする。

## 裏にある gh の呼び出し

poll ごとに GraphQL query 1 つで、PR の metadata、review thread、提出済みの review、
依頼中の reviewer、head commit の `statusCheckRollup` を取る。`mergeable` が
`UNKNOWN` で返ったら 3 回まで取り直す。GitHub は mergeability を最初の読み取りで
遅延して計算するからだ。

REST は action にだけ使う:

| 目的 | 呼び出し |
|---|---|
| run の失敗した job | `gh api repos/{o}/{r}/actions/runs/{run_id}/jobs` |
| job 1 つの log (plain text) | `gh api repos/{o}/{r}/actions/jobs/{job_id}/logs` |
| 失敗した job だけ rerun | `gh run rerun {run_id} --failed` |
| Copilot review の依頼 | `gh pr edit {n} --add-reviewer "@copilot"` |

`gh pr edit --add-reviewer` は、新しい reviewer を足すだけでなく、既存の reviewer への
再依頼もする。CLI から Copilot loop を回せるのはこのためだ。`gh` 2.88.0 以上が
必要で、script が確かめ、足りなければ分かりやすい message で失敗する。

## Exit code

| Code | 意味 |
|---|---|
| 0 | 成功 |
| 1 | 依存が無い、PR を解決できない、`gh` が古すぎる |
| 2 | 引数が不正 |
| 3 | 予算切れ (rerun の予算か Copilot の round 上限) |
| 4 | Copilot review の依頼を GitHub が拒否した |

exit 3 と 4 は想定された結果で、crash ではない。blocker として報告する。

## Tests

`scripts/test-pr-watch.sh` は fixture を相手に offline で走り、terminal のルール、
check の bucket 分け、pending review の除外、Copilot loop とその bot の識別、
変化の検知、予算の永続化、version gate を検証する。`snapshot.jq` か
`pr-watch.sh` を触ったら走らせる:

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/test-pr-watch.sh"
```
