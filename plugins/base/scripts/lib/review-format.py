#!/usr/bin/env python3
"""Check and normalize the text of a review before it is posted to GitHub.

The rules are the ones in skills/mode/playbooks/review-format.md and
skills/fixing-review-comments/references/reply-format.md. Missing blank lines
are added (running the result through again changes nothing); everything else
that breaks a rule is reported and nothing is printed, so the caller posts
nothing.

    review-format.py review <payload.json>    # {body, comments: [{path, line, body}]}
    review-format.py replies <payload.json>   # {replies: [{thread_id, body}]}

Prints the payload with every body normalized and a `badged` flag: on a review
when the summary carries a badge line outside its folds and every comment opens
with one, on each reply when it opens with a Claude Code badge. A badge names
the agent behind the text, so the caller may leave out its own attribution
marker for a badged body.
"""

import argparse
import json
import re
import sys

BADGE = re.compile(r"!\[[^\]]*\]\(https://img\.shields\.io/badge/([^)?\s]+)[^)\s]*\)")
FENCE = re.compile(r"^\s*(```|~~~)")
HEADING = re.compile(r"^(#{1,6})\s")
TABLE_ROW = re.compile(r"^\s*\|.*\|\s*$")
NESTED_BULLET = re.compile(r"^(\t+| {2,})([-*+]|\d+[.)])\s")
BOLD = re.compile(r"\*\*[^\s*][^*]*\*\*|__[^\s_][^_]*__")
INLINE_CODE = re.compile(r"`[^`]*`")
LINK = re.compile(r"!?\[[^\]]*\]\([^)]*\)")
BARE_URL = re.compile(r"https?://\S+")
LIST_MARKER = re.compile(r"^\s*([-*+]|\d+[.)])\s+")
SENTENCE_END = re.compile(r"[。！？!?]+|\.(?=\s|$)")

# The right-hand side of a badge, by where the badge stands.
VERDICTS = {
    "body": {"approved", "needs fix", "commented"},
    "comment": {"needs fix", "question", "optional"},
    "reply": {"fixed", "no change", "deferred", "question"},
}
MAX_BODY_LINES = 12
MAX_SENTENCES = {"comment": 4, "reply": 2}
# Per review: a question is something not yet verified, an optional is a remark
# that does not block approval. More of either is a review that was not finished.
MAX_COMMENTS = {"question": 2, "optional": 1}

# The one name a reply badge may carry in place of the marker. It is what
# is_agent_reply in unresolved-threads.jq looks for, so a reply under any other
# name keeps the marker and is still recognized as answered.
REPLY_AGENT = "Claude Code"

BLANK_BEFORE = {"badge", "heading", "details", "details-start", "details-end"}
BLANK_AFTER = {"badge", "aside", "heading", "details", "summary", "details-end"}


def badge_parts(path):
    """`Claude_Code-needs_fix-d73a49` -> (`Claude Code`, `needs fix`); Nones when not name-verdict-color."""
    parts = path.replace("--", "\0").split("-")
    if len(parts) != 3:
        return None, None
    return tuple(
        part.replace("\0", "-").replace("__", "\0").replace("_", " ").replace("\0", "_") for part in parts[:2]
    )


def count_sentences(line):
    text = INLINE_CODE.sub("", line)
    text = LINK.sub("", text)
    text = BARE_URL.sub("", text)
    text = LIST_MARKER.sub("", text)
    return sum(1 for part in SENTENCE_END.split(text) if re.search(r"\w", part))


