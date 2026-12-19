# Migrate Callers Then Delete Legacy APIs

当てはまるとき：古い caller が残っているところに、新しい内部 API を入れる。

互換の層を残さず、caller の移行と古い API の削除を同じ波で行う。

- test は新しい契約を assert するように直し、refactoring 前の実装の詳細を守っているだけの test は消す

この原則が成り立つ条件：

- 後方互換に依存する外部の利用者がいない
- project が、足並みをそろえた破壊的変更を吸収できる
- 新しい API が、単純化や refactoring の取り組みの一部である
