---
name: diagnosing-bugs
description: 難しい bug や performance の退行のための 6 phase の規律。red になれる feedback loop を作る、再現して最小化する、仮説を順位付けする、計測する、regression test の裏で直す、片付ける
argument-hint: "[symptom or bug report]"
disable-model-invocation: true
---

# Diagnosing Bugs

難しい bug のための規律。phase を飛ばすのは、明示的な理由があるときだけ。

## Redact

この skill では、command、出力、取得した artifact を見せることになる。先に
すべての secret を伏せ、その場所に `<REDACTED>` と書く。loop は環境変数に
対して組み、credential が見せるものの中ではなく環境の中にとどまるように
する。取得した artifact には auth header が入っている。signal を運ぶ行
だけを引用する。

伏せた出力では bug を診断しきれないときは、そう言ってユーザーに聞く。

## Phase 1 — Feedback loop を作る

これがこの skill の中身である。ほかはすべて機械的な作業にすぎない。bug に
対する **tight** な pass/fail の signal、つまりこの bug で **red** になる
signal があれば、原因は見つかる。bisection も、仮説の検証も、計測も、その
signal を消費するだけである。それがなければ、code をどれだけ眺めても
助からない。

ここに不釣り合いなほどの労力をかける。攻める。工夫する。あきらめない。

### 作り方：おおよそこの順に試す

1. bug に届く seam での failing test。unit、integration、e2e のどれでも。
2. 動いている dev server に対する curl / HTTP のスクリプト。
3. fixture を入力にした CLI の実行。stdout を、正しいと分かっている
   snapshot と diff する。
4. headless browser のスクリプト（Playwright / Puppeteer）。UI を操作し、
   DOM/console/network を assert する。
5. 取得した trace の replay。実際の network request / payload / event log
   を disk に保存し、その code path だけに通して replay する。
6. 使い捨ての harness。system の最小限の部分（service 1 つ、mock した
   依存）を立ち上げ、function call 1 つで bug の code path を通す。
7. property / fuzz の loop。bug が「ときどき出力が間違う」なら、random な
   入力を 1000 個流して、失敗の形を探す。
8. bisection の harness。bug が、分かっている 2 つの状態（commit、dataset、
   version）のあいだで現れたなら、「状態 X で起動、確認、繰り返す」を
   自動化し、`git bisect run` できるようにする。
9. differential loop。同じ入力を旧 version と新 version（または 2 つの
   config）に通し、出力を diff する。
10. HITL スクリプト。最後の手段。人が click しなければならないなら、同梱の
    template で人を誘導し、loop の構造を保つ。
    `${CLAUDE_SKILL_DIR}/scripts/hitl-loop.template.sh` を scratch の path に
    copy し、copy のほうの `step` / `capture` の行を編集する。そのうえで、
    ユーザーに自分の terminal で実行してもらい（Bash tool には、ユーザーの
    答えを受ける TTY がない）、`--- Captured ---` の block を貼り返して
    もらう。その `KEY=VALUE` の行が loop の出力である。

正しい feedback loop を作れば、bug は 90% 直ったも同然である。

### Loop を tight にする

loop を product として扱う。loop ができたら、tight にする：

- もっと速くできるか（setup を cache する、無関係な初期化を飛ばす、test の
  範囲を狭める）。
- signal をもっと鋭くできるか（「crash しなかった」ではなく、その症状
  そのものを assert する）。
- もっと deterministic にできるか（時刻を固定する、RNG に seed を与える、
  filesystem を隔離する、network を止める）。

30 秒かかる flaky な loop は、loop がないのとほとんど変わらない。2 秒の
deterministic な loop は tight であり、debug の強力な武器になる。

### Non-deterministic な bug

目標は、きれいな再現ではなく、より高い再現率である。trigger を 100 回
繰り返す、並列にする、負荷をかける、timing の窓を狭める、sleep を差し込む。
50% で失敗する bug は debug できる。1% ではできない。debug できる率に
なるまで上げ続ける。

### どうしても loop を作れないとき

止まって、はっきりそう言う。試したことを並べる。ユーザーに次のどれかを
求める：(a) 再現する環境への access、(b) secret を伏せた取得済みの
artifact（HAR file、log の dump、core dump、timestamp 付きの画面録画）、
(c) 一時的な計測を production に入れる許可。loop なしで仮説に進まない。

### 完了条件：red になる tight な loop

Phase 1 が終わるのは、loop が tight で、red になれるときである。つまり、
すでに少なくとも 1 回実行した command を 1 つ名指しでき（スクリプトの
path、test の実行、curl。実行とその出力を、secret を伏せて見せる）、それが
次を満たすとき：

- [ ] Red-capable：実際の bug の code path を通り、ユーザーの言う症状
      そのものを assert する。だからこの bug で red になり、直れば green
      になる。「error なしで動く」ではない。この特定の bug を捕まえられ
      なければならない。
