# Watcher Output Reference

`pr-watch.sh` の JSON からは読み取れない意味と、裏で呼んでいる `gh` をまとめる。snapshot の field 名は読めば分かる。値を生んだルールを知りたいときに読む。

## 導出済みの判定

`terminal` は見張りの終わり：

| 値 | 意味 |
|---|---|
| `null` | 見張りを続ける |
| `"merged"` / `"closed"` | PR が review の cycle を離れた |

`ready` は通過点で、見張りは終わらない：

| 値 | 意味 |
|---|---|
| `null` | まだ何かが残っている |
| `"mergeable"` | ready-for-review の PR が merge の前提条件をすべて満たした |
| `"draft_review_clean"` | draft の PR が green で、未解決の thread がない |

`"mergeable"` の条件は、`mergeable == MERGEABLE` で、かつ `merge_state_status` が `CLEAN`、`UNSTABLE`、`BLOCKED`、`HAS_HOOKS` のどれか。`BLOCKED` を受け入れるのは、CI が green で開いた thread がなければ、残るのは人間の approval だから。

`ready` は、head に check が載っているか（`checks_settled`）、check のない head を知ってから 120 秒たつまで `null` のままだ。check は push の数秒後に登録され、それまでの head は check が 1 つもない commit と見分けがつかない。

`blockers` はどれもユーザーが要る：`merge_conflict`、`retry_budget_exhausted`、`copilot_round_cap`、`copilot_review_stalled`。

`actions` は loop が検討する順に並ぶ：`stop_pr_merged`、`stop_pr_closed`、`process_review_comment`、`diagnose_ci_failure`、`retry_failed_checks`、`resolve_merge_conflict`、`update_branch`、`request_copilot_review`、`report_ready`、`wait`。`report_ready` は `ready` に着くたびに 1 回だけ出る。報告した SHA を state file が覚えていて、`ready` を離れると忘れる。

## 知っておく価値のある field の意味

- check の bucket：`COMPLETED` でない `CheckRun` は `pending`。`SUCCESS` と `NEUTRAL` は `pass`。`SKIPPED` は `skipped`。それ以外はすべて `fail` で、`CANCELLED`、`TIMED_OUT`、`ACTION_REQUIRED` も含む。だから `ci.is_green` は「失敗したものがなく、まだ走っているものもない」を意味する
- `ci.pending_checks` は名前だけを持つ。通った check はどこにも載らない。失敗は `ci.failed_checks` と `--failed-logs` で見る
- `reviews.threads` は `PENDING` の review に属する comment を除き、comment がすべて pending の thread は落とす。pending の review は、送っていない下書きだ
- comment の `trusted` は、書いた人に書き込み権限があるか、名前を挙げた review bot（Copilot）のとき true。`OWNER` 以外の人の権限は `association` では決まらない（`MEMBER` と `COLLABORATOR` には読むだけの人もいる）ので、REST で読んだ権限が `admin` か `write` のときだけ true にする。自分に push の権限がない repository では他人の権限を読めないので、`OWNER` と Copilot 以外は false になり、理由が stderr に出る。thread の `replied` は、comment が 2 つ以上あり、最後の comment が `trusted` な人か自分（`own`）の返信で、`[from Claude Code]` か、返信の種類（`fixed`、`no change`、`deferred`、`question`）の Claude Code のバッジ（`(aside)` の行があればその次の行）で始まるとき true。thread を開いた comment は、同じバッジで始まっていても指摘で、返信ではない。`reply_kind` はその返信の種類（古い marker の返信は `marker`）で、resolve してよいのは `fixed`、`no_change`、`marker` だけ。名前の一覧は `scripts/lib/unresolved-threads.jq` にある
- `reviews.submitted` は、最終 summary のために、レビュアーごとの最新の判定だけを残す。loop が使うのは `pr.review_decision` と `copilot.*`
- `copilot.participant` は、Copilot がいま依頼中か、1 回以上 review したことがあれば true。loop は、Copilot が関わったことのない PR に Copilot を引き込まない。数えるのは review bot だけで、`copilot-swe-agent[bot]` も、bot に似た名前の user も数えない。review、依頼、`copilot.unresolved_thread_count` のどれも、名前と account の種類の両方で見分ける
- `copilot.request_blocked_by` は、いま Copilot に依頼してはいけない理由（`pending`、`reviewed`、`cap`）。依頼してよければ null。`actions` の `request_copilot_review` と `--request-copilot-review` の両方がこれを読む
- `copilot.request_age_seconds` は、出した依頼が答えられないまま過ぎた時間。pending の依頼がないときと、state file がこの field より古いときは null。stall の blocker は、誤報を出すより fail open する
- `local.*` は、スクリプトを実行した working copy の状態。`--pr <url>` で別の repository の PR を見張っているなら、違う checkout の話になる
- `new_thread_ids` は、直前の poll だけでなく、この state file にあるそれまでのすべての poll と比べた結果

