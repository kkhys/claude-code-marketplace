# No comments

`base:comment-reviewer` を起動し、受け入れた指摘に対応する。

comment-reviewer の新しい目に従う。

## 範囲

呼び出し元が渡したファイルか diff を使う。なければ、base branch（既定は `main`）に対する branch の diff を使う。変更を commit してあれば `git diff <base>...HEAD` で作る。元からある無関係の未 commit の差分（submodule の pointer など）を範囲に混ぜないためだ。自分の変更がまだ commit されていないときだけ、working tree も含める（`git diff <base>`）。渡すのは差分の範囲だけだ。agent は shell を持たないので、diff はファイルに書き出し（`> <file>`）、そのパスで渡す。ユーザーが貼った code も、差分に入れば同じ範囲に入る。そこだけ編集を止める指示は付けず、消したものと直したものを報告に並べる。

## 手順

1. Agent tool を `subagent_type: "base:comment-reviewer"` で起動する。kickoff は、入口の決まりどおり `worker.md` を読ませる行で始め、範囲を渡す。その agent の決まりは書き直さない。`base:comment-reviewer` が登録されていなければ、`general-purpose` の subagent に `agents/comment-reviewer.md` を読ませ、そのとおりに動くよう頼んで、範囲を渡す。
2. 報告と diff を検分する。次のものは退ける。アプリの code の書き換え、範囲の外への変更、例外に当たる comment の削除、理由を取り違えた `MUST KILL`、意図して残した code を有罪として扱う印。自分たちの code の驚きに付いた、形を直す印は、対応する対象のままにする。その comment は戻さない。残す判断が生き延びるのは、自分たちに変えられないものについての comment だという証明があるときだけ。範囲の中の lint と TypeScript の抑制に見落としがないかを調べる。正しさや安全を守る抑制は、対応する `MUST KILL` のままにする。削除を戻すのは、例外にそのまま当たり、範囲の中に証明があるときだけ。根拠の薄い `IMPORTANT` や `do not remove` の削除や保持を受け入れる前に、その symbol をたどるか、`tools/why.md` で経緯を読む。削除があいまいなら、戻さない。保持が反証されたか、まだあいまいなら、消す。ただし外の決まりについての `REVIEW` の保持は、誰かがその決まりを確かめるまで残し、未了として報告する。退けた報告は、変更を戻し、失敗の内容を名指しして 1 回だけやり直させる。やり直しも退けるなら、退けた指摘だけを戻して未了として報告し、受け入れた指摘で先へ進む。
3. 受け入れた些細な印は、直接直す。死んだ経路を消す、引数を落とす、本物の API を使う。形を決める必要のある修正が 1 つでもあれば、受け入れた印の全体と周りの code に対して `tools/architect.md` を 1 回行う。sketch で止める。architect が形を決め、4 が実装する。
4. 範囲の中で、root cause を直す最小の修正を実装する。名指しされた回避策はすべて取り除く。root cause が範囲の外にあるなら、範囲の中の最小の修正を入れ、残りを未了として報告する。`principles/fix-root-causes.md` と `principles/redesign-from-first-principles.md` は意図の導きにだけ使う。どちらも、囲いを広げることも、囲いの外の同じ問題を直すことも許さない。症状への guard を継ぎ足さない。
5. 制約の comment とは、`do not remove`、`do not change wording`、`talk to X before changing` のように、「消すな」「変えるな」と言う comment だ。自分たちに変えられないものについての保持は、そのまま残す。それ以外には、範囲の中でいちばん安い型、実行時の check、test、CI の lint への置き換えを提案する。すでに型や test がその制約を守っているなら、それを名指しする。対話中は、ユーザーの承認を待つ。無人の実行と eval では、呼び出し元の事前の承認が要る。承認されたら、置き換えてから comment を消す。承認がなければ、comment を消し、その制約を未了として報告し、範囲の外の作業を sketch する。
6. 報告する。消した数、戻した comment、`REVIEW` で残した comment と残した理由、やり直し、architect の sketch、直した箇所、置き換えの提案、置き換えたもの、強制されていない制約、そのほかの未了の作業。
