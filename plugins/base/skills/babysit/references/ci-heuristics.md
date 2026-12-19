# CI Failure Heuristics

snapshot に `diagnose_ci_failure` があるときと、1 回だけの診断（`diagnose-once.md`）で読む。branch が持ち込んだ regression と、branch に関係のない noise を見分ける。正しい対応が正反対だからだ。

## まず証拠を取る

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/pr-watch.sh" --failed-logs
```

head SHA で失敗したすべての job について、log の末尾を出力する（timestamp と job 後の cleanup は取り除いてある）。job ごとの log endpoint を使うので、run 全体が終わる前でも読める。`gh run view --log-failed` は run が終わるまで空のままだ。

末尾より多く見たいとき：`gh api repos/<owner>/<repo>/actions/jobs/<job-id>/logs`

check の名前だけで分類しない。「ShellCheck failed」は、branch が触ったファイルの本物の違反かもしれず、shellcheck を install できなかった runner かもしれない。失敗したファイルを `git diff origin/<base>...HEAD --name-only` と突き合わせる。

- branch-related（失敗が、branch の変えたものを指している）→ code で直す
- flaky / unrelated（依存の取得、runner、infrastructure、外部 service、branch が触っていない test の非決定性）→ 予算の範囲で rerun するか、止まって報告する。diff は PR の目的だけを運ぶ。無関係な失敗のために test、依存の pin、CI 設定、timeout を編集すると、ほかの誰かが見るべき問題が埋もれる

## decision tree

1. PR が merge または close された → 止まる
2. 失敗した check がある：
   - ほかの check がまだ pending のうちに job が失敗した → その job をいま診断する
   - branch-related → 直して commit し、push して見張りを続ける
   - flaky / unrelated で、その SHA の check がすべて terminal → `--retry-failed`
   - flaky / unrelated で、check がまだ pending → 待つ。rerun すると実行中の job と競合する
   - rerun の予算切れ（head SHA ごとに 3 回） → 止まる。続いている失敗を、理由が分かる log の抜粋とともに報告する
3. 本当にあいまい → 手で 1 回だけ診断を試み（コマンドが安ければ local で再現する）、そのうえでどちらかに決める。同じ失敗で、直すと rerun するを行き来しない
4. review feedback は rerun より優先する。review の修正は head SHA を置き換え、どのみち CI を走らせ直す

## 押し進めずに止まって尋ねる

snapshot がすでに報告する blocker のほかに、修正そのものが自分の仕事でないときも止まる。

- 依存の upgrade が要る
- PR の範囲外の変更が要る
- ユーザーが持つ infrastructure（self-hosted runner、外部の credential）の中にある
