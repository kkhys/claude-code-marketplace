# 複数の段、複数の PR の計画

計画はあなたのもの。code はそうではない。計画は、持ち主が box を 1 つずつ実行し、ユーザーが証拠から監査する checklist だ。計画が成果物で、実装はしない。branch も commit も PR も作らない。パスはどれも入口のスキルのディレクトリから。

1. 変更が 1〜2 ファイルで、やり方が明らかなら、計画は作らない。そう伝えて止まる。
2. 未決の点は、書く前に `playbooks/prototype.md` で決める。ユーザーに聞くのは、走らせても決まらない product や好みの判断だけ。中身のない計画だけを `playbooks/review-panel.md` にかけない。code のない計画への反論は、起きない risk を作り出す。作ったものを review する。
3. 計画のファイルを書く。置き場は `${XDG_STATE_HOME:-$HOME/.local/state}/base-mode/plans/<owner>-<repository>-<主題を英語の kebab-case で 2〜4 語>.md`。書く前にそのディレクトリを見て、同じ主題の計画がすでにあれば、新しく作らずにそれを直す。
   - 冒頭に、何が変わるか、着地の順に並べた PR の id、依存の graph を書く。graph は、どの PR が独立で default branch から分かれるか、どれがどれを待つか、それぞれが触ってよいファイルを示す。
   - そのあと PR ごとに 1 節。1 つの PR は、自分の証拠を持つ 1 つの変更だ（`principles/sequence-verifiable-units.md`）。各節に checkbox を置く：依存するもの、編集するファイル、作る 1 つの変更、目に見える結果、検証。
4. test だけでは検証として足りない。PR が検証済みになるのは、unit、live、perf の box がすべて check されたときだけだ。live の box は、具体的な scenario と合格の述語で、本物の面を動かす。perf の box は、metric、測り方、先に測った default branch の baseline、不合格になる数値を名指しする。操作を変える PR は、merge の前にユーザーの review を待つ。
5. 計画のパスを返して止まる。実行は、ユーザーのはっきりした go で始まる。go が出たら、PR ごとに `playbooks/feature.md`、`playbooks/bug-fix.md`、`playbooks/refactoring.md` のどれかで進め、互いに独立した PR が 3 つ以上あれば `playbooks/swarm.md` を読む。実行の途中で計画を変えたら、計画のファイルを直し、変えた PR に、何をなぜ変えたかをアーティファクト `decisions` として置く（`playbooks/opening-a-pr.md` の「証拠」）。

報告：計画のパス、PR の id とその依存、review を待つ PR、まだ証明されていないこと。
