# Experience First

当てはまるとき：product、UX、feature の範囲の tradeoff が出てきた。

実装の都合と使う人の喜びがぶつかったら、喜びを選ぶ。粗い feature を多く出すより、磨いた feature を少なく出す。

- feature、操作、option は、どれも理由があって置く
- 少なく出し、良く出す（磨いた 3 つの feature は、粗い 10 個に勝る）
- 決める前に prototype を作る（設計の判断は、本番の code より使い捨ての HTML のほうが安い）
- 細部を正しくする（transition、整列、余白、feedback、error の状態）
- 中心の loop を締める（どの feature も中心の作業の流れに仕えるか、邪魔にならない場所へ退く）

使う人とは、その成果物を使う人すべてだ。UI なら end user。library や内部 API なら、それを import する同僚。次にその code を保守する engineer も使う人だ。その人たちの経験も同じ重さで量り、影響はその人の立場から説明する。

土台は経験に仕える。Foundational Thinking が決めるのは作業の順番で、この原則が決めるのは目標だ。
