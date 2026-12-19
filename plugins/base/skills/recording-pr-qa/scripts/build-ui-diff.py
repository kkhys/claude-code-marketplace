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
import struct
import sys

SKELETON = pathlib.Path(__file__).resolve().parent.parent / "references" / "ui-diff.html"
PAIR_OPEN = "<!-- pair -->\n"
PAIR_CLOSE = "<!-- /pair -->\n"
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
# 8 MB went through the API and 16 MB was refused; 6 MB leaves room.
MAX_BYTES = 6 * 1024 * 1024
# Screenshots are taken at a device scale of 2.
DEVICE_SCALE = 2


def fail(message):
    sys.exit(f"build-ui-diff.py: {message}")


def read_png(path):
    data = pathlib.Path(path).read_bytes()
    if data[:8] != PNG_SIGNATURE or data[12:16] != b"IHDR":
        fail(f"not a PNG: {path}")
    width, _height = struct.unpack(">II", data[16:24])
    return "data:image/png;base64," + base64.b64encode(data).decode("ascii"), width


def fill(template, values):
    for key, value in values.items():
        template = template.replace("{{" + key + "}}", value)
    return template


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
    parser.add_argument("--out", required=True, help="the HTML file to write")
    args = parser.parse_args()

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
                    "width": str(max(before_width, after_width) // DEVICE_SCALE),
                },
            )
        )

    page = fill(
        head + "".join(sections) + tail,
        {"title": html.escape(args.title), "base": html.escape(args.base), "head": html.escape(args.head)},
    )
    size = len(page.encode("utf-8"))
    if size > MAX_BYTES:
        fail(
            f"the page is {size // 1024 // 1024} MB, the limit is {MAX_BYTES // 1024 // 1024} MB; "
            "halve the screenshots first: ffmpeg -i in.png -vf scale=iw/2:-2 out.png"
        )
    pathlib.Path(args.out).write_text(page, encoding="utf-8")


if __name__ == "__main__":
    main()
