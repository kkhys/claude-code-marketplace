# Trace forensics

成果物からの診断はあなたのもの。branch も commit も PR も作らない。パスはどれも入口のスキルのディレクトリから。

動いている process を計装する `playbooks/runtime-forensics.md` とは別だ。ここでは、取られた記録がすでにある。成果物は固定のデータで、読むものだ。走らせ直さない。道具は汎用のものにする。cpuprofile と `.json.gz` には DevTools か trace の parser、spindump には text editor、heapsnapshot には heap の道具。

1. 形式を見分け、合う道具で読み込む。1,000 行を超える成果物は subagent に解析させ、本体には縮めた所見だけを置く（`principles/guard-the-context-window.md`）。
2. 生の成果物を、問い合わせられる形に変える。trace や heap snapshot を sqlite に入れ、sample、frame、node ごとに 1 行にする。読む前に、この形にする。
3. 原因まで絞る。時間をいちばん多く持つ frame を問い合わせ、call tree を hot path までたどる。leak なら、漏れた object から GC root まで retainer chain を追う。spindump なら、CPU に張り付いているか block されている thread と、その待ちの理由を見つける。
4. source に帰す。hot な frame を、成果物自身の symbol で、ファイル、symbol、行に対応させる。source に対応しない frame は、まだ診断ではない。symbol を解決するか、成果物が持っていないとはっきり書く。
5. 対になる記録（直す前と後）があれば、2 つを diff して確かめる。なければ、所見は確かめた原因ではなく、成果物が支えるいちばん強い仮説だと書く。
6. 出典つきの診断を返す。頼まれない限り直さない。原因が分かったら、`playbooks/bug-fix.md` か `playbooks/perf-issue.md` に渡す。並べ方は 1 行にする：`並べ方: n/a、読み取りだけの調査`。

報告：成果物とその形式、縮めた所見、source の位置、成果物のパス、対になる記録で確かめられたか。
