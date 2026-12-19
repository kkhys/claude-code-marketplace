---
name: merging-renovate-prs
description: kkhys が owner の repository で、open な Renovate の PR を 1 つずつ merge する。green なら squash、壊れた check は診断して直す。owner が違えば拒否する。
when_to_use: >-
  dependency の PR をまとめて入れたいとき。"renovate の PR をマージして"、
  "〜/pulls を全てマージして"。人が書いた PR の見張りと、失敗した run 1 つの診断
  （どちらも babysitting-pr）は対象外。
argument-hint: "[repository URL or owner/name (default: current directory)]"
allowed-tools:
  - Bash(gh:*)
  - Bash(git:*)
  - Bash(bash:*)
  - Read
  - Edit
  - Grep
  - Glob
  - Skill
---

# Merging Renovate PRs

kkhys が owner の repository で、open な Renovate の PR を 1 つずつ merge する。

## 対象

$ARGUMENTS

空なら、現在のディレクトリの repository。

## guard

何かを一覧にする前に、owner を確かめる：

```bash
gh repo view [<repository>] --json owner,nameWithOwner --jq '"\(.owner.login) \(.nameWithOwner)"'
```

owner は正確に `kkhys` でなければならない。ほかの owner（会社の organization、別 account の下の fork）なら、skill はここで終わる。どの repository かを伝え、この skill はユーザー個人の repository でしか merge しないと伝える。ユーザーがどう言っても、それ以外では merge しない。

repository の中での範囲：author が `app/renovate` の PR。人の PR、submodule の PR、stack には触らず、skip したものとして報告に挙げる。

## snapshot

```bash
gh pr list --repo <owner/name> --state open --limit 100 \
  --json number,title,headRefName,author,isDraft,mergeable,mergeStateStatus,url \
  --jq '[.[] | select(.author.login == "app/renovate")]'
```

PR ごとの CI と merge の状態は、babysitting-pr の watcher が 1 つの snapshot で返す：

```bash
bash "${CLAUDE_SKILL_DIR}/../babysitting-pr/scripts/pr-watch.sh" --pr <url> --once
bash "${CLAUDE_SKILL_DIR}/../babysitting-pr/scripts/pr-watch.sh" --pr <url> --wait --timeout 420   # Bash timeout 450000
bash "${CLAUDE_SKILL_DIR}/../babysitting-pr/scripts/pr-watch.sh" --pr <url> --failed-logs
```

読むのは `ci.is_green`、`ci.failed_checks`、`ci.pending_checks`、`pr.mergeable`、`pr.merge_state_status`、`pr.head_sha`。`terminal`、`blockers`、`actions` は無視する。babysitting の目標を表すもので、この loop の目標ではない。

対象の repository は `renovate.json` で minor と patch の bump を automerge している。open のまま残るのは、たいてい major の bump（automerge が off）か、check が失敗した PR だ。major は green で merge でき、失敗には診断が要る、と見込んでおく。

## loop

PR 番号の小さい順に、1 回の反復で PR を 1 つ扱う。判断のたびに新しい snapshot を取る。

1. 一覧を取ったあとに merge または close された → 数えて次へ
2. `merge_state_status` が `BEHIND` か `DIRTY`、または `mergeable` が `CONFLICTING` → Renovate は自分の branch を rebase する（"Rebasing: whenever PR is behind base branch, or you tick the rebase/retry checkbox"）。`--wait --timeout 420` を 1 cycle 待つ（変化がなければ 7 分で `timed_out: true` が返る）。head SHA が動いていなければ checkbox に check を入れる。`gh pr edit <n> --body-file` で body の `- [ ] <!-- rebase-check -->` を `- [x] <!-- rebase-check -->` に置き換え、もう一度待つ。base を Renovate の branch に merge することも、lockfile を手で解決することも、決してしない。Renovate はどちらも作り直す。手で merge した lockfile こそ、ユーザーが避けるように言った「矛盾」だ
3. check が pending → `--wait --timeout 420`
4. check が失敗 → `--failed-logs` を取り、`${CLAUDE_SKILL_DIR}/../babysitting-pr/references/diagnose-once.md` の「分類する」と「対応する」に従う。bump が原因の失敗（type error、変わった API、bump で古くなった lockfile）は、Renovate の branch に新しい commit を足して直す。Renovate は編集された branch の rebase をやめるが、次にその PR を merge するので問題ない。flaky な失敗は rerun する。本格的な migration が要る major や、bump の範囲外の失敗は、log の抜粋を付けて報告し、open のままユーザーに残す
5. green で、`mergeable` が `MERGEABLE`、`merge_state_status` が `CLEAN` か `UNSTABLE` → merge する。check を確かめた SHA に結び付ける：

   ```bash
   gh pr merge <n> --repo <owner/name> --squash --match-head-commit <pr.head_sha>
   ```

   `gh pr merge` は settings の ask list にあるので、merge のたびに確認が 1 回出る。想定どおりだ。lockfile に触る merge のあとは、残りの PR が `BEHIND` に変わり、手順 2 が処理する
6. open な Renovate の PR がなくなるか、残りがすべてユーザー待ちになったら止まる

## してはならないこと

- `--admin`、`--auto`、`--merge`、`--rebase`。squash なら bump ごとに commit が 1 つになり、PR の title がすでに Conventional Commits の message になっている
- 失敗を消すために PR を close する、`renovate.json` を編集する、`allowedVersions` の pin を足す。どの bump を拒むかはユーザーが決める
- Renovate が開いていない PR に手を出す

## 報告

PR ごとに 1 行：番号、title、結果。結果は、`<sha>` で merge した、直して merge した、rebase を依頼して待っている、理由つきで block されている、のいずれか。そのあとに、範囲外として skip した PR と、ユーザーが決める必要のあることを挙げる。
