# Third-party notices

Skills in this marketplace that are ported or adapted from other projects, with
their licenses. Each entry lists the upstream source and the derived files here.

## mattpocock/skills

- Source: https://github.com/mattpocock/skills (commit `068b6e0`)
- License: MIT — Copyright (c) 2026 Matt Pocock
- Derived files:
  - `plugins/base/skills/conflicts/SKILL.md` — from `skills/engineering/resolving-merge-conflicts/SKILL.md`
  - `plugins/base/skills/mode/playbooks/authoring-a-skill.md` — its lever section condenses `skills/productivity/writing-for-agents/SKILL.md` to what neither Anthropic's `skill-creator` nor pstack's playbook says
  - `plugins/base/skills/mode/references/skill-mechanics.md` — from `skills/productivity/writing-for-agents/SKILL-MECHANICS.md`; the sections on frontmatter and substitutions are this project's own, from the Claude Code documentation

```
MIT License

Copyright (c) 2026 Matt Pocock

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## openai/codex

- Source: https://github.com/openai/codex (commit `a770e5b`), skill `.codex/skills/babysit-pr`
- License: Apache-2.0 — Copyright 2025 OpenAI
- Derived files (all modified from the originals):
  - `plugins/base/skills/babysit/SKILL.md` — from `.codex/skills/babysit-pr/SKILL.md`. Keeps the babysitting loop, the fix-vs-rerun ordering, review-comment handling, and the git-safety and final-report checklists; the end of the watch (a merge or a close, with green as a milestone), the Copilot review loop, the one-shot diagnosis mode, and the watcher model (a wait woken by `gh event listen`, with a long-poll fallback) are this project's own.
  - `plugins/base/skills/babysit/references/ci-heuristics.md` — from `.codex/skills/babysit-pr/references/heuristics.md` (branch-related vs flaky classification, decision tree, stop-and-ask conditions)
  - `plugins/base/skills/babysit/references/watcher-output.md` — from `.codex/skills/babysit-pr/references/github-api-notes.md` (the `gh` calls behind the snapshot)
  - `plugins/base/skills/babysit/scripts/pr-watch.sh`, `scripts/snapshot.jq` — snapshot/`actions` model from `.codex/skills/babysit-pr/scripts/gh_pr_watch.py`, reimplemented in bash + jq with a blocking wait (`gh event listen`, or long-polling) instead of a streaming watch process

The upstream `NOTICE` file reads:

```
OpenAI Codex
Copyright 2025 OpenAI

