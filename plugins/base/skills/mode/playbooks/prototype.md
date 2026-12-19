# Prototype

設計の判断はあなたのもの。code はそうではない。prototype は使い捨ての道具で、本当の実装は `playbooks/feature.md` が行う。branch も commit も PR も作らない。パスはどれも入口のスキルのディレクトリから。

`principles/laziness-protocol.md` の「最小の変更」と、検証の厳しさが逆になる、ただ 1 つの手順書だ。磨くより速さを取る。code の質は問わない。計画もしない。厳しくするのは、正しい設計を安く選ぶことだ。頼まれていない案も出し、やり方を捨てて別のやり方を試す。

1. この prototype が下す判断を決める。どの layout か、どの操作か、どの密度か。実験で決まる分かれ道なら、どの振る舞い、timing、やり方か。判断がなければ prototype は作らず、`playbooks/feature.md` に回す。
2. 設計の余地が広いときは参考を集める。先行例を探し、theme、配色、layout をまとめて見せ、作る前にユーザーに方向を選んでもらう。方向が決まっているなら飛ばす。
3. 本番の source から離した scratch のディレクトリ（repository の外。`mktemp -d` で作る）に、使い捨てで作る。見た目の判断なら、素の HTML/CSS/JS か、その案を描けるいちばん軽い構成にし、依存は CDN から取り、hot reload のある dev server で動かす。振る舞いや timing の判断なら、その問いを動かす最小の script にする。本番の framework、test、抽象は使わない。
4. 案を比べるときは、1 つの切り替え（ボタンか key）の後ろに並べ、案ごとに label を付ける。`principles/exhaust-the-design-space.md` を安く行う形だ。
5. 合う面で確かめる。見た目の判断なら、`run` スキルを Skill tool で呼び、案ごとに screenshot を撮り、操作を実際に動かす。振る舞いや timing の判断なら、決めようとしているものそのものを観察する。timing を log に出す、出力を表示する、描画を見る。ここでは assertion ではなく観察が test だ。
6. 案、tradeoff、推奨を示す。出力は判断と使い捨ての成果物で、出荷できる code ではない。選んだ方向を `playbooks/feature.md` に渡す。形を決めるなら `tools/architect.md` に渡す。

報告：試した案、証拠（見た目の判断なら screenshot、振る舞いの判断なら観察した出力や timing）、tradeoff、推奨、scratch のパス。prototype は使い捨てだとはっきり書く。