## state file

`${XDG_STATE_HOME:-~/.local/state}/base-mode/babysit/<owner>-<repo>-<pr>.json`

```jsonc
{
  "pr": 76,
  "fingerprint": { /* last observed; compared to produce `changed` */ },
  "known_thread_ids": ["PRRT_..."],    // union across polls
  "retries": { "<head-sha>": 1 },      // rerun cycles, per SHA
  "copilot_rounds": 2,                 // review requests, per PR
  "copilot_requested_at": 1785899000,  // epoch of the last request; drives the stall blocker
  "ready_sha": "<head-sha>",           // SHA `report_ready` was emitted for; null while not ready
  "head_seen": { "sha": "<head-sha>", "at": 1785899000 },  // when this head was first seen
  "updated_at": "2026-08-04T02:11:09Z"
}
```

予算を使う action は、実行と同じ手順で counter を書く。だから、中断された session が予算を黙って reset することはない。`--reset-state` はこのファイルを消す。`--state-file` は、並行する watcher が 1 つのファイルを共有しないようにする。

## 裏にある gh の呼び出し

`--wait` は `gh event subscription create` で PR の subscription を 1 つ作り、`gh event listen --subscription <id> --timeout 300` で眠る。順番は、listener を起動する、stderr に attach の合図（`Listening for events.`）が出るのを待つ、snapshot を読む、listener が抜けるのを待つ、の繰り返しだ。attach より前の変化は event にならないので、読むのは必ず attach のあとにする。exit 0（event）と 8（timeout）はどちらも「読み直す」の合図で、それ以外の exit、2.105.0 より古い gh、subscription を作れない（権限がない、github.com 以外）ときは、その回から `--interval` ごとの poll になる。subscription は 24 時間で切れるので、残り 10 分を切ったら作り直し、終了時（TERM と INT を含む）に `gh event subscription delete` で消す。PR の会話欄の comment は event を送らない。5 分の timeout がそれを拾う。 merge は見張りを終わらせるので、`merged` は 2 回続けて読めたときだけ返す。snapshot の読み取りに失敗しても見張りは続き、次に起きたときに読み直す。3 回続けて失敗すると exit 1 で終わる。

snapshot を読むたびに GraphQL query 1 つで、PR の metadata、review thread、提出済みの review、依頼中のレビュアー、head commit の `statusCheckRollup` を取る。`mergeable` が `UNKNOWN` で返ったら 3 回まで取り直す。GitHub は mergeability を、最初に読まれてから遅れて計算するからだ。check、review、thread、thread の comment が 1 ページに収まらないと、続きのページを最後まで読む。続きを読めなければ、読めた分だけで判定せず、その回の読み取りを失敗にする。

REST は、thread を書いた人の権限と、action に使う。

| 目的 | 呼び出し |
|---|---|
| 未解決の thread に書いた `MEMBER` と `COLLABORATOR` の権限 | `gh api repos/{o}/{r}/collaborators/{login}/permission` |
| run の失敗した job | `gh api repos/{o}/{r}/actions/runs/{run_id}/jobs` |
| job 1 つの log（plain text） | `gh api repos/{o}/{r}/actions/jobs/{job_id}/logs` |
| 失敗した job だけ rerun | `gh run rerun {run_id} --failed` |
| Copilot review の依頼 | `gh pr edit {n} --add-reviewer "@copilot"`。`--copilot-effort <level>` を付けたときは `gh api --method POST repos/{o}/{r}/pulls/{n}/copilot-code-review -f review_effort=<level>` で、拒否されたら前者に戻る |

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
