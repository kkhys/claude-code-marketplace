---
name: pr-qa
description: PR の変更を headless browser で操作して確かめ、case ごとに screenshot か字幕付きの video を撮って、case の一覧とともに PR のアーティファクトに置く。置けないときは PR の description（review する PR では自分の pending review）に置く
when_to_use: コードを変えた PR で、ブラウザで操作しないと確かめられない変更を検証するとき。mode の手順書からは、このスキルを読み込んだ subagent `base:qa-recorder` を Agent tool で起動して使う。ユーザーが「QA を録画して」「pr-qa で」と名前で頼んだとき。テストや command で確かめられる変更、ブラウザに出ない変更には使わない
argument-hint: "[PR number | PR URL] [--url <base URL>] [--review] [--post] [--video-only]"
allowed-tools:
  - Bash(playwright-cli:*)
  - Bash(npx --no-install playwright cli:*)
  - Bash(gh:*)
  - Bash(git:*)
  - Bash(bash:*)
  - Bash(ffmpeg:*)
  - Bash(ffprobe:*)
  - Bash(curl:*)
  - Bash(python3:*)
  - Bash(mkdir -p:*)
  - Bash(chmod 600:*)
  - Read
  - Write
  - Edit
  - Glob
  - Grep
---

# Recording PR QA

## 必ず守ること

- 置く前に、証拠を見せてユーザーの yes を待つ。待たないのは、`--post` が付いたときと、subagent `base:qa-recorder` として動いているときだけ。
- production は読み取り専用。form の送信も書き込みもしない。
- login の state ファイルは session cookie を持つ。repository には決して入れない。

PR の manual test を、レビュアーと同じやり方で headless browser の中で行い、レビュアーが必要とするものを PR のアーティファクトに残す。観察を添えた case の一覧と、音が無くても読める証拠だ。observable が state の case は screenshot に撮る。observable が transition の case は、1 本の video の chapter にする。

## PR の状況

- Argument: $ARGUMENTS
- Current branch's PR: !`gh pr view --json number,url,title,state,isDraft,mergedAt,headRefName,headRefOid,baseRefName,author 2>/dev/null || echo "none"`
- Viewer: !`gh api user --jq .login 2>/dev/null || echo "unknown"`
- CLI: !`command -v playwright-cli || echo "playwright-cli not on PATH"`

引数が PR を指していれば、現在の branch より優先し、その PR の同じ field を取る。flag の意味は次のとおり。

- `--url`：環境を指定し、手順 2 の選択を飛ばす
- `--review`：人の PR に付ける。証拠はアーティファクト `review-verification` に、結果の文は PR body ではなくユーザーの pending review に置く（手順 6）。`author.login` が viewer と違うときも同じ
- `--post`：手順 6 の確認なしで置く
- `--video-only`：video を作って止まる。すべての case が chapter になり、state は screenshot の代わりに画面に保たれる。PR には何も置かず、MP4 の path を報告する

subagent `base:qa-recorder` として動いているときは、その agent 定義が、確認を求めないこと、止まる場面、返す形を決めている。上の欄が埋まっていなければ、kickoff の PR を gh で読む。

`playwright-cli` が PATH に無くても、playwright に依存する project は同じ CLI を `npx --no-install playwright cli` として持っている。scratch ディレクトリは session の scratchpad で、無ければ `mktemp -d` で作る。repository の外なので、実行が書くものは commit に入らない。

## 手順

