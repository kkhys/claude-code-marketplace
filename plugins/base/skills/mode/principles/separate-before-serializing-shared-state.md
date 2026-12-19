# Separate Before Serializing Shared State

当てはまるとき：並行する actor が、同じファイル、branch、key、状態の object に書くかもしれない。

まず、共有の object が 1 つ要るのか、それぞれが独立した事実を公開しているだけなのかを問う。既定は、actor ごとに自分のファイル、key、branch、状態のディレクトリを持たせ、状態を読む場所でだけ合わせることだ。2 つの worker が 1 つの `state.json` にそれぞれの field を書くのも、共有された mutation だ。

書き込み先が 1 つであることが本当の invariant のときだけ、access を構造で直列にする（lockfile、単一の writer、順番の段、compare-and-swap）。指示は並行制御ではない。「lock が要る」は、先に確かめるべき匂いだ。