This project includes code derived from [Ratatui](https://github.com/ratatui/ratatui), licensed under the MIT license.
Copyright (c) 2016-2022 Florian Dehau
Copyright (c) 2023-2025 The Ratatui Developers
```

The Apache-2.0 boilerplate notice that upstream applies to its sources:

```
Copyright 2025 OpenAI

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
```

## dietrichgebert/ponytail

- Source: https://github.com/dietrichgebert/ponytail (commit `96608e0`)
- License: MIT — Copyright (c) 2026 DietrichGebert
- Derived file (modified from the original):
  - `plugins/base/skills/mode/playbooks/reviewing-a-pr.md` (its review rules and verdict block sections) — the read-past-the-diff step, the assumed-load line, the concrete-case rule and the problem / fix / if-skipped shape of a finding are adapted from `skills/ponytail-review/SKILL.md`; the verdict block is this project's own
- The always-on coding rules (`AGENTS.md` upstream) are condensed into the `## Code` section of the global `AGENTS.md` in the dotfiles repository, not in this marketplace

```
MIT License

Copyright (c) 2026 DietrichGebert

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## backnotprop/pstack

- Source: https://github.com/backnotprop/pstack (commit `f115ac9`), a mirror of `cursor/plugins/pstack`
- License: MIT — Copyright (c) 2026 Lauren Tan
- Derived files (modified from the originals; the playbooks, principles, tools and the agent are Japanese translations with Cursor-specific terms removed and calls to tools this plugin lacks replaced):
  - `plugins/base/skills/mode/SKILL.md` — the entry-skill shape (restate the goal and the smallest change first, a table that routes to other skills, an autonomy line), the principle index, the list of playbooks, and the rules from the Non-negotiables, Autonomy, Subagents, Writing the reply and Playbooks sections (now in `rules.md`) are adapted from `skills/poteto-mode/SKILL.md`; the table, the official-skills-first rule, the stop line and the message rules are this project's own
  - `plugins/base/skills/mode/playbooks/feature.md`, `bug-fix.md`, `refactoring.md`, `investigation.md` — from the files of the same names in `skills/poteto-mode/playbooks/`. The steps and the Reply are kept; the main agent writes the code instead of a subagent with a named model, the control skills and `/deslop` become the repository's own checks and Claude Code's `run` and `simplify`, and the tail (draft PR, review, babysitting, reflect) is this project's own
  - `plugins/base/skills/mode/playbooks/reflect.md` — the kinds of learning and the six-month test are adapted from `skills/reflect/SKILL.md`; the local log, the summary into a draft PR and the SessionStart reminder are this project's own
  - `plugins/base/skills/mode/principles/*.md` (24 files) — each from `skills/principle-<name>/SKILL.md`, description and body
  - `plugins/base/skills/mode/tools/architect.md`, `blast-radius.md`, `how.md`, `ketchup.md`, `tdd.md`, `unslop.md`, `why.md` — each from `skills/<name>/SKILL.md`. `unslop.md` drops the three rules that apply to English only (7, 17, 19) and keeps the numbers of the rest; `how.md` adds the plain-explanation section, which is this project's own
  - `plugins/base/skills/mode/tools/no-comments.md` — from `skills/no-comments/SKILL.md`
  - `plugins/base/skills/mode/agents/comment-reviewer.md` — from `skills/no-comments/references/comment-sicko.md` (the same text as `agents/comment-sicko.md`)
  - `plugins/base/skills/mode/worker.md` — the rules-for-subagents file read from the first line of a kickoff is adapted from `skills/poteto-mode/worker.md`; the rules themselves are this project's own
  - `plugins/base/skills/mode/playbooks/review-panel.md` — from `skills/interrogate/SKILL.md`: the brief to the adversaries, the rerun-to-verify rule and the report are kept; the arena fan-out becomes a table that picks Claude subagents or external CLIs by repository owner and by change, and the CLI invocations are this project's own
  - `plugins/base/skills/fix-review/references/reply-format.md` — the triage before replying (fix, dismiss, ask), push before the reply cites the commit, a concrete disproof for a dismissal, and never dismissing billing, data, auth or security findings are adapted from `skills/poteto-mode/playbooks/babysit.md` and `skills/poteto-mode/references/bugbot-triage.md`; the badge, the four kinds and the wording are this project's own
  - `plugins/base/skills/mode/playbooks/prototype.md`, `multi-phase-plan.md`, `autonomous-run.md`, `pause-safely.md`, `hillclimb.md`, `runtime-forensics.md`, `trace-forensics.md`, `visual-parity.md`, `eval.md` — from the files of the same names in `skills/poteto-mode/playbooks/`. The steps and the Reply are kept; named models, cloud agents and the control skills are replaced as in the playbooks above, `/loop` is Claude Code's `loop` skill, and the tail from the gate to the watch is this project's own. `autonomous-run.md` adds the four things to settle before a long run and the stop after three stuck iterations, adapted from `docs/guide/07-overnight.md` and `docs/guide/10-recipes-and-pitfalls.md`; `pause-safely.md` fixes the resume note's headings and path, which are this project's own
  - `plugins/base/skills/mode/playbooks/authoring-a-skill.md` — the four steps and the closing paragraph are from `skills/poteto-mode/playbooks/authoring-a-skill.md`; the skill-authoring skill it hands the writing to is Anthropic's `skill-creator`, and the validation commands are this project's own
  - `plugins/base/skills/mode/playbooks/session-pickup.md` — from `skills/poteto-mode/playbooks/session-pickup.md`, with the scope lock, the shared record and the brief of `skills/recall/SKILL.md`
  - `plugins/base/skills/mode/playbooks/perf-issue.md` — from `skills/poteto-mode/playbooks/perf-issue.md`; its last section condenses `skills/benchmark-checklist/SKILL.md`
  - `plugins/base/skills/mode/playbooks/figure-it-out.md`, `correct.md`, `swarm.md`, `arena.md` — each from `skills/<name>/SKILL.md`. `swarm.md` and `arena.md` run Claude Code subagents (workers that write get `isolation: worktree`) in place of cloud agents and named models
  - `plugins/base/skills/mode/playbooks/create-verification-skill.md` — from `skills/create-verification-skill/SKILL.md` and `skills/maintain-verification-skill/SKILL.md`; the feature-map shape of `references/feature-map-example/` is described in a step instead of shipped
  - `plugins/base/skills/mode/playbooks/technical-writing.md` — from `skills/technical-writing/SKILL.md` and `skills/no-prose/SKILL.md`; the rules that apply to English sentences only are left to English titles and subjects
  - `plugins/base/skills/mode/playbooks/sharpen.md` — from `skills/sharpen/SKILL.md` and `skills/reframe/SKILL.md`
  - `plugins/base/skills/mode/playbooks/shipping.md`, `plugins/base/skills/mode/agents/verifier.md` — adapted from `skills/poteto-mode/playbooks/shipping.md`: only a verdict (`PASS`, `PASS+NOTES`, `FAIL`) from an agent that did not write the code counts, green CI and a bot review are not verdicts, a stack lands bottom-up with `git patch-id` deciding whether a verdict survives a rebase, and a merge is read back instead of trusted. The owner check, the list of conditions, the artifact tied to the head, the merge commit and the agent definition are this project's own; the forge choice, auto-merge and the queue watcher are left out
  - `plugins/base/skills/mode/tools/show-me-your-work.md` — from `skills/show-me-your-work/SKILL.md`; `plugins/base/skills/mode/scripts/log.sh` — from `skills/show-me-your-work/scripts/log.sh`, restyled to this repository's shell conventions. The log's fixed path and the session-id lookup of the transcript are this project's own
  - `plugins/base/skills/mode/rules.md` — the rules taken from pstack's entry moved here from `SKILL.md`; the rules about choosing a playbook again, verifying by kind of change, parallel writers in worktrees and the third attempt on a stronger model are adapted from `docs/guide/07-overnight.md`, `09-make-it-yours.md` and `10-recipes-and-pitfalls.md`; the read-before-write table and the compaction rules are this project's own
  - `plugins/base/skills/mode/playbooks/opening-a-pr.md` — the playbook-under-the-entry-skill shape and the PR body (`## Why`, `## What changed`, `## Scope`, `## Tradeoffs`, `## Blast Radius`, `## Verification`, under 40 lines, empty headings dropped) are adapted from `skills/poteto-mode/playbooks/opening-a-pr.md`; the branch, commit, title, draft and stack rules are this project's own

```
MIT License

Copyright (c) 2026 Lauren Tan

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
