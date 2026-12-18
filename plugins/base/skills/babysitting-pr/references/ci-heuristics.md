# CI Failure Heuristics

snapshot に `diagnose_ci_failure` があるときに読む。branch が持ち込んだ regression と、
branch とは関係のない noise を見分けることが大事なのは、正しい対応がそれぞれ
正反対だからだ。

## まず証拠を取る

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/pr-watch.sh" --failed-logs
```

head SHA で失敗したすべての job の log の末尾を、ISO の timestamp と job 後の
cleanup 部分を取り除いて出力する。生の Actions の log は、git config と runner の
決まり文句が 20 行ほど続いて終わるので、そのままだと失敗の箇所が押し出される。
`gh run view --log-failed` ではなく job ごとの log endpoint を使っている。
前者は workflow の run 全体が終わるまで空のままだ。だから、15 分かかる run の
30 秒目で失敗した job を、14 分後ではなくすぐに診断できる。

末尾より多く見たいとき: `gh api repos/<owner>/<repo>/actions/jobs/<job-id>/logs`。

check の名前だけで分類してはならない。「ShellCheck failed」は、branch が触った
ファイルの本物の違反かもしれないし、shellcheck を install できなかった runner かも
しれず、対応は正反対になる。失敗したファイルを
`git diff origin/<base>...HEAD --name-only` と突き合わせる。

## コードで直す (branch-related)

失敗が、branch の変えたものを指している。触ったファイルの compile / typecheck / lint の
error、変更した領域の決定的な test の失敗、意図した output の変更による snapshot の
不一致、PR の中の build や CI 設定の変更が決定的に失敗している場合がそうだ。

## rerun する、patch しない (flaky or unrelated)

証拠が branch の外を指している。依存の取得の timeout、runner の provisioning の失敗、
GitHub Actions の infrastructure の error、外部 service の障害や rate limit、
branch が触っていない test の非決定性がそうだ。

無関係な失敗を green にするために test、依存の pin、CI 設定、timeout を編集すると、
diff が目的と合わない PR になり、ほかの誰かが見るべき問題を埋めてしまう。
予算の範囲で rerun するか、止まって報告する。

## Decision tree

1. PR が merge または close された → 止まる。
2. 失敗した check がある:
   - 何かを決める前に、失敗した job の log を取る。
   - ほかの check がまだ pending のうちに job が失敗した → その job をいま診断する。
   - branch-related → 直して commit し、push して見張りを続ける。
   - flaky / unrelated で、その SHA の check がすべて terminal → `--retry-failed`。
   - flaky / unrelated で、check がまだ pending → 待つ。rerun すると実行中の job と
     競合する。
   - rerun の予算切れ (head SHA ごとに 3 回) → 止まって、続いている失敗を、理由が
     分かる log の抜粋とともに報告する。
3. 本当にあいまい → 手で 1 回だけ診断を試み (コマンドが安ければ local で再現する)、
   そのうえでどちらかに決める。同じ失敗に対して、直すことと rerun することを
   行き来しない。
4. review feedback は rerun より優先する。review の修正は head SHA を置き換え、
   どのみち CI を走らせ直す。

## 押し進めずに止まって尋ねる

snapshot がすでに報告する blocker のほかに、修正そのものが自分のすることでないときも
止まる。依存の upgrade が要る、PR の範囲の外の変更が要る、ユーザーが持っている
infrastructure (self-hosted runner、外部の credential) の中にある、という場合だ。
