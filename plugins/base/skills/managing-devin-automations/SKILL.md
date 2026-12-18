---
name: managing-devin-automations
description: >-
  Devin の automation を v3 API で作成、確認、編集、無効化、削除し、
  それが実行する prompt や Devin skill を書く。
disable-model-invocation: true
argument-hint: "[what to automate, or an automation URL / id]"
allowed-tools:
  - Bash(bash:*)
  - Bash(jq:*)
  - Read
  - Write
---

# Managing Devin Automations

## Request

$ARGUMENTS

## API

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/devin-api.sh" [--all] <METHOD> <path> [body.json]
```

path は organization からの相対で書く。`--all` は一覧の cursor を最後まで追う。
失敗した呼び出しは problem body を出力する。422 なら `errors` がどの field かを名指しする。

| 呼び出し | 用途 |
| - | - |
| `--all GET /automations` | 一覧。絞り込み: `search`, `enabled`, `event_type`, `creator_id`, `metadata.<key>=<value>` |
| `GET /automations/<id>` | automation 1 件。`<id>` は app URL の最後の segment |
| `GET /automations/schemas` | この organization が受け付けるもの。trigger を書く前に読む |
| `GET /automations/templates` | 組み込みの template。用途ごとの trigger と prompt の完全な例 |
| `POST /automations` | 作成 |
| `PATCH /automations/<id>` | 編集、有効化、無効化 |
| `DELETE /automations/<id>` | soft delete |
| `GET /sessions?automation_ids=<id>` | automation の実行履歴。`status` と `acus_consumed` が付く。`tags` でも絞れる |
| `GET /sessions/<id>/messages` | 1 回の実行がしたこと |
| `GET /sessions/<id>/insights` | 終わった実行が ACU をどこで使ったかと、改訂した prompt。`analysis` が空なら `POST …/insights/generate` |
| `/playbooks`, `/playbooks/<id>` | GET, POST, PUT (`title` と `body` が必須), DELETE |

script は `DEVIN_API_KEY` (`cog_` の token) と `DEVIN_ORG_ID` (`org-…`。
app URL の slug とは別物) を読み、無ければ Devin CLI の `~/.config/devin/` を使う。
どちらかが無いと報告されたら、止まってユーザーに設定を頼む。両方とも
Settings > Devin API にある。403 は、その principal に `ViewOrgAutomations` か
`ManageOrgAutomations` が無いという意味だ。

## Steps

1. **ground truth を読む。** `GET /automations/schemas` を 1 回と、依頼にいちばん近い
   既存の automation (`search=` か `metadata.team=`) を読む。下に出てくる field の
   疑問はすべて schemas が答える。近い automation はチームの慣習を持っている。
   名前の prefix、`run_as`、metadata、limits、concurrency、notifications、
   net policy、prompt の section 構成だ。ユーザーが別の指示をしない限り、新しい
   automation はそれを写す。近い automation の prompt が `!macro` で始まっていたら、
   それは共有の慣習 skill の名前だ。それに従うものを書く前に `/playbooks` 経由で読む。
   event type、その condition の field、写した元の automation (または元が無いこと) を
   言えるようになったら完了。
2. **指示を書く。** prompt、Devin skill、playbook を書く前と編集する前に
   `references/authoring.md` を読む。
3. **body をファイルに組み立てる。** `jq -n` か Write を使い、prompt は改行が
   残るように `--rawfile` で渡す。
4. **無効の状態で作る** (`"enabled": false`)。そのあとユーザーに名前、trigger、
   prompt、limits、返信先を見せる。同意を得たら `PATCH {"enabled": true}` で
   有効にする。有効な automation の編集と削除も同じ同意を待ち、before/after で見せる。
5. **検証する。** GET で取り直して送ったものと比べる。schedule なら `next_run_at` が
   出る。最初の event のあとは、`last_invocation.status` とその実行の session
   (`automation_ids=`) が動いている証拠になる。API に run-now は無い。app のボタンには
   あり、その event は `"_manual": true` を持つ。

## Request body

```json
{
  "name": "Weekday dependency check",
  "enabled": false,
  "run_as": {"type": "organization"},
  "triggers": [{
    "event_type": "schedule:recurring",
    "conditions": {"any": [{"all": [
      {"field": "rrule", "operator": "recurrence",
       "value": "DTSTART;TZID=Asia/Tokyo:19700101T000000\nRRULE:FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR;BYHOUR=9;BYMINUTE=0"}
    ]}]}
  }],
  "actions": [{
    "type": "start_session",
    "prompt": "@owner/repo @skills:dependency-check ...",
    "session": {"tags": ["dependency-check"]}
  }],
  "limits": {
    "max_acu_limit": 10,
    "invocations": {"max_per_window": 5, "window_seconds": 3600}
  }
}
```

`name`, `triggers`, `actions`, `run_as` は必須。field 名からは読み取れないこと:

- **Conditions** は AND group の OR だ: `{"any": [{"all": [...]}]}`。field 名と
  operator は schemas の `sources.<source>.<event>.fields` から取る。`null` は
  すべての event に一致する。ただし Slack の message trigger は、各 group に channel か
  別の絞り込みが必要だ。bot の alert なら典型は `channel` eq、`text` contains、
  `sender_type` eq `bot`、`is_thread_reply` eq `false` で、返信は `attach_thread`。
- **Schedules** は `rrule` の condition を 1 つ取る。素の `RRULE` は UTC で評価される。
  上の `DTSTART;TZID=<zone>:19700101T000000\nRRULE:…` の形は app が書く形で、
  `BYHOUR` と `BYDAY` を現地時間のままにする。周期が 2 つなら trigger も 2 つ。
  1 回きりは `DTSTART:20270115T000000Z\nRRULE:FREQ=DAILY;COUNT=1` で、
  発火後に自分で無効になる。
- **prompt が single source of truth だ。** repository、skill、playbook は prompt の
  中の token で付ける。`@owner/repo`, `@path`, `@skills:name`, `@playbook:id`,
  `!macro`, `${SECRET_NAME}` だ。`session.repos` と `session.playbook_id` は
  そこから導かれる。知らない id は 400 になる。event の payload は prompt の末尾に
  自動で付く。
- **Actions**: `start_session` は多くて 1 つ。`message_session` に
  `"auto_create": true` を付けると、長く生きる session 1 つにすべての event を
  流し込める。`monitor_session` は単独で使う。
- **`run_as`**: `organization` は organization の default service user が必要で、
  個人で接続した MCP server は外れる。`creator` は personal access token が必要で、
  automation がほかのメンバーから見えなくなる。`service_user` は
  `service_user_id` を取る。
- **答えの行き先** は別々の場所が 3 つある。`triggers[].replies`
  (`post_response`, `attach_thread`, `notify_thread`。event ごとに使える動詞は
  `supported_replies` にある) は、発火元の thread に返す。
  `actions[].session.notifications.slack` の `{mode, channel_id}` は、Slack 以外の
  trigger から始まった session に channel を与える。top-level の `notifications` は
  dispatch の成否だけを報告する。
- **Limits**: 外部の event で発火しうるものには、`max_acu_limit` (session ごと) と
  `invocations` を必ず明示する。`concurrency` の
  `{max_concurrent_runs, max_queue_depth}` は代わりに queue に積む。depth を超えた
  event は捨てられる。
- **agent が走る前に絞る。** 安い順に、conditions、次に `llm_check` の
  `{filter_prompt}`、次に `script_check` の `{runtime, source}` (schemas が
  `script_check_available` を報告しているとき)。実行してもたいてい何も見つからない
  schedule は script check に向く。script が poll し、何も無い日は session が
  始まらない。書く前に `references/preflight-script.md` を読む。
- **`session_settings.devin_mode`** は agent の大きさを仕事に合わせる。値は schemas の
  `available_devin_modes` から選ぶ。決まった手順をなぞる sync や集計には `lite`、
  それが必要な調査には `ultra`。`null` は organization の default。
- **`session.tags`** は、automation をまたいだ実行を session 一覧でまとめる。
  チームや仕事の種類などだ。automation 1 つの実行だけなら tag は要らない。
- **Tools**: `tools.mcp_servers` は marketplace の slug を取る。
  `tools.slack_channels` は発火元以外の channel を足す。
  `session_settings.net_policy` は schemas の `default_net_policy` から始まり、
  上位の security profile を狭めることしかできない。誰でも書ける text が流れ込む
  automation には、手順に出てくる host だけを並べた net policy を付ける。
- **`metadata`** は文字列の label を 16 個まで持て、一覧で絞り込める。
  所有者 (`team`, `repo`) を書く場所だ。
- **`webhook:incoming` trigger** (automation ごとに 1 つ) は、secret を create の
  response で 1 回だけ返す。transcript に出さないこと。response を `chmod 600` の
  ファイルに redirect し、表示は `jq 'del(.triggers[].webhook.secret)'` で行い、
  ファイルの場所をユーザーに伝える。

## 編集

PATCH の merge のしかたは schemas の `update_semantics` で決まる。`merge_patch` では、
送った group の中で省いた member は値を保ち、`null` は消す。`replace_groups` では、
送った group が保存済みの group を置き換える。list はどちらでも丸ごと置き換わる。
だから、現在の状態から組み立てた group を丸ごと送る:

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/devin-api.sh" GET "/automations/${id}" > current.json
jq --rawfile p prompt.md \
  '{actions: (.actions | map(if .type == "start_session" then .prompt = $p else . end))}' \
  current.json > patch.json
bash "${CLAUDE_SKILL_DIR}/scripts/devin-api.sh" PATCH "/automations/${id}" patch.json
```

`llm_check` と `script_check` は `null` を拒否する。止めるときは group の中で
`{"enabled": false}` にする。`triggers` を置き換えても webhook の secret は残る。
webhook trigger を消して足し直すと新しい secret が発行される。

## Playbook と knowledge

どちらも Devin skill に統合されつつあるので、新しい指示は skill に書く
(`references/authoring.md`)。schemas の `skills_serve_playbooks` が、その account が
移行のどちら側にいるかを示す。true なら、Playbooks API は各 playbook が変わった先の
skill を読み書きし、`!macro` と `@playbook:id` も引き続き解決される。Devin skill
そのものに API は無い。repository の中のファイルか、Customize page の項目だ。
