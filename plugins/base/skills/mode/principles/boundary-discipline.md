# Boundary Discipline

当てはまるとき：validation、error handling、framework の adapter をつなぐ。

validation、型の絞り込み、error handling は、データがシステムの境界（CLI の引数、設定ファイル、外部 API、network）を越える場所で行う。内側では型を信頼する。再 validation も、余分な nil check もしない。生のデータは境界で domain の型に parse し、transport や framework の型を公開の面に出さない。business logic は framework に依存しない純粋な関数に置く。それを呼ぶ殻は薄くする。

判定は 2 つ。

- このデータは今、境界を越えているか。越えていないなら、その validation は余分だ。
- これは、殻が呼ぶだけの純粋な関数にできるか。できるなら切り出す。
