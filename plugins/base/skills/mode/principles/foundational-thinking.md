# Foundational Thinking

当てはまるとき：logic を書く前。中心の型と data structure を選ぶ、土台と feature の順番を決める、並行する actor が何を共有するかを問う。

logic を書く前に、データの形を正しくする。中心の型を早く定義し、すべての access pattern をたどり、支配的な経路に合う構造を選ぶ。data structure が正しければ、下流の code は自明になる。DRY にするのは構造で、すべての行ではない。

actor の間で状態を共有する前に、別の actor が同時にそれを変えたら何が起きるかを問う。答えが「何も起きない」でなければ、分離する。

土台を先に作る。あとの段すべてを助けるもの（CI、test、共有の型）は、dead code を消したあと、最初に置く。commit は小さく、目的を 1 つにする。
