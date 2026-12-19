# Laziness Protocol

当てはまるとき：refactoring する、diff の大きさを見積もる、抽象や層や signal の引き回しを足したくなった。

削除と、問題を解く最小の変更に寄せる。

- 判断をまとめる。同じ選択を何か所にも繰り返さない。single source of truth の後ろに置き、結果を単純な flag として渡す。
- diff を最小にする。問題を解く最小の変更をする。行数の少なさは「elegant」な boilerplate に勝る。
