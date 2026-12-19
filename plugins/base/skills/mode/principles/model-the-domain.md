# Model the Domain

当てはまるとき：状態を持つ logic を書く。code の分岐が多い、または形についての同じ仮定をファイルをまたいで繰り返している。

domain は、条件分岐に散らさず、data structure に埋め込む。正しい構造は、不正な状態を表現できなくし、分岐を消す。

散らばった boolean や phase の check の代わりに state machine を、ばらばらの引数の代わりに型のある model を、ファイルをまたぐ分岐の代わりに map、registry、discriminated union を、場当たりの mutation の代わりに reducer を使う。access pattern が求めるなら、index、queue、正規化した collection を使う。

無理に当てはめない。形が明らかで、局所的で、育ちそうにないなら、退屈な code のままにする。分岐も不正な状態も減らさずに間接を足す抽象は疑う。

これを飛ばした徴候：if/else の連なりに分岐をもう 1 つ足す feature、1 つ目と同期していなければならない 2 つ目の boolean。
