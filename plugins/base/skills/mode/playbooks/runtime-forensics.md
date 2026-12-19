# Runtime forensics

診断はあなたのもの。動いている process を計装する。source から理屈を立てない。成果物は出典つきの診断で、修正ではない。branch も commit も PR も作らない。パスはどれも入口のスキルのディレクトリから。

1. 合う面で、生きた signal を取る。`run` スキルを Skill tool で呼び、その repository の CLAUDE.md にある確認方法で実際に動かす。回り続ける process なら CPU profile、leak なら heap snapshot、見た目の乱れなら browser の trace。推測ではなく、本物の成果物を取り、ファイルに書き出す。
2. 成果物を決め手まで縮める。hot path にいる関数、漏れた object から GC root までの retainer chain、入力なしで回っている loop。1,000 行を超える成果物は subagent に解析させ、本体には縮めた所見だけを置く（`principles/guard-the-context-window.md`）。
3. 信じる前に、仕組みを証明する。動いている process に計装を差し込むか、reload せずに生きた code を書き換えて、仮説を安く確かめる。
4. 所見を source に戻す。ファイル、symbol、確保や予約をしている行。
5. 並べ方は 1 行にする：`並べ方: n/a、読み取りだけの調査`。

報告：取った signal、縮めた所見、仕組みをどう証明したか、source の位置、成果物のパス。頼まれない限り直さない。原因が分かったら、`playbooks/bug-fix.md` か `playbooks/perf-issue.md` に渡す。
