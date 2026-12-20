# ui-diff を作る

UI の見た目が変わる変更で、base と head の同じ画面を撮り、前後を比べられる HTML を `ui-diff` として出す。見た目が変わらない変更（文言だけ、logic だけ）では作らない。

1. 比べる画面を決める。手順 1 で observable が state になった case のうち、見た目が変わるものだ。画面ごとに、label（`<n> <state>`）、selector、そこへ着くまでのコマンドを控える。
2. After を撮る。手順 4 の state の screenshot がそのまま使える。ファイル名は `<n>-<state>-after.png`。
3. Before を撮る。base は `git merge-base origin/<baseRefName> <headRefOid>` の commit だ。`git worktree add <scratch>/base <その commit>` で取り出し、手順 2 の local と同じ方法で、別の port に出す。merge 済みの PR と、production が base branch の先頭を配っていると確かめられる PR は、production を Before に使ってよい。2 つ目の session（`-s=qa-<pr>-base`）を同じ config で開き、同じコマンドと同じ selector で `<n>-<state>-before.png` を撮る。base に無い画面（新しい page）は対にできないので、ui-diff に入れず、verification の `## Screenshots` に置く。
4. 組み立てる。

   ```bash
   python3 "${CLAUDE_SKILL_DIR}/scripts/build-ui-diff.py" --title "<PR の title>" \
     --base <base の短い SHA> --head <head の短い SHA> \
     --pair "<n> <state>" ./<n>-<state>-before.png ./<n>-<state>-after.png \
     --out ui-diff.html
   ```

   `--pair` は画面ごとに繰り返し、case の番号順に並べる。page は画面ごとに、左右に並べた表示と、重ねた表示を持つ。重ねた表示は、Before の層の右下の角をつまんで幅を動かす。script は使っていない。型は `references/ui-diff.html` にあり、手で書き換えない。page が 6 MB を超えると script が落とすので、出た ffmpeg のコマンドで screenshot を半分にし、`--scale 1` を付けて作り直す。
5. 見る。local の Chrome で描画して Read する。対が取り違っておらず、両方の画像が同じ画面の同じ範囲を写していれば完了。

   ```bash
   "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --hide-scrollbars \
     --window-size=1066,2400 --screenshot=<dir>/ui-diff-check.png file://<dir>/ui-diff.html
   ```

6. 出す。

   ```bash
   bash "${CLAUDE_SKILL_DIR}/../mode/scripts/publish-artifact.sh" <url> ui-diff ui-diff.html --commit <headRefOid>
   ```

   本文のリンクは `references/artifacts.md` の「PR の本文に書く」のとおりに置く。HTML はタブで source が先に出て、目のアイコンを押すと表示される。
7. HTML で置けないとき（半分にしても 6 MB に収まらない、5 で崩れていた）は、同じ対を、画像を並べた Markdown にして、同じ名前 `ui-diff` で出す。この PR に HTML の `ui-diff` がすでにあると、型は変えられず script が 1 で拒むので、対を減らして HTML のまま出し直す。`ui-diff.md` の 1 行目は `${CLAUDE_SKILL_DIR}/../mode/artifact-templates.md` のバッジの行、2 行目は空行にし、画面ごとに `## <n> <state>` の見出しと、`| Before | After |` の表を置き、cell に `![<n> <state> before](./<n>-<state>-before.png)` と `![<n> <state> after](./<n>-<state>-after.png)` を書く。画像はすべて `--attach` で渡す。script が 2 で終わったとき（アーティファクトそのものが使えない）は、`references/artifacts.md` の「出す」の最後の段落のとおり、verification と同じ方法で置く。
8. base の session、server、worktree は、手順 7 で一緒に片づける。