1. 変更を読む。`gh pr view <pr> --json title,body,files`、`gh pr diff <pr>`、それに触られたファイルを読み、番号付きの case にする。各 case は、人ができる action 1 つ、人が見られる observable 1 つ（行が増えた、ボタンが消えた、focus が移った）、その case に必要な data（10 件ずつ paginate するための 30 件の一覧）でできている。body に `### Test Cases (AI-Suggested)` の一覧があれば、そこから始める。各項目は case になるか、headless browser でできない理由（desktop app、別の device、server が測る待ち時間）を付けて not-checked の一覧に入る。

   各 case の observable に名前を付ける。state（色、text、layout、兄弟と並べて見る variant）は screenshot で撮る。transition（行の読み込み、閉じた bar が navigation をまたいで閉じたまま、位置の復元）は video で撮る。

   PR が足すか変える、ユーザーに見える振る舞いのすべてに case が付いたら完了。browser で見えるものが無い PR（CI、docs、振る舞いの変わらない refactor）には証拠を作らない。そう伝えて止まる。

2. 環境を選ぶ。最初に当てはまったものを使い、その理由を report に書く。
   - `--url`。
   - この head のためにすでに build された preview。次のどれかで見つける。古い commit の preview は、この PR のものではない。
     - body が preview として挙げる URL（`Testing Environment(s)`、test の手順）
     - `sha` が `headRefOid` で、`environment_url` 付きの success の status を持つ deployment（`gh api repos/{owner}/{repo}/deployments?sha=<headRefOid>` と、その statuses）
     - `detailsUrl` が preview の check run
     - head commit のあとに投稿された、preview URL 付きの bot comment
   - production の site。merge 済みの PR に限る。project が宣言している `site` か `homepage` を使う。production は読み取り専用で、form の送信も書き込みもしない。site が読み込む analytics は、最初の action の前に block する：`playwright-cli route "<pattern>" --status=204`。pattern は、最初の page load のあとの `requests` から取る。
   - それ以外は local。`git worktree add <scratch>/wt <headRefOid>` のあと、セッションのスキル一覧に `run` があれば、その worktree で `run` スキルを Skill tool で呼び、app の起動を任せる。`run` が一覧にない、または起動できなかったときは、lockfile が変わっていれば install し、project の CLAUDE.md と package の scripts のとおりに build して serve する。feature が build の出力の中にあるとき（search index、static page）は production build を preview server で、それ以外は dev server で出す。`curl` がその URL から 200 を受け取り、page に PR が足したものが出ていれば完了。

   case に必要な login は、ユーザー自身のものを使う。state ファイルは `${XDG_STATE_HOME:-$HOME/.local/state}/recording-pr-qa/<host>.json` に置く（ディレクトリの名前は、このスキルの前の名前のまま変えない。変えると保存した login が消える）。無いとき、または読み込んでも login page に着くときは、headed の window で 1 回 sign in してもらう。

   ```bash
   mkdir -p -m 700 <state file's directory>
   playwright-cli -s=qa-login open --headed --browser=chrome <login url>
   # the user signs in — ID and password, or Google SSO — and says so
   playwright-cli -s=qa-login state-save <state file> && chmod 600 <state file>
   playwright-cli -s=qa-login close
   ```

   このファイルは session cookie を持つ。そのディレクトリに置いたままにし、repository には決して入れない。`-m 700` はディレクトリを private に保つ。これが無いと、`state-save` はディレクトリを既定の mode で作り、`chmod` の前にファイルを既定の mode で書いてしまう。Google は automation 下の browser での sign in を拒むことがある。確実なのは ID と password の form だ。

