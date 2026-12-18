---
name: managing-devin-automations
description: >-
  Devin の automation を v3 API で作成、確認、編集、無効化、削除し、
  automation が実行する prompt や Devin skill を書く。
disable-model-invocation: true
argument-hint: "[what to automate, or an automation URL / id]"
allowed-tools:
  - Bash(bash:*)
  - Bash(jq:*)
  - Read
  - Write
---

# Managing Devin Automations

Devin の automation を v3 API で扱い、automation が実行する prompt や Devin skill を書く。

## 依頼

$ARGUMENTS

## API

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/devin-api.sh" [--all] <METHOD> <path> [body.json]
```

path は organization からの相対で書く。`--all` は一覧の cursor を最後まで追う。呼び出しが失敗すると problem body が出る。422 なら `errors` が問題の field を名指しする。

| 呼び出し | 用途 |
| - | - |
| `--all GET /automations` | 一覧。絞り込み：`search`, `enabled`, `event_type`, `creator_id`, `metadata.<key>=<value>` |
| `GET /automations/<id>` | automation 1 件。`<id>` は app URL の最後の segment |
| `GET /automations/schemas` | この organization が受け付けるもの。trigger を書く前に読む |
| `GET /automations/templates` | 組み込みの template。用途ごとの、trigger と prompt の完全な例 |
| `POST /automations` | 作成 |
| `PATCH /automations/<id>` | 編集、有効化、無効化 |
| `DELETE /automations/<id>` | soft delete |
| `GET /sessions?automation_ids=<id>` | automation の実行履歴。`status` と `acus_consumed` が付く。`tags` でも絞れる |
| `GET /sessions/<id>/messages` | 1 回の実行がしたこと |
| `GET /sessions/<id>/insights` | 終わった実行が ACU を使った先と、改訂した prompt。`analysis` が空なら `POST …/insights/generate` |
| `/playbooks`, `/playbooks/<id>` | GET, POST, PUT（`title` と `body` が必須）, DELETE |

スクリプトは `DEVIN_API_KEY`（`cog_` の token）と `DEVIN_ORG_ID`（`org-…`。app URL の slug とは別物）を読み、無ければ Devin CLI の `~/.config/devin/` を使う。どちらかが無いと出たら、止まってユーザーに設定を頼む。どちらも Settings > Devin API にある。403 は、その principal に `ViewOrgAutomations` か `ManageOrgAutomations` が無いことを表す。

## 手順

1. **ground truth を読む。** `GET /automations/schemas` を 1 回読み、依頼に最も近い既存の automation（`search=` か `metadata.team=`）も読む。下に出てくる field の疑問には、すべて schemas が答える。近い automation はチームの慣習を持つ：名前の prefix、`run_as`、metadata、limits、concurrency、notifications、net policy、prompt の section 構成。ユーザーの指示がないかぎり、新しい automation はそれを写す。近い automation の prompt が `!macro` で始まるなら、それは共有の慣習 skill の名前だ。従うものを書く前に `/playbooks` 経由で読む。event type、その condition の field、写した元の automation（または元が無いこと）を言えたら完了。
2. **指示を書く。** prompt、Devin skill、playbook を書く前と編集する前に `references/authoring.md` を読む。
3. **body をファイルに組み立てる。** `jq -n` か Write を使う。prompt は改行が残るよう `--rawfile` で渡す。
4. **無効の状態で作る**（`"enabled": false`）。そのうえで、ユーザーに名前、trigger、prompt、limits、返信先を見せる。同意を得たら `PATCH {"enabled": true}` で有効にする。有効な automation の編集と削除も、before/after を見せて同じ同意を待つ。
5. **検証する。** GET で取り直し、送ったものと比べる。schedule なら `next_run_at` が出る。最初の event のあとは、`last_invocation.status` とその実行の session（`automation_ids=`）が、動いている証拠になる。API に run-now は無い。app のボタンにはあり、その event は `"_manual": true` を持つ。

## request body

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

`name`, `triggers`, `actions`, `run_as` は必須。以下は、field 名からは読み取れないこと。

- **Conditions** は AND group の OR：`{"any": [{"all": [...]}]}`。field 名と operator は schemas の `sources.<source>.<event>.fields` から取る。`null` はすべての event に一致する。ただし Slack の message trigger では、各 group に channel か別の絞り込みが要る。bot の alert の典型は `channel` eq、`text` contains、`sender_type` eq `bot`、`is_thread_reply` eq `false` で、返信は `attach_thread`。
- **Schedules** は `rrule` の condition を 1 つ取る。素の `RRULE` は UTC で評価される。上の `DTSTART;TZID=<zone>:19700101T000000\nRRULE:…` は app が書く形で、`BYHOUR` と `BYDAY` が現地時間のままになる。周期が 2 つなら trigger も 2 つ。1 回きりは `DTSTART:20270115T000000Z\nRRULE:FREQ=DAILY;COUNT=1` で、発火後に自分で無効になる。
- **prompt が single source of truth だ。** repository、skill、playbook は prompt の中の token で付ける：`@owner/repo`, `@path`, `@skills:name`, `@playbook:id`, `!macro`, `${SECRET_NAME}`。`session.repos` と `session.playbook_id` はそこから導かれる。知らない id は 400 になる。event の payload は prompt の末尾に自動で付く。
- **Actions**：`start_session` は多くて 1 つ。`message_session` に `"auto_create": true` を付けると、長く生きる session 1 つにすべての event を流し込める。`monitor_session` は単独で使う。
- **`run_as`**：`organization` には organization の default service user が要り、個人で接続した MCP server は外れる。`creator` には personal access token が要り、automation がほかのメンバーから見えなくなる。`service_user` は `service_user_id` を取る。
- **答えの行き先** は 3 か所に分かれる。`triggers[].replies`（`post_response`, `attach_thread`, `notify_thread`。event ごとに使える動詞は `supported_replies` にある）は、発火元の thread に返す。`actions[].session.notifications.slack` の `{mode, channel_id}` は、Slack 以外の trigger で始まった session に channel を与える。top-level の `notifications` は dispatch の成否だけを報告する。
- **Limits**：外部の event で発火しうるものには、`max_acu_limit`（session ごと）と `invocations` を必ず明示する。`concurrency` の `{max_concurrent_runs, max_queue_depth}` は、代わりに queue に積む。depth を超えた event は捨てられる。
- **agent が走る前に絞る。** 安い順に、conditions、`llm_check` の `{filter_prompt}`、`script_check` の `{runtime, source}`（schemas が `script_check_available` を報告しているとき）。走ってもたいてい何も見つからない schedule は script check に向く。スクリプトが poll し、何も無い日は session が始まらない。書く前に `references/preflight-script.md` を読む。
- **`session_settings.devin_mode`** は agent の大きさを仕事に合わせる。値は schemas の `available_devin_modes` から選ぶ。決まった手順をなぞる sync や集計には `lite`、大きな agent が要る調査には `ultra`。`null` は organization の既定。
- **`session.tags`** は、automation をまたぐ実行を session 一覧でまとめる（チーム、仕事の種類など）。automation 1 つの実行だけなら tag は要らない。
- **Tools**：`tools.mcp_servers` は marketplace の slug を取る。`tools.slack_channels` は発火元以外の channel を足す。`session_settings.net_policy` は schemas の `default_net_policy` から始まり、上位の security profile を狭めることしかできない。誰でも書ける text が流れ込む automation には、手順に出てくる host だけを並べた net policy を付ける。
- **`metadata`** は文字列の label を 16 個まで持ち、一覧の絞り込みに使える。所有者（`team`, `repo`）を書く場所だ。
- **`webhook:incoming` trigger**（automation ごとに 1 つ）は、secret を create の response で 1 回だけ返す。transcript に出さない。response を `chmod 600` のファイルに redirect し、表示には `jq 'del(.triggers[].webhook.secret)'` を使い、ファイルの場所をユーザーに伝える。

## 編集

PATCH の merge のしかたは schemas の `update_semantics` で決まる。`merge_patch` では、送った group の中で省いた member は値を保ち、`null` は消す。`replace_groups` では、送った group が保存済みの group を置き換える。list はどちらでも丸ごと置き換わる。だから、現在の状態から組み立てた group を丸ごと送る。

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/devin-api.sh" GET "/automations/${id}" > current.json
jq --rawfile p prompt.md \
  '{actions: (.actions | map(if .type == "start_session" then .prompt = $p else . end))}' \
  current.json > patch.json
bash "${CLAUDE_SKILL_DIR}/scripts/devin-api.sh" PATCH "/automations/${id}" patch.json
```

`llm_check` と `script_check` は `null` を拒む。止めるには group の中で `{"enabled": false}` にする。`triggers` を置き換えても webhook の secret は残る。webhook trigger を消して足し直すと、新しい secret が発行される。

## playbook と knowledge

どちらも Devin skill に統合されつつあるので、新しい指示は skill に書く（`references/authoring.md`）。その account が移行のどちら側にいるかは、schemas の `skills_serve_playbooks` が示す。true なら、Playbooks API は各 playbook が変わった先の skill を読み書きし、`!macro` と `@playbook:id` も引き続き解決される。Devin skill そのものに API は無い。repository の中のファイルか、Customize page の項目だ。
