# Type System Discipline

当てはまるとき：型を設計する、関数の signature を review する、静的型付けの言語で code を書く。

あり得ない状態、取り違えた primitive、扱い漏れた variant を、compiler に拒否させる。

- 意味を持つ primitive に brand を付ける。2 つの引数が同じ primitive 型で意味が違うなら、それぞれに自分の型を与える。作るときに 1 回だけ validate する。
- 外部のデータは、parse するまで型がない。JSON、RPC の payload、CLI の引数、設定、環境変数、DB の行は、境界の parse 関数を通し、その関数が型のある model を返す。
- 型は、権威のある schema から導く。schema のファイルが形を所有しているなら、並行する型を手で書かず、そこから導く。
