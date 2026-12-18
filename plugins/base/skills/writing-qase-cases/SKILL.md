---
name: writing-qase-cases
description: Qase の test case に何を書くかの規則。振る舞いと同じだけ長持ちするものだけを書き、variant は parameter に、PR・ticket・feature flag・環境は別の場所に置く。
when_to_use: >-
  API や Qase MCP tool で Qase の test case を作成・編集する前に必ず使う。
  "Qase にケースを追加して"、"テストケースを直して"、"パラメータにして"。
  既存の case の書き方を評価するときも。
---

# Writing Qase Cases

case は、それを生んだ PR より長く残る。だから長持ちするものだけを書く。
その振る舞いが存在するかぎり正しいことである。ある時点に結び付いたものは、
すべて別の置き場所がある。

| 内容 | 置き場所 |
| - | - |
| 振る舞い：操作と、そのあと人が目にするもの | case |
| 1 つの振る舞いの variant：表示モード、言語、role、入力とその結果 | case の parameter |
| 複数の case が繰り返す準備 | shared step（`GET /shared_step/<CODE>`） |
| PR、ticket、case を追加した理由 | run：その title、description、tag |
| feature flag とその状態、環境、account、使った test data | run の description と result の `comment` |

## Field

- `title`：振る舞い。画面、操作、結果を、製品が表示する言葉で書く。
- `description`：空にする。
- `preconditions`：その振る舞いに必要な設定、権限、data。ユーザーや管理者に
  見える名前で書く。
- `steps`：1 step に、操作 1 つと、人が観察できる `expected_result` 1 つ。
  `data` は、その step で入力または選択するもの。
- `tags`：project が自動化 tool を表すのに使っているもの（MS では
  `Playwright`）。spec が merge されてから付ける。

すべての言葉は、tester が画面か管理設定で目にする言葉にする。そうすれば、
component 名、API の path、flag の key、ticket ID が入らない。これらは
最初に古くなる言葉である。言語と語彙は suite のほかの case から取り、それ
以外は取らない。古い case には ticket や flag が入っている。

編集は、頼まれた部分だけを変える。case にすでにあるノイズ（title の
ticket、preconditions の flag）はユーザーに伝え、同じ編集で消すかどうかは
ユーザーが決める。

## Feature flag

case は、flag が on のときの振る舞いについて書く。flag がなくなったあとに
残る振る舞いである。flag の名前は書かない。flag がどこで on かは run の
関心事である。run の description に flag とその状態を書き、case は flag が
on のところでだけ run に入れる。flag が off のときの振る舞いは、既存の
case がすでに記述しているものである。

## Parameter

parameter は、同じ steps を variant ごとに 1 回ずつ判定するためのもので
ある。run では、組み合わせごとに行ができ、それぞれに結果が付く。`data`
だけを変えて 2 回書かれた steps（コンパクト、次にワイド）は、1 つの step と
1 つの parameter である。

- **Single**：独立した軸。single どうしは掛け合わされる。
- **Group**：一緒に動く値で、組み合わせごとに 1 行。入力とその期待結果、
  遷移表の 1 行など。軸の組み合わせの一部しか存在しないときに使う。
- **Shared**：多くの case が持つ軸は workspace に置かれ
  （`GET /shared_parameter`）、ID で付ける。そこで編集すると、すべての
  case が変わる。local の parameter を足す前にそこを見る。MS には
  表示モード（コンパクト / ワイド）がある。

API の `POST /case/<CODE>` では、`parameters` は list で、中身は
`{"shared_id": "<uuid>"}`、single の `{"title": …, "values": […]}`、
group の `{"items": [{"title": …, "values": […]}, …]}` である。group の
`values` は index で行にそろう。step は値を `{{<parameter title>}}` で
引用する。値は variant の名前だけにする。

1 つの case が取れる組み合わせは最大 1,024。steps そのものを変える variant
は別の case であり、1 つの step が 1 回使うだけの入力は `data` である。

CI が実行する case で parameter ごとに行が埋まるのは、spec が parameter を
宣言し（`qase.parameters({…})`）、workflow の report がそれを転送する
ときだけである。そうでなければ CI は 1 行だけを埋め、残りは untested の
ままになる。自動化された case に parameter を提案するときは、そのことを
伝える。
