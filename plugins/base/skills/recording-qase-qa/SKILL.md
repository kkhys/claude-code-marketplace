---
name: recording-qase-qa
description: PR の manual test を Qase の case に沿って実行し、case ごとの clip を QA run に記録する。足りない case を作り、繰り返せるものは stacked PR で Playwright spec にする
argument-hint: "[PR number | PR URL] [what to correct in a case]"
disable-model-invocation: true
allowed-tools:
  - Bash(playwright-cli:*)
  - Bash(npx --no-install playwright cli:*)
  - Bash(gh:*)
  - Bash(git:*)
  - Bash(bash:*)
  - Bash(jq:*)
  - Bash(ffmpeg:*)
  - Bash(ffprobe:*)
  - Bash(curl:*)
  - Bash(mkdir -p:*)
  - Bash(chmod 600:*)
  - Read
  - Write
  - Edit
  - Glob
  - Grep
  - Skill
---

# Recording Qase QA

`recording-pr-qa` は manual test の証拠を PR に残すが、それは PR とともに終わる。
この skill は同じ test を Qase に対して行い、あとに残るようにする。撮った case は
どれも Qase の case で、その result と clip は QA run に入り、繰り返せる case は
それ以降 CI が走らせる spec になる。全体を貫く糸は Qase の case ID だ。
chapter card にも、PR body にも、result にも、`qase(<id>, …)` にも出てくる。

## PR context

- Argument: $ARGUMENTS
- Current branch's PR: !`gh pr view --json number,url,title,state,isDraft,headRefName,headRefOid,baseRefName,author 2>/dev/null || echo "none"`
- Viewer: !`gh api user --jq .login 2>/dev/null || echo "unknown"`