def check(text, kind):
    """Return (normalized text, violations, verdicts of the signing badge line, badged)."""
    violations = []
    rows = []  # (role, line)
    in_fence = False
    in_details = False
    awaiting_summary = False
    body_lines = 0
    sentences = 0
    badge_lines = []  # (index into rows, folded, [(name, verdict)])

    for number, raw in enumerate(text.replace("\r\n", "\n").strip("\n").split("\n"), start=1):
        line = raw.rstrip()
        role = "text"
        if in_fence or FENCE.match(line):
            if FENCE.match(line):
                in_fence = not in_fence
            role = "code"
        elif not line:
            role = "blank"
        elif BADGE.search(line):
            if BADGE.sub("", line).strip():
                violations.append(f"line {number}: a badge line holds other text; put the badges on a line of their own")
            else:
                line = " ".join(match.group(0) for match in BADGE.finditer(line))
                role = "badge"
                badges = [badge_parts(match.group(1)) for match in BADGE.finditer(line)]
                badge_lines.append((len(rows), in_details, badges))
                for _, verdict in badges:
                    if verdict not in VERDICTS[kind]:
                        allowed = ", ".join(sorted(VERDICTS[kind]))
                        violations.append(f"line {number}: badge verdict {verdict!r} is not one of: {allowed}")
        elif line.strip() == "(aside)":
            role = "aside"
        elif line.lstrip().startswith("<details"):
            in_details = True
            awaiting_summary = "<summary" not in line
            role = "details-start" if awaiting_summary else "details"
        elif "</details>" in line:
            in_details = False
            role = "details-end"
        elif awaiting_summary and "<summary" in line:
            awaiting_summary = False
            role = "summary"
        else:
            heading = HEADING.match(line)
            if heading:
                role = "heading"
                if heading.group(1) != "##":
                    violations.append(f"line {number}: only ## headings are allowed")
            elif TABLE_ROW.match(line) and not in_details:
                violations.append(f"line {number}: a table outside <details>")
            elif NESTED_BULLET.match(line):
                violations.append(f"line {number}: a nested list item")
            if BOLD.search(INLINE_CODE.sub("", line)):
                violations.append(f"line {number}: bold text")

        folded = in_details or role in {"details", "details-start", "summary", "details-end"}
        if not folded and role not in {"blank", "badge", "heading"}:
            body_lines += 1
            if role == "text":
                sentences += count_sentences(line)
        rows.append((role, line))

    if kind == "body" and body_lines > MAX_BODY_LINES:
        violations.append(
            f"{body_lines} lines outside <details> (limit {MAX_BODY_LINES}, headings and badge lines not counted); cut or fold the rest"
        )
    if kind in MAX_SENTENCES and sentences > MAX_SENTENCES[kind]:
        violations.append(
            f"{sentences} sentences outside <details> (limit {MAX_SENTENCES[kind]}); cut or fold the rest"
        )

    out = []
    after = False
    for role, line in rows:
        if role != "blank" and out and out[-1] and (after or role in BLANK_BEFORE):
            out.append("")
        out.append(line)
        after = role in BLANK_AFTER

    if kind == "body":
        signing = next((badges for _, folded, badges in badge_lines if not folded), [])
    else:
        lead = [index for index, (role, _) in enumerate(rows) if role not in {"blank", "aside"}][:1]
        signing = next((badges for index, _, badges in badge_lines if [index] == lead), [])
    badged = bool(signing) and (kind != "reply" or any(name == REPLY_AGENT for name, _ in signing))
    return "\n".join(out), violations, [verdict for _, verdict in signing], badged


def check_review(payload):
    errors = []
    all_badged = True
    counts = dict.fromkeys(MAX_COMMENTS, 0)

    body = payload.get("body")
    if isinstance(body, str) and body.strip():
        payload["body"], violations, _, badged = check(body, "body")
        errors += [f"body: {violation}" for violation in violations]
        all_badged = all_badged and badged
    else:
        all_badged = False

    for index, comment in enumerate(payload["comments"]):
        comment["body"], violations, verdicts, badged = check(comment["body"], "comment")
        where = f"comments[{index}] ({comment.get('path')}:{comment.get('line')})"
        errors += [f"{where}: {violation}" for violation in violations]
        all_badged = all_badged and badged
        for verdict in counts:
            counts[verdict] += verdict in verdicts

    for verdict, count in counts.items():
        if count > MAX_COMMENTS[verdict]:
            errors.append(f"{count} {verdict} comments (limit {MAX_COMMENTS[verdict]} per review)")
    payload["badged"] = all_badged
    return errors


def check_replies(payload):
    errors = []
    for index, reply in enumerate(payload["replies"]):
        reply["body"], violations, _, reply["badged"] = check(reply["body"], "reply")
        errors += [f"replies[{index}] ({reply.get('thread_id')}): {violation}" for violation in violations]
    return errors


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("kind", choices=["review", "replies"])
    parser.add_argument("payload", help="path of the payload JSON")
    args = parser.parse_args()

    with open(args.payload, encoding="utf-8") as file:
        payload = json.load(file)
    errors = check_review(payload) if args.kind == "review" else check_replies(payload)
    if errors:
        for error in errors:
            print(error, file=sys.stderr)
        return 1
    json.dump(payload, sys.stdout, ensure_ascii=False)
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
