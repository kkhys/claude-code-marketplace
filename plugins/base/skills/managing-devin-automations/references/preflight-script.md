# Preflight script

`script_check` は、trigger が一致したあと、session が始まる前に、短命の VM で
Python、Node、Bash のどれかを実行する。actions を走らせるかどうかを決め、
1 つの event を複数の実行に分けることもできる。

```json
"script_check": {
  "runtime": "python",
  "source": "<the script>",
  "timeout_seconds": 60,
  "secret_names": ["SENTRY_TOKEN"]
}
```

`source` は、body の隣に置いたファイルから `jq --rawfile` で組み立てる。
`secret_names` は organization の secret を環境変数として渡すもので、
manage-secrets の権限が要る。PATCH では group が丸ごと置き換わる。

## Contract

環境変数は 4 つで、どれもファイルの path を持つ:

| 変数 | 中身 |
| - | - |
| `EVENT_FILE` | 読み取り専用の event: `event_type`, `source`, `payload`, `received_at` |
| `STATE_FILE` | 読み書きできる JSON object。成功した本番実行の間で保たれ、最大 64 KiB。cursor であって database ではない |
| `LAST_RUN_FILE` | 読み取り専用。直近に emit した 200 件の item で、`key`, `status`, `session_id` を持つ |
| `OUTPUT_FILE` | 判定。exit 0 で終わる前に書く |

`OUTPUT_FILE` には次のどれか 1 つだけを書く:

- `{"run": true}`: 元の event で actions を 1 回走らせる。
- `{"run": false, "reason": "..."}`: skip する。
- `{"items": [{"id": "INC-1", "title": "..."}]}`: item ごとに actions を 1 回ずつ
  走らせる。各 session は event とその item を受け取る。`[]` は skip。

判定を print するだけでは足りない。`OUTPUT_FILE` に正しい JSON があり、exit code が
0 でなければ、実行は fail closed になり、action は 1 つも始まらない。

```python
import json, os

with open(os.environ["EVENT_FILE"]) as f:
    event = json.load(f)

urgent = "urgent" in event.get("payload", {}).get("text", "").lower()

with open(os.environ["OUTPUT_FILE"], "w") as f:
    json.dump({"run": urgent, "reason": "urgency filter"}, f)
```

## はまりどころ

- **item の `id` は automation ごとに 1 回だけ処理される。** 同じ対象をもう一度
  処理するには `version` (上流の更新時刻) を足す。`id` が無い item は内容の hash で
  識別されるので、少しでも変わると再実行される。
- **1 回の実行で dispatch される新しい item は default で 10 件** (上限は 50)。
  残りは queue に積まれず捨てられる。次の実行でもう一度 emit し、`STATE_FILE` の
  cursor は dispatch された分までしか進めない。
- **失敗した item は解放され**、もう一度 emit できる。`LAST_RUN_FILE` で running、
  succeeded、failed、skipped を見分けられる。
- **script の失敗** (0 以外の exit、timeout、不正な output) は、その event を
  retry なしで止め、保存済みの state には触れない。
- **network policy は script にも掛かる。** script が poll する host は automation の
  allowlist に入っていなければならない。secret を付けても access は与えられない。
- **app の Run now は check を飛ばし**、actions を直接走らせる。script の test は
  app の script editor で行う。test 実行は session を始めず state も保存しないが、
  外部への request は本物だ。