- [ ] Deterministic：実行のたびに同じ判定（flaky な bug では、上のとおり、
      固定された高い再現率）。
- [ ] Fast：分ではなく秒。
- [ ] Agent-runnable：無人で実行できる。人が loop に入るのは HITL の
      template を通すときだけ。

この command がまだないのに、理論を立てるために code を読んでいる自分に
気づいたら、止まる。まっすぐ仮説に飛ぶことこそ、この skill が防ぐ失敗で
ある。red になれる command がなければ、Phase 2 はない。

## Phase 2 — 再現して最小化する

loop を実行する。red になるのを見る。bug が現れる。

確かめる：

- [ ] loop が、ユーザーの説明した失敗の形を出している。たまたま近くにある
      別の失敗ではない。bug が違えば fix も違う。
- [ ] 失敗が複数回の実行で再現する（non-deterministic な bug では、debug に
      使えるだけの高い率で再現する）。
- [ ] 正確な症状（error message、誤った出力、遅い timing）を取得してあり、
      後の phase で、fix が本当にそれに効いたかを検証できる。

### 最小化する

red になったら、再現を、まだ red になる最小の scenario まで縮める。入力、
caller、config、data、step を 1 つずつ削り、削るたびに loop を実行し直す。
失敗を支えているものだけを残す。

なぜやるか。最小の再現は、Phase 3 の仮説の空間を縮め（疑うべき動く部品が
減る）、Phase 5 でそのままきれいな regression test になる。

残ったすべての要素が失敗を支えている状態になったら完了。どれか 1 つを
取り除くと loop が green になる状態である。

再現して最小化するまで、先へ進まない。

## Phase 3 — 仮説を立てる

どれかを検証する前に、順位を付けた仮説を 3〜5 個出す。仮説を 1 つしか
出さないと、最初のもっともらしい考えに固定されてしまう。

各仮説は反証できなければならない。その仮説が立てる予測を述べる。

> 形式：「<X> が原因なら、<Y を変える> と bug が消える / <Z を変える> と
> 悪化する。」

予測を述べられないなら、その仮説はただの感覚である。捨てるか、研ぐ。

検証する前に、順位付きの一覧をユーザーに見せる。ユーザーは、順位を一瞬で
入れ替える domain の知識を持っていることが多く（「#3 に変更を deploy した
ばかり」）、すでに除外した仮説を知っていることもある。安い checkpoint で、
大きく時間が浮く。ただしここで止まらない。ユーザーが不在なら、自分の
順位で進める。

## Phase 4 — 計測する

各 probe は、Phase 3 の特定の予測に対応していなければならない。変数は
一度に 1 つだけ変える。

tool の優先順：

1. 環境が対応していれば、debugger / REPL での調査。breakpoint 1 つは log
   10 個に勝る。
2. 仮説を見分けられる境界に、的を絞った log を置く。
3. 「全部 log に出して grep する」は決してしない。

すべての debug log に一意の prefix を付ける。例：`[DEBUG-a4f2]`。そう
すれば最後の片付けは grep 1 回で済む。tag のない log は生き残り、tag の
ある log は消える。

perf の分岐。performance の退行では、log はたいてい役に立たない。代わりに
baseline の計測を確立し（timing の harness、`performance.now()`、
profiler、query plan）、それから bisect する。先に測り、あとで直す。

## Phase 5 — Fix と regression test

fix の前に regression test を書く。ただし、それにふさわしい seam がある
ときだけ。

正しい seam とは、test が、call site で実際に起きるとおりの bug の pattern
を通す場所である。使える seam が浅すぎるとき（bug には複数の caller が要る
のに caller が 1 つの test、bug を引き起こした連鎖を再現できない unit
test）、そこに置いた regression test は偽りの安心を与える。

正しい seam が存在しないなら、それ自体が発見である。書き留める。codebase
の architecture が、その bug を固定することを妨げている。報告で指摘し、
seam が回避されるのではなく設計されるようにする。

正しい seam があるなら：

1. 最小化した再現を、その seam での failing test にする。
2. 失敗するのを見る。
3. fix を入れる。
4. 通るのを見る。
5. Phase 1 の feedback loop を、元の（最小化していない）scenario に対して
   実行し直す。

## Phase 6 — 片付ける

完了を宣言する前に必須：

- [ ] 元の再現がもう再現しない（Phase 1 の loop を実行し直す）
- [ ] regression test が通る（または seam がないことを記録してある）
- [ ] `[DEBUG-...]` の計測をすべて取り除いた（prefix を `grep` する）
- [ ] 使い捨ての prototype を削除した（または、はっきり印を付けた debug
      用の場所へ移した）
- [ ] 正しかった仮説を commit / PR の message に書いた。次に debug する人が
      学べるように
