#!/usr/bin/env python3
"""Build the ui-diff artifact: one HTML page of before/after screenshot pairs.

The page comes from references/ui-diff.html. Images are embedded as data:
URLs because an HTML artifact takes no attachments and its preview loads
nothing from outside. Nothing in the page varies between runs, so the same
screenshots give the same bytes and publishing them again adds no version.
"""

import argparse
import base64
import html
import pathlib
import re
import struct
import sys

SKELETON = pathlib.Path(__file__).resolve().parent.parent / "references" / "ui-diff.html"
PAIR_OPEN = "<!-- pair -->\n"
PAIR_CLOSE = "<!-- /pair -->\n"
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
MB = 1024 * 1024
# 8 MB went through the API and 16 MB was refused; 6 MB leaves room.
MAX_BYTES = 6 * MB


def fail(message):
    sys.exit(f"build-ui-diff.py: {message}")


def read_png(path):
    data = pathlib.Path(path).read_bytes()
    if data[:8] != PNG_SIGNATURE or data[12:16] != b"IHDR":
        fail(f"not a PNG: {path}")
    width, _height = struct.unpack(">II", data[16:24])
    return "data:image/png;base64," + base64.b64encode(data).decode("ascii"), width


def fill(template, values):
    # One pass, so a value that itself contains {{name}} is left as it is.
    return re.sub(r"\{\{(\w+)\}\}", lambda match: values.get(match[1], match[0]), template)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--title", required=True, help="the pull request's title")
    parser.add_argument("--base", required=True, help="short SHA the Before screenshots were taken at")
    parser.add_argument("--head", required=True, help="short SHA the After screenshots were taken at")
    parser.add_argument(
        "--pair",
        nargs=3,
        action="append",
        required=True,
        metavar=("LABEL", "BEFORE", "AFTER"),
        help="one screen: its label (the case number and state) and the two PNG files",
    )
    parser.add_argument(
        "--scale",
        type=int,
        default=2,
        help="device pixels per CSS pixel in the screenshots (default 2, as recording-pr-qa takes them)",
    )
    parser.add_argument("--out", required=True, help="the HTML file to write")
    args = parser.parse_args()
    if args.scale < 1:
        parser.error("--scale must be 1 or more")

    skeleton = SKELETON.read_text(encoding="utf-8")
    head, rest = skeleton.split(PAIR_OPEN)
    pair, tail = rest.split(PAIR_CLOSE)

    sections = []
    for label, before, after in args.pair:
        before_url, before_width = read_png(before)
        after_url, after_width = read_png(after)
        sections.append(
            fill(
                pair,
                {
                    "label": html.escape(label),
                    "before": before_url,
                    "after": after_url,
                    "width": str(max(before_width, after_width) // args.scale),
                },
            )
        )

    frame = {"title": html.escape(args.title), "base": html.escape(args.base), "head": html.escape(args.head)}
    page = (fill(head, frame) + "".join(sections) + fill(tail, frame)).encode("utf-8")
    if len(page) > MAX_BYTES:
        fail(
            f"the page is {len(page) // MB} MB, the limit is {MAX_BYTES // MB} MB; "
            "halve each screenshot (ffmpeg -i in.png -vf scale=iw/2:-2 out.png) and pass --scale 1"
        )
    pathlib.Path(args.out).write_bytes(page)


if __name__ == "__main__":
    main()