3. 録画せずに rehearsal する。名前付きの session を 1 つ開き、最後まで保つ。scratch ディレクトリに書いた config で開く。

   ```json
   {
     "browser": {
       "launchOptions": {
         "channel": "chrome",
         "args": ["--force-device-scale-factor=2", "--window-size=1280,987"],
         "ignoreDefaultArgs": ["--disable-back-forward-cache"]
       },
       "contextOptions": { "viewport": null },
       "initScript": ["${CLAUDE_SKILL_DIR}/scripts/qa-overlay.js"]
     },
     "outputDir": "<scratch>/qa"
   }
   ```

   ```bash
   playwright-cli -s=qa-<pr> open --config <scratch>/qa/cli.config.json
   playwright-cli -s=qa-<pr> state-load <state file>   # when the cases need the login
   playwright-cli -s=qa-<pr> goto <url>
   playwright-cli -s=qa-<pr> eval "() => [devicePixelRatio, innerWidth, innerHeight]" --raw   # 2, 1280, 900
   ```

   `channel: chrome` は install 済みの Google Chrome を使うので、何も download しない。`ignoreDefaultArgs` は bfcache を戻す。Playwright は bfcache を切るが、`history.back()` に乗る case には要る。`initScript` は、page 自身のスクリプトより前に、すべての page へ `window.__qa`（下で説明）を与える。body の test の手順が app の起動前に手で用意するもの（console に貼る user agent、storage に書く flag）は、`initScript` の list の 2 つ目のファイルにする。すべての page がその状態で始まる。init script は session を開くときに読まれるので、list のファイルを編集したら `close` して `open` し直す。`outputDir` は、`snapshot` が書くファイルを repository の外に保つ。`--filename` の path は working directory からの相対のままなので、絶対 path で書く。

   Retina の密度は browser から得る。`--force-device-scale-factor=2` は CSS pixel 1 つを device pixel 2 つにし、screencast は 1280x900 の viewport を 2560x1800 で録る。これが保たれるのは、Playwright が何も emulate していない間だけだ。条件は、config の `viewport: null` と、`resize` を呼ばないこと。どちらかが崩れると device scale が 1 になり、video の密度が半分になる。上の `eval` は 2, 1280, 900 を読む。`--window-size` は window の大きさで、残る viewport より 87 px 高い。page は zoom されていない。rect、scroll の offset、media query はユーザーの browser と同じで、app が測った rect から位置を決めるもの（tooltip、popover、menu）は、ユーザーの画面と同じ場所に出る。

   mobile や幅の狭い case も、この session のまま行う。`__qa.device(390, 844, 'iPhone 15')` は、page をその大きさの frame に入れ、無地の stage に置く。media query は frame の幅を見て、card は device の上ではなく横に移る。別の大きさでもう一度呼ぶと、録画の中で frame の大きさが変わる。`__qa.device()` で全面の page に戻る。stage が出ている間、`__qa.point`、`__qa.scroll`、`__qa.frame()`（check 用の、device の document）は device を対象にし、`type` と `press` は device の中で focus している field に届く。click は frame locator を通す：`run-code "async page => { await page.frameLocator('#qa-device').locator('<selector>').click(); }"`。frame は same-origin なので login は保たれる。自分を frame に入れることを禁じる site（`X-Frame-Options: DENY`、`frame-ancestors 'none'`）と、mobile の user agent か touch に依存する case は、代わりに 2 つ目の session にする。その config に `--window-size=<width>,<height + 87>` と `contextOptions.userAgent` を書き、別の video として撮る。

   case に必要な待ち時間（3 分間の idle）は Playwright の clock で進める。その case の `goto` の前に `run-code "async page => { await page.clock.install() }"` を実行し、待つところで `page.clock.fastForward('03:00')` を呼ぶ。server が測る待ち時間は縮められないので、not-checked の一覧に入れる。

   `snapshot`、`find`、`eval` ですべての case をたどり、case ごとに次を書き留める。
   - すべての target の selector（`eval "el => el.outerHTML" <ref>` で、何を手がかりに選べるかが分かる。ref は navigation のたびに振り直され、`e10` は `f2e10` になる）
   - 正確なコマンド
   - observable を DOM から読む `eval`

   check は、browser が持つ数値ではなく、人が見ているもの（同じ card が同じ高さにある）を読む。bfcache で戻ったとき、見た目は動いていないのに `scrollY` は 42 px 動いていた。rehearsal の間に、click の pointer と ring が target に合っているかを確かめる。各 case を 1 回実行し、その check が正しい状態を読んだら完了。失敗の理由が分かったときも完了。

