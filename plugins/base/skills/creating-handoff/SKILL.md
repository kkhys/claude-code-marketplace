---
name: creating-handoff
description: 現在の会話を handoff document にまとめ、新しい session が続きをできるようにする。~/.claude/handoffs/ の file か、Notion page の末尾に書く
argument-hint: "[what the next session will do] [Notion page URL]"
disable-model-invocation: true
allowed-tools:
  - mcp__plugin_Notion_notion__*
  - Read
  - Write
  - Glob
  - Bash(mkdir:*)
  - Bash(git:*)
  - Bash(gh:*)
---

# Creating Handoff

現在の会話を要約した handoff document を書き、新しい agent が作業を続け
られるようにする。読み手はこの context を何も持たないので、file は単独で
通じなければならない。ただしこれは通過するための文書で、spec ではない。
再開に足りるだけを書き、ほかの場所にすでにあるものは書かない。

## 次の session

$ARGUMENTS

空なら、次の session は現在の task を続ける。そうでなければ、文書全体を
その焦点に合わせる。次の session が知る必要のあることを、必要な順に書く。

argument に Notion page の URL があれば、書き先が変わる。file を書く代わり
に、Notion MCP の tool でその page の末尾に文書を追加する。共有の workspace
では、作業はこうして session をまたぐ。ユーザーが両方を求めないかぎり、
file は書かない。

## Session の状況

- Timestamp: !`date '+%Y%m%d-%H%M'`
- Repo: !`git rev-parse --show-toplevel 2>/dev/null || echo "not a git repo"`
- Branch: !`git branch --show-current 2>/dev/null`
- Recent commits: !`git log --oneline -5 2>/dev/null`
- PR: !`gh pr view --json number,url,title 2>/dev/null || echo "no PR"`

## 文書の構造

英語で書く。ユーザー自身の要件は、元の言語のまま一字一句引用する。

```markdown
# Handoff: <title>

Written <YYYY-MM-DD HH:mm> from <repo>@<branch> — for: <next-session focus>

## State
<done / in progress / blocked — one line each>

## Decisions
<each with its reason; the rejected alternative in one clause>

## Open questions

## Artifacts
<one path or URL per line: plan file (~/.claude/plans/...), spec, PR,
commits (short sha), branch, gist>

## Environment notes
<commands that worked, what failed and why, gotchas>

## Suggested skills
<`plugin:skill` — when the next agent should invoke it via the Skill tool>

## Next steps
<ordered>
```

ほかの artifact（spec、plan、ADR、issue、commit、diff）にすでに書かれて
いる内容を重複させない。代わりに path や URL で参照し、引用する前に、参照
する path が存在することを確かめる（Read / Glob）。Suggested skills には、
この環境に存在する skill だけを `plugin:skill` の名前で書く。

## 内容の安全

handoff は移動する。別の session へ、別の machine へ、ときには別の人の手へ。
だから半ば公開のものとして扱う。書く前に、下書きに credential、token、
API key、内部の hostname、PII、`.env` の値、database の接続文字列がないか
調べ、それぞれを `<REDACTED>` に置き換える。伏せた値が次の session に
欠かせないように見えるとき、または機密かどうか確信が持てないときは、書く
前にそれを示してユーザーに聞く。

## File を書く

1. `mkdir -p ~/.claude/handoffs`
2. file 名は `<YYYYMMDD-HHmm>-<slug>.md` とし、上の timestamp を使う。slug
   は小文字の ASCII の単語 2〜5 個を hyphen でつないだもので、次の session
   の焦点から取る（焦点が空なら session の話題から）。日本語の話題は、
   ローマ字ではなく短い英単語にする。
3. Write tool で一度だけ書く。

## 報告

日本語で返す。絶対 path または page の URL、文書が扱う内容の 1 行の要約、
伏せたもの（なければ「秘匿情報なし」）、再開の方法：

```
新しいセッションで「~/.claude/handoffs/<file> を読んで続きをやって」（Notion なら「<page URL> の末尾を読んで続きをやって」）と伝えてください。
```