引数が PR を指していれば、現在の branch より優先する。その PR について同じ field を
取る。PR のあとに続く text は、以前の実行の case に対する修正だ。
[Correcting a case](#correcting-a-case) から始める。PR はユーザー自身のもので、
その body が run と case を持つ。`author.login` が viewer と違うなら、止まって
`/recording-pr-qa --review` を案内する。

`allowed-tools` によって `bash` と `gh` は確認なしで走る。だから、Qase や GitHub への
書き込みを止めるものは、下の 3 つの confirmation だけだ。何を書き込むかを見せ、
ユーザーの yes を待ち、その yes は見せた書き込みだけに使う。

## Qase API

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/qase-api.sh" [--all] <METHOD> <path> [body.json]
bash "${CLAUDE_SKILL_DIR}/scripts/qase-api.sh" upload <CODE> <file>...
```

path は `/v1` からの相対で書く。`--all` は一覧の offset を最後まで追い、entity を
1 つの array として出力する。token は `QASE_API_TOKEN` だ。script が無いと
報告したら、止まってユーザーに設定を頼む。失敗した呼び出しは body を出力し、
その `errorFields` がどの field かを名指しする。

| 呼び出し | 用途 |
| - | - |
| `--all GET /suite/<CODE>` | suite と `parent_id` |
| `--all GET /case/<CODE>?suite_id=<id>&status=actual` | suite の case と step。`suite_id` の代わりに `search=<phrase>` を使うと project 全体を探す |
| `--all GET /shared_parameter` | workspace の shared parameter。case に付ける `id` を持つ |
| `POST /case/<CODE>` | 作成: `title`, `suite_id`, `preconditions`, `action` / `expected_result` / `data` を持つ `steps[]`, `parameters[]`, `isManual`, `isToBeAutomated` |
| `PATCH /case/<CODE>/<id>` | 編集。`steps` は list を置き換えるので、全部を送る |
| `DELETE /case/<CODE>/<id>` | 削除。実行履歴も一緒に消える |
| `GET /run/<CODE>/<id>?include=cases` | run 1 件: case ID と `stats` |
| `POST /run/<CODE>` | 作成: `title`, `description`, `cases[]`, `tags[]`。`PATCH /run/<CODE>/<id>` は最初の 2 つと tags を編集する |
| `upload <CODE> <file>…` | attachment。最大 32 MB のファイルを 20 個まで。`result[].hash` を result に付ける |
| `POST /result/<CODE>/<run>/bulk` | `{"results": [...]}`。それぞれ `case_id`, `status`, `time_ms`, `comment`, `attachments[]`, `steps[]`, `param` |
| `GET /result/<CODE>?run=<id>` | run の result と `hash`。`DELETE /result/<CODE>/<run>/<hash>` で 1 件消す |

field 名からは読み取れないこと:

- `suite_id` はその suite だけに一致する。親の suite は自分の case を持たない。
  子は、その `parent_id` を持つ行だ。
- `search` は title の部分文字列だ。1 回の呼び出しに名詞 1 つか正確な句 1 つを、
  空白なしで書く。
- 一覧は古い順に返る。最近の run は最後の page にある。`limit=1` で `result.total` を
  読み、次に `limit=5&offset=<total - 5>` で取る。
- run の case list は run を作ったときに固定される。`PATCH /run` が受け取るのは
  title、description、tags だけだ。だから case は、それを持つ run より先に作る。
- result の step は `position` で指す。case 自身の step が持つ番号だ。`status` は
  `passed`、`failed`、`blocked` のどれかで、実行しなかった step は `blocked` にして
  理由を `comment` に書く。
- automation は `isManual` と `isToBeAutomated` で表す。整数の `automation` は
  deprecated だ。
- link: run は `https://app.qase.io/run/<CODE>/dashboard/<id>`、case は
  `https://app.qase.io/case/<CODE>-<id>`。

## Steps

1. **Scope.** `${CLAUDE_SKILL_DIR}/../recording-pr-qa/SKILL.md` の step 1 と同じ
   やり方で変更を読み、それが足すか変える behaviour を並べる。browser で見える
   ものが無い PR には run を作らない。そう伝えて止まる。Qase の事実は repository から
   取る:
   - project code と、feature ごとの suite: PR template が指す QA doc
     (miitel-softphone では `docs/develop/qa-impact-scope.md`。v2 は `MS`、v3 は
     `MS3`) と、body の Impact Scope の block。どちらも無ければ、code と suite を
     ユーザーに尋ねる。suite を 1 つも挙げていない scope (基盤の変更、全 feature) も
     ユーザーが決めることだ。run がどの suite を取るかを尋ねる。2 つの project に
     またがる変更は、project ごとの run を順に 1 つずつ行う。body の `Qase:` 行は
     URL を 1 つしか取らず、CI は最初の 1 つしか読まないので、どちらの run を
     そこに書くかを尋ねる。
   - automated な case: `git grep -nE "qase\(" <headRefOid> -- <spec dir>`。
     case ID は project ごとなので、この project に報告する spec だけを読む。
     CI の workflow が、project code を Playwright の project とその directory に
     対応づけている (miitel-softphone では `e2e/*.e2e.ts` が `MS`、`e2e/v3/` が
     `MS3`)。`test.skip(qase(` は CI が skip する case なので、automated ではないと
     数える。

   Impact Scope が直接または間接に挙げる suite の actual な case をすべて取り、
   1 つずつ分類する。まず title で、title が変更された behaviour に触れているなら
   step で分類する:

   | Class | その case は | どうなるか |
   | - | - | - |
   | automated | 実際に走る spec の中で `qase(` に包まれている | run に入る。CI が実行して報告する |
   | record | 変更された behaviour を動かす step を持ち、そのすべてを headless browser で行える | Step 4 と 5 |
   | manual | それ以外 | run に入り、untested のまま。QA の持ち分だ。変更された behaviour を動かすものには、headless でできない理由を付ける |
   | new | 存在しない。どの case も覆っていない変更された behaviour | Step 2 のあと、record か manual として扱う |

   変更された behaviour を動かす automated な case も、PR の読み手のために撮る。
   ただし、この skill からは result を付けない。CI が報告する。automated なのに
   Qase が `isManual: true` のままにしている case は drift だ。一覧に挙げ、yes を
   得たら、suite の中のほかの automated な case と同じ印 (`isManual: false` と、
   それらが持つ tag) に合わせる。

   変更された behaviour のすべてに case ID か `new` が付き、取った case のすべてに
   class が付いたら完了。

2. **足りない case を下書きする。** 下書きの前に探す。behaviour の名詞ごとに
   `search=` を 1 回と、すでに取った suite を見る。step が 1 つ足りないだけの
   近い case は `PATCH` で伸ばす。何も覆っていない behaviour は新しい case にし、
   `isManual: true` で、step 6 が引き受けられるなら `isToBeAutomated: true` も付ける。
   case を下書きする前と編集する前に `writing-qase-cases` を invoke する。case に
   書くのは behaviour と同じだけ長持ちすることだけで、PR、ticket、feature flag、
   環境のことは書かない。variant は parameter にする。

   step 1 の class の表、最も近い既存の case と並べた各下書き、step 3 が作る run を
   見せて、yes を待つ (confirmation 1)。それから case を `POST` し、ID を控える。
   書くものが無いとき (すべての behaviour が覆われていて、run もすでにある) は、
   表を見せて先へ進む。

3. **run を開く。** body の `Qase:` 行に run ID (template で `XXX` になっている
   ところに入る数字) があれば、それが run だ。`?include=cases` で読む。step 1 や 2 の
   case がそこに無ければ、ユーザーにその case を伝える。ユーザーが Qase で足す。
   無ければ、step 2 の yes のもとで run を作る。step 1 と 2 のすべての case を入れる。
   これは QA が作業する run なので、CI とこの skill が untested のまま残すものが、
   ちょうど QA の持ち分になる。title、description、tags は、その project の最近の
   PR 向けの run に合わせる。

   この PR に属することは run が持つので、case には PR のことを書かずに済む。
   run の description は `Created cases: <CODE>-<id>, …` で終える。この PR が作った
   case の一覧だ。この行があるから、再実行のときにそれらだけを削除できる。
   すでにある run には `PATCH /run` で書き足す。PR の behaviour が依存する flag と、
   記録した環境でのその状態も description に書く。

   run の URL は step 7 まで PR body に書かない。そこを読む CI の workflow
   (miitel-softphone では `qase-e2e.yml`) は、URL が現れるとすぐ automated な case を
   走らせる。それは録画と spec の local 実行が使うのと同じ test account で、
   そこでは E2E の実行を一度に 1 つに保っている。

4. **Record.** 撮る case について、
   `${CLAUDE_SKILL_DIR}/../recording-pr-qa/SKILL.md` の step 2 から 5 (環境、
   rehearsal、capture、変換) を行う。PR は上のもので、そのファイルの flag は
   どれも立てない。そのファイルが自分の skill directory からの相対で書いている path は
   `${CLAUDE_SKILL_DIR}/../recording-pr-qa/` の中で解決する。ここで違うこと:

   - **Quiet account.** test account を E2E の実行が使っていない間に撮る。この PR で
     すでに走っているもの (`gh pr checks <pr>`) があれば、先に終わるのを待つ。
   - **Environment.** Playwright の spec を持つ repository は、spec が走る場所で
     録画する。rehearsal した selector と wait が step 6 でもそのまま通るように
     するためだ。`playwright.config.ts` の `baseURL` と `webServer` のコマンド、
     setup project が書く storage state (`playwright test --project=<setup>` で
     作り、`state-load` で読み込む)、CLI の config に載せられる `use` の option を
     使う。`contextOptions` の下の `ignoreHTTPSErrors` と `locale`、録画に必要な
     2 つと並べる launch の `args` だ。すでに `headRefOid` にある checkout は、
     env file と install 済みの依存ごとそのまま使う。worktree は作らない。
   - **Script.** Qase の step が台本になる。各 step は caption 1 つ (`__qa.step`) と
     計画した check 1 つで、case の順に並べる。だから、どの step も status を持って
     終わる。別の `data` (compact、wide) のために同じ action を繰り返す step は、
     `data` ごとに 1 回ずつ行う。parameter を持つ case は parameter の行ごとに
     1 回ずつ行い、各行が自分の mark `<id>-<row number>` を持つ chapter になる。
   - **Chapters.** すべての case が chapter で、`--video-only` のときと同じように
     state を画面に保つ。state には、PR 用の screenshot もこれまでどおり撮る。
     card は ID を持つ: `__qa.chapter('<n>. <CODE>-<id> <title>', '<expected>')`。
   - **Marks.** `qa.sh` は、`video-start` の前、各 chapter の前、`finish` の前に
     時刻を `<dir>/marks` に書く。take を case ごとに切れるようにするためだ:

     ```bash
     now() { perl -MTime::HiRes=time -e 'printf "%.2f\n", time'; }
     echo "start $(now)" >> <dir>/marks   # then video-start
     echo "<id> $(now)" >> <dir>/marks    # then that case's __qa.chapter
     echo "end $(now)" >> <dir>/marks     # then __qa.finish
     ```

   - **Clips.** 変換のあと、case ごとに MP4 を 1 つ、その mark から次の mark までを
     `<dir>/case-<id>.mp4` として切り出す:

     ```bash
     bash "${CLAUDE_SKILL_DIR}/scripts/cut-case-clips.sh" <dir>/marks <dir>/qa.webm
     ```

     各 clip の contact sheet が自分の chapter card で始まり、最後の check で
     終わっていれば完了。Qase の 32 MB を超える clip は `-crf 28` で encode し直す。

5. **result を書く。** 撮った case のうち automated でないものごとに、
   `results.json` に 1 件書く。`status` は check から決め (1 つでも失敗していれば
   `failed`)、`time_ms` は clip の長さ、`steps` は Qase の step ごとに 1 件で、
   check が読み取った値を `comment` にする。全体の `comment` には PR の head、
   環境と account、test data の差し替えをすべて書く。parameter を持つ case は
   行ごとに 1 件で、`param` がその行の値を示す
   (`{"<parameter title>": "<value>", …}`)。group のときは `param_groups` に
   group の title を並べる (`[["<title>", …]]`)。その隣に step 7 の PR body を
   下書きする。両方を clip の sheet と screenshot と一緒に見せ、yes を待つ
   (confirmation 2)。それから clip を `upload` し、各 `hash` をその case の
   `attachments` に入れて、bulk を `POST` する。run の `stats` がその result を
   数えていて (parameter を持つ case は行ごとに 1 つ)、`?include=cases` が
   録画したすべての case を挙げていれば完了。run に出てこない case や行は
   ユーザーに伝える。

6. **spec を書く。** まだ何も CI を始めていない間に行う。録画した case が
   対象になるのは、pass していて、共有の test data を元のままに残すときだ。
   実際の通話を発信しない、test が消せない record を作らない、ということである。
   それ以外は下書きのとおり `isToBeAutomated` を保ち、どれがなぜそうなのかを
   report に書く。

   spec は、PR の head branch にある checkout で書く。それ以外の checkout からなら、
   report で branch を挙げて step 7 へ進む。repository 自身の書き方で書く。
   E2E spec 用の skill があればそれを通し (miitel-softphone では
   `writing-playwright-e2e-tests`)、無ければ最も近い既存の spec にならう。
   case ごとに、Qase の ID と title、rehearsal した selector とコマンド、check が
   読む式を渡す。rehearsal が下書きで、それを repository の selector の慣習で
   書き直す。title は、Qase が返した ID を使った `qase(<id>, '<title>')` にする。
   その skill 自身の PR の step は step 8 に譲り、ファイルはそれまで commit しない。

   spec は 3 回続けて通ったら出す:

   ```bash
   <the project's playwright command> <file> --grep "Qase ID: <id>\)" --repeat-each=3
   ```

   この grep は reporter が書く title で、CI が run の case を選ぶのに使うものだ。
   だから、pass すれば ID が link していることも分かる。通らない spec は外し、
   何が不安定にしたかを添える。

7. **PR に置く。** step 5 の yes のもとで、`recording-pr-qa` の step 6 が body に
   行うのと同じように置く。同じ編集で 3 つ足す。case の行にはすべて link
   `[<CODE>-<id>](<case url>)` を付ける。not-checked の list には、変更された
   behaviour を動かす manual な case を挙げる。`Qase:` 行には run の URL を書く。
   この編集が automated な case の CI を始める。録画と spec の実行のあとに
   行うのはそのためだ。

8. **spec PR を stack する。** step 6 が spec を残したときに行う。case、ファイル、
   branch を見せて、yes を待つ (confirmation 3)。verdict はすでに決まっている。
   2 段の stack で、下が PR の head branch、上が spec の branch だ。だから
   `creating-stacked-pr` の Phase 3 から組み立てる。
   `gh stack init <headRefName> <spec branch>` は 1 つ目を取り込み (その PR は
   そのまま)、2 つ目をその上に作る (head がすでに stack に入っているなら
   `gh stack add <spec branch>`)。branch 名、commit、title、body は、repository 自身の
   慣習と、あればその PR skill (`softphone-team:creating-pr`) に従い、無ければ
   `creating-pr` に従う。body に run の URL は書かない。書くと account で 2 つ目の
   E2E 実行が始まるし、spec は step 6 で ID を指定してもう走らせている。

9. **片づけて報告する。** `recording-pr-qa` の step 7 と同じことに加えて、
   run の URL と class ごとの件数、作成または編集した case、QA に残した case と
   それぞれの理由、spec PR を報告する。

## Correcting a case

再実行は、`Qase:` 行の run と body の case link から以前の実行を見つける。
修正の指定が無ければ、新しい head でもう一度録画し、新しい result を投稿する。
以前の result は Qase が履歴として残す。

修正 (reviewer が case の誤りを見つけた場合) は、まず case を変える。それ専用の
yes のもとで行う:

- **Edit**: 変える field ごとに before と after を見せ、それから case を `PATCH`
  する。run に入っている case はどれでも編集してよい。
- **Delete**: run の `Created cases:` 行が挙げている case だけ。削除したら、
  その行から外す。削除は実行履歴も一緒に消し、元に戻せないので、yes は case を
  名指ししたものでなければならない。ほかから来た誤った case は報告して、
  持ち主に任せる。

そのあと、その ID に結びついたものすべてを、同じ run の中でそろえる。編集した case を
もう一度録画して result を投稿する。誤った step が映っている clip を持つ以前の
result を消す。PR body のその case の行を書き直す。spec PR では、`qase(<id>` に
包まれた test を新しい commit で変えるか消す。