4. 1 つのスクリプトから capture する。rehearsal したコマンドを `qa.sh` に書き、1 回の Bash 呼び出しで実行する。コマンド 1 つは 1 秒よりずっと短いので、録画に入る待ちは、スクリプトに書いたものだけになる。tool 呼び出しを分けると、その間の時間が止まった映像になる。Bash 呼び出しには、スクリプトの実行時間（hold の合計に、コマンド 1 つあたり約 1 秒を足したもの）より長い `timeout` を与える。既定の 2 分では途中で殺される。スクリプトは `goto <url>` と `eval "() => __qa.clear()" --raw` で始め、target は selector で指す。先に state を撮り、それから transition を 1 本の video に撮る。

   ```bash
   # a state: the element that holds it, so the cards stay out of frame
   playwright-cli -s=qa-<pr> screenshot "<selector>" --hires --filename <dir>/<n>-<state>.png
   # a state that needs the whole viewport
   playwright-cli -s=qa-<pr> eval "() => __qa.hide()" --raw
   playwright-cli -s=qa-<pr> screenshot --hires --filename <dir>/<n>-<state>.png
   playwright-cli -s=qa-<pr> eval "() => __qa.show()" --raw
   # the transitions
   playwright-cli -s=qa-<pr> video-start <dir>/qa.webm --size 2560x1800 --fps 30
   playwright-cli -s=qa-<pr> run-code "async page => { await page.screencast.showActions({ cursor: 'none', duration: 800, position: 'top-right', style: {
     title: 'font: 600 13px/1.3 -apple-system, sans-serif; padding: 6px 10px; border-radius: 8px; background: rgba(17,18,24,.93); color: #fff; border: 1px solid rgba(255,255,255,.14)',
     highlight: 'outline: 2px solid #818cf8; outline-offset: 2px; border-radius: 6px; background: rgba(129,140,248,.12)' } }); }"
   playwright-cli -s=qa-<pr> eval "() => __qa.cases(<number of chapters>)" --raw
   # per case
   playwright-cli -s=qa-<pr> eval "() => __qa.chapter('<n>. <case>', '<expected>')" --raw
   playwright-cli -s=qa-<pr> eval "() => __qa.step('ケース <n>: <case>', '<what is done>\\n期待: <expected>')" --raw
   playwright-cli -s=qa-<pr> eval "() => __qa.plan('<label>', '<label>')" --raw
   # ...the rehearsed actions: scrolls eased, the pointer sent ahead of each click...
   playwright-cli -s=qa-<pr> eval "() => __qa.scroll('<selector>')" --raw
   playwright-cli -s=qa-<pr> eval "() => __qa.point('<selector>')" --raw
   playwright-cli -s=qa-<pr> click "<selector>"
   playwright-cli -s=qa-<pr> eval "() => { const s = <read the DOM>; return [__qa.check('<label>', s.rows, 20), __qa.check('<label>', s.more, true)]; }" --raw
   # after the last case
   playwright-cli -s=qa-<pr> eval "() => __qa.finish()" --raw
   playwright-cli -s=qa-<pr> video-stop
   playwright-cli -s=qa-<pr> close
   ```

   screenshot は、state を持つ要素（app の frame、banner）を撮る。`--hires` は device pixel で保存するので、Retina の密度になる。pointer は overlay 自身のものだ。Playwright の pointer は大きさを変えられないので、`video-start` には `--cursor` を付けず、`showActions` は `cursor: 'none'` を付けて `run-code` 経由で呼ぶ（CLI の flag では指定できない）。action の callout と target の highlight は Playwright のもので、card の palette に合わせて style を付けている。observable が動きそのものの case（drag、animation）は `--fps 60` にする価値がある。

   `window.__qa`（`scripts/qa-overlay.js`）は top layer に描く。app 自身の dialog より上で、page からは見えない場所だ。inert、aria-hidden、closed shadow root で、snapshot にも出ず、navigation をまたいで残る。

   - `clear()`：すべてを reset する。最初に実行する。
   - `cases(total)`：video の chapter の数。各 chapter が、caption card と chapter card にある progress bar の segment 1 つを埋める。現在の segment は一定の速さ（前の case の pace）で埋まり、その case の最後の計画した check が閉じる。
   - `chapter(title, detail, hold)`：中央の chapter card。番号の周りの ring が、hold が尽きるのに合わせて閉じる。card が fade したあとに resolve する。先頭の `<n>.` は番号として表示される。これが case を始め、checklist と console は空になる。
   - `step(title, detail, hold)`：caption card。幅は text に合わせる。先頭の `ケース <n>:` は badge として表示され、`detail` の中の `\n` は期待を別の行に置く。`hold` ms のあとに resolve するので、見る人は action の前に読める。省くと、`hold` は text の長さで伸びる（1 秒に約 9 文字で、1.2 から 4 秒。chapter は 1.5 から 3.5 秒）。短い caption なら video も短く済む。
   - `point(selector)`：pointer を要素の中心まで滑らせ、着いたら resolve する。これなしの click は pointer より先に当たる。CSS selector で、shell 向けに quote する：`[href=\"#id\"]`。mouse-down では、pointer が自分で沈み、ring を 2 つ広げる。
   - `scroll(to)`：page を `'top'`、`'bottom'`、y の offset、selector のどれかまでなめらかに動かす。`scrollTo` や wheel のコマンドだと、新しい位置へ一瞬で切り替わる。どの scroll でも（app 自身の jump も含めて）、右端に位置と方向を示す rail が出る。
   - `plan(label, …)`：その case の check を、実行前に右側の checklist card に並べる。見る人は、何が検証されるかを先に見られる。
   - `check(label, actual, expected)`：その label の行に印を付け、読み取った値を横に書く。緑か、`(expected …)` 付きの赤になる。`plan` が並べなかった label には専用の行ができる。`{ pass, actual }` を返す。`expected` は値か predicate で、省くと truthy かどうかの check になる。
   - console は page 自身の output（`console.log/info/warn/error`、uncaught error、`log(text)`）で、checklist の下に出る。case が必要としない限り隠れている。`console('open')` は、observable が console の内容の case のために、背の高い console を画面に保つ。`console('auto')` は、行がある間だけ小さい console を出す。
   - key は、caption card の上に keycap としてひとりでに出る。出るのは `type` と `press` からで、`fill` からは出ない（`fill` は key event なしで値を入れる）。password の field は点で表示される。
   - `device(width, height, label)`, `frame()`：手順 3 の device stage。
   - `finish()`：closing card。`clear()` 以降のすべての check の集計を出し、失敗が無ければ confetti が出る。最後に 1 回だけ実行する。
   - `place("top")` は、card が test 対象の要素を隠すときに使う。`hide()` / `show()` は overlay を画面の外へ出し、また戻す。card は暗い page の上では明るい色になる。

