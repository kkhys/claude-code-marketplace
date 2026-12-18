# Watcher Output Reference

`pr-watch.sh` の JSON からは読み取れない意味と、裏で呼んでいる `gh` をまとめる。snapshot の field 名は読めば分かる。値を生んだルールを知りたいときに読む。

## 導出済みの判定

`terminal`：

| 値 | 意味 |
|---|---|
| `null` | 見張りを続ける |
| `"mergeable"` | ready-for-review の PR が merge の前提条件をすべて満たした |
| `"draft_review_clean"` | draft の PR が green で、未解決の thread がない |
| `"merged"` / `"closed"` | PR が review の cycle を離れた |

`"mergeable"` の条件は、`mergeable == MERGEABLE` で、かつ `merge_state_status` が `CLEAN`、`UNSTABLE`、`BLOCKED`、`HAS_HOOKS` のどれか。`BLOCKED` を受け入れるのは、CI が green で開いた thread がなければ、残るのは人間の approval だから。

`blockers` はどれもユーザーが要る：`merge_conflict`、`retry_budget_exhausted`、`copilot_round_cap`、`copilot_review_stalled`。

`actions` は loop が検討する順に並ぶ：`stop_pr_merged`、`stop_pr_closed`、`process_review_comment`、`diagnose_ci_failure`、`retry_failed_checks`、`resolve_merge_conflict`、`update_branch`、`request_copilot_review`、`stop_mergeable`、`stop_draft_review_clean`、`wait`。

## 知っておく価値のある field の意味

- check の bucket：`COMPLETED` でない `CheckRun` は `pending`。`SUCCESS` と `NEUTRAL` は `pass`。`SKIPPED` は `skipped`。それ以外はすべて `fail` で、`CANCELLED`、`TIMED_OUT`、`ACTION_REQUIRED` も含む。だから `ci.is_green` は「失敗したものがなく、まだ走っているものもない」を意味する
- `ci.pending_checks` は名前だけを持つ。通った check はどこにも載らない。失敗は `ci.failed_checks` と `--failed-logs` で見る
- `reviews.threads` は `PENDING` の review に属する comment を除き、comment がすべて pending の thread は落とす。pending の review は、送っていない下書きだ
- `reviews.submitted` は、最終 summary のために、レビュアーごとの最新の判定だけを残す。loop が使うのは `pr.review_decision` と `copilot.*`
- `copilot.participant` は、Copilot がいま依頼中か、1 回以上 review したことがあれば true。loop は、Copilot が関わったことのない PR に Copilot を引き込まない。数えるのは review bot だけで、`copilot-swe-agent[bot]` は数えない
- `copilot.request_age_seconds` は、出した依頼が答えられないまま過ぎた時間。pending の依頼がないときと、state file がこの field より古いときは null。stall の blocker は、誤報を出すより fail open する
- `local.*` は、スクリプトを実行した working copy の状態。`--pr <url>` で別の repository の PR を見張っているなら、違う checkout の話になる
- `new_thread_ids` は、直前の poll だけでなく、この state file にあるそれまでのすべての poll と比べた結果

## state file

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

予算を使う action は、実行と同じ手順で counter を書く。だから、中断された session が予算を黙って reset することはない。`--reset-state` はこのファイルを消す。`--state-file` は、並行する watcher が 1 つのファイルを共有しないようにする。

## 裏にある gh の呼び出し

poll ごとに GraphQL query 1 つで、PR の metadata、review thread、提出済みの review、依頼中のレビュアー、head commit の `statusCheckRollup` を取る。`mergeable` が `UNKNOWN` で返ったら 3 回まで取り直す。GitHub は mergeability を、最初に読まれてから遅れて計算するからだ。

REST は action にだけ使う。

| 目的 | 呼び出し |
|---|---|
| run の失敗した job | `gh api repos/{o}/{r}/actions/runs/{run_id}/jobs` |
| job 1 つの log（plain text） | `gh api repos/{o}/{r}/actions/jobs/{job_id}/logs` |
| 失敗した job だけ rerun | `gh run rerun {run_id} --failed` |
| Copilot review の依頼 | `gh pr edit {n} --add-reviewer "@copilot"` |

`gh pr edit --add-reviewer` は、新しいレビュアーを足すだけでなく、既存のレビュアーへの再依頼もする。CLI から Copilot loop を回せるのはこのためだ。`gh` 2.88.0 以上が要る。スクリプトが確かめ、足りなければ分かりやすい message で失敗する。

## exit code

| Code | 意味 |
|---|---|
| 0 | 成功 |
| 1 | 依存がない、PR を解決できない、`gh` が古すぎる |
| 2 | 引数が不正 |
| 3 | 予算切れ（rerun の予算か Copilot の回数上限） |
| 4 | Copilot review の依頼を GitHub が拒否した |

exit 3 と 4 は想定された結果で、crash ではない。blocker として報告する。

## test

`scripts/test-pr-watch.sh` は fixture を相手に offline で走り、次を検証する：terminal のルール、check の bucket 分け、pending review の除外、Copilot loop とその bot の識別、変化の検知、予算の永続化、version gate。`snapshot.jq` か `pr-watch.sh` を触ったら走らせる。

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/test-pr-watch.sh"
```
