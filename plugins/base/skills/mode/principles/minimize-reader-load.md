# Minimize Reader Load

当てはまるとき：たどりにくい code を review する、形を決める。

reader load は、読み手が code を理解するためにしなければならない作業だ。独立した 2 つの軸がある。問いと答えの間でたどる層と、頭に入れておく隠れた状態や変わる状態だ。両方を守る。

- 転送するだけの層をつぶす。caller が 1 つの wrapper、2 つ目の実装がない adapter、素通しの method。inline する。
- 状態の scope を縮める。mutation より戻り値、field より local、module の状態より field、global より module の状態。同期させずに導出する。
- invariant は境界で 1 回だけ名付け、使う側ごとには書かない。

判定：初めての読み手が「X はどこから来るか」「何が X を変えられるか」に 30 秒以内で答えられるか。答えられないなら、層を削るか状態を削る。