5. 変換して見る。PNG をすべて Read する。video は次のとおり。

   ```bash
   ffmpeg -i qa.webm -c:v libx264 -preset slow -crf 20 -pix_fmt yuv420p -movflags +faststart qa.mp4
   ffmpeg -i qa.mp4 -vf "fps=1/3,scale=640:-1,tile=4x4" sheet-%02d.png
   ```

   `sheet-*.png` をすべて Read する。どの screenshot も state の全体を写し、chapter card、caption、check の行がどれも欠けずに読め、cursor と ripple が操作中の control に当たっていれば完了。`-crf 20` は、GitHub の 100 MB までなら大きさにかかわらず保つ。ユーザーの仕事用 account はそれを受け付けるし、text がくっきりしていることが肝心だ。手順 6 の upload が大きさを理由に拒まれたとき（free plan は 10 MB まで）に限り、case を削る前に `-crf 28` で encode し直す。大きさは半分ほどになる。

   `--video-only` なら、ここから手順 7 へ進み、`qa.mp4` の絶対 path を報告する。

6. 置く。先に `references/artifacts.md` を Read で読み、そのとおりに置く。証拠（case の表、screenshot、MP4）は PR のアーティファクトに、結果の文とリンクは PR の body（ユーザーが review する PR では pending review）に置く。UI の見た目が変わる変更では、`references/ui-diff.md` のとおりに `ui-diff` も出す。出す前に、`verification.md`、image、sheet を見せて、ユーザーの yes を待つ。`--post` なら待たない。アーティファクトの 1 行目は `artifact-templates.md` のバッジの行、2 行目は空行で、これは yes を待ったときも付ける。

   この下は、アーティファクトに置けなかったとき（`publish-artifact.sh` が 2 で終わった）だけ使う、今までの置き方だ。置き場所は PR で決まる。ユーザー自身の PR は、body に report を持つ。ユーザーが review する PR（`--review`、または `author.login` が viewer と違う）は、ユーザーの pending review に持つ。そこならレビュアーの証拠と verdict が一緒に読まれ、author の body は author のもののまま残る。どちらでも、report はユーザー自身の test の記録として読まれ、置く前にユーザーが確かめる。`[from Claude Code]` の marker も、誰が実行したかを言う行も付けない。`base:qa-recorder` として、ユーザーが確かめる前に置くときだけ、`## Manual QA` の見出しのすぐ下に、アーティファクトと同じバッジの行と、その次の空行を置く。

   body に置くとき：現在の body を取り（`gh pr view <url> --json body --jq .body`）、ファイルを置いたディレクトリに新しい body を `qa-body.md` として書く。ここに挙げた部分のほかは何も変えない。layout は body で決まる。
   - `### Test Cases (Human-Verified)` と `## Screenshot(s)` を持つ template：Human-Verified には、下の section の最初の `<details>` から not-checked の一覧までを入れる。ただし case は表ではなく、template の checkbox `- [x] <n>. <case>: <observed>` で書く。証拠は、下の section の block のまま `## Screenshot(s)` の下に置く。`## Testing Environment(s)` では使った環境に印を付け、Preview なら URL を括弧で添える：`- [x] Preview environment (<url>)`。`### Test Cases (AI-Suggested)` には触れない。section の内容は次の heading か `---` までで、再実行するとそこを置き換える。case が Human-Verified なのは、ユーザーが review を頼む前に証拠を確かめるからだ。screenshot は `## Screenshot(s)` の下でも `<details>` に入れたままにする。
   - それ以外は、下の `## Manual QA` section。以前の実行が残したものがあれば置き換え、無ければ author の文章のあとに足す。

   証拠は、local のファイルへの markdown の参照として書く。`![<n> <state>](./<n>-<state>.png)` と、段落に単独で置く `![](./qa.mp4)` だ。`gh pr edit`（2.99 以上）が、それぞれをその場で upload 済みの asset に書き換える。image は alt を保ち、video は GitHub が player として表示する素の URL になる。body の中の path は、body のファイルからの相対だ。draft、image、sheet を見せて、ユーザーの yes を待つ。`allowed-tools` のため `gh` と `bash` は確認なしで走るので、upload を止めるものはほかに無い。yes を得たら、または `--post` なら、そのディレクトリで実行する。

   ```bash
   gh pr edit <url> --body-file qa-body.md --attach ./<n>-<state>.png --attach ./qa.mp4
   ```

   QA の screenshot はどれも、撮った解像度のまま保つ。表示は高さ最大 600 CSS pixel で、縦横比を保ち、original への link にする。W×H pixel の image の表示幅は `floor(min(W, 600 * W / H))` で、横に並べる variant はさらに 180 を上限にする。772×1800 の compact な screenshot は幅 257 pixel、高さ約 599 になる。これには gh が書き換えない HTML が要る。upload のあと body を読み直し、各 image を `<a href="<asset url>"><img width="<display width>" alt="<n> <state>" src="<asset url>" /></a>` に変える（付けるのは `width` だけ）。これを 2 回目の `gh pr edit --body-file` で行い、body の中の幅と full-size への link を確かめる。variant は、番号付きの caption の下で 1 行に並べたままにする。

   review に置くとき：下の `## Manual QA` section を、ファイルを置いたディレクトリに `qa-body.md` として書く。参照は同じだが、screenshot はどれも最初から大きさを付けて書く。upload のあとに 2 回目の編集が無いからだ。幅は上のルールで決め、`src` と `href` の両方に local の path を使う：`<a href="./<n>-<state>.png"><img width="<display width>" alt="<n> <state>" src="./<n>-<state>.png" /></a>`。body のときと同じく draft、image、sheet を見せ、ユーザーの yes を待つ。yes を得たら、または `--post` なら、そのディレクトリで実行する。

   ```bash
   bash "${CLAUDE_SKILL_DIR}/scripts/place-qa-review.sh" <url> qa-body.md ./<n>-<state>.png ./qa.mp4
   ```

   `gh pr review` に `--attach` は無い。そこでスクリプトが自分でファイルを repository に upload し（push access が必要）、各 `(./file)` と、quote された各 `"./file"`（上の `src` と `href`。`gh pr edit` なら触らないもの）を asset の URL に書き換え、section をユーザーの pending review に書き込む。`post-review` が残した review があればそこに書き、以前の `## Manual QA` は置き換える。無ければ新しく作る。review は pending のまま残る。ユーザーが GitHub で読み、自分の verdict を付けて submit する。

7. 片づける。session（`close`）、local server、worktree を片づけ、日本語で報告する。伝えるのは、PR の URL、アーティファクトの URL、case、覆わなかったこと。review の場合は、ユーザーが submit するまで pending のままだとも伝える。`base:qa-recorder` として動いたときは、agent 定義の「返す形」だけを返す。

## section の形式

アーティファクトに置けず、body か review に直接置くときの形。アーティファクトの本文の型は `references/artifacts.md` が指す。

前提と、確認していないことは折りたたむ。レビュアーが最初に見るものを case と証拠にするためだ。各 `<details>` の中の空行は、中の Markdown を render させるために要る。screenshot も折りたたむ。縦に長いからで、summary に枚数とどの case のものかを書く。video は開いたままにする。その種類の証拠が 1 つも無い heading は省く。単独の screenshot は、caption の行のあとに image を置く。横に並べる variant は、行の上に `<ol>` を 1 つ置き、image ごとに `<li value="<n>">` を書く。Markdown は `1. 2. 4.` を 1, 2, 3 に振り直すが、この番号は case の番号だからだ。文章は 1 行に 1 文で書く。PR body は改行を line break として render する。

```markdown
## Manual QA

<details>
<summary>対象・環境・判定</summary>

- 対象: PR head `<sha>`
- 環境: <which of step 2, and why>
- ブラウザ: Google Chrome（headless）、1280x900 を 2 倍密度で撮影
- 判定: <what each check read from the DOM>

</details>

| # | ケース | 期待 | 実測 | 結果 |
|---|---|---|---|---|

<details>
<summary>確認していないこと</summary>

- <what the cases leave out, and why>

</details>

### スクリーンショット

<details>
<summary>スクリーンショット <count> 枚（ケース <n>, <n>, <n>）</summary>

<n>. <state>（<caption>）

![<n> <state>](./<n>-<state>.png)

<ol>
<li value="<n>"><state>（<caption>）</li>
<li value="<n>"><state>（<caption>）</li>
</ol>

![<n> <state>](./<n>-<state>.png) ![<n> <state>](./<n>-<state>.png)

</details>

### 録画

動画の区切りカードの番号は上の表の # に対応します。
左下の字幕が操作と期待、右下のチェックリストが確認結果です。

![](./qa.mp4)
```
