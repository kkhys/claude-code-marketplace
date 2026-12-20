#!/usr/bin/env bash
set -euo pipefail

# Offline tests for build-ui-diff.py: the page it writes is published as an
# HTML artifact, which takes no attachments, shows nothing from outside, and
# gets a new version whenever one byte differs.

TEST_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly TEST_DIR
readonly SCRIPT="${TEST_DIR}/build-ui-diff.py"

WORK="$(mktemp -d)"
readonly WORK
trap 'rm -rf "${WORK}"' EXIT

pass_count=0
fail_count=0

check() {
  local name="$1" expected="$2" actual="$3"
  if [[ "${expected}" == "${actual}" ]]; then
    pass_count=$((pass_count + 1))
    echo "ok   ${name}"
  else
    fail_count=$((fail_count + 1))
    echo "FAIL ${name}"
    echo "  expected: ${expected}"
    echo "  actual:   ${actual}"
  fi
}

status_of() {
  local status=0
  "$@" > "${WORK}/stdout" 2> "${WORK}/stderr" || status=$?
  printf '%s' "${status}"
}

png_header_only() {
  local path="$1" width="$2" padding_bytes="${3:-0}"
  python3 - "${path}" "${width}" "${padding_bytes}" <<'PY'
import struct, sys
path, width, padding_bytes = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
header = b"\x89PNG\r\n\x1a\n" + struct.pack(">I", 13) + b"IHDR" + struct.pack(">II", width, 10)
open(path, "wb").write(header + b"\0" * padding_bytes)
PY
}

png_header_only "${WORK}/1-before.png" 2560
png_header_only "${WORK}/1-after.png" 2000
png_header_only "${WORK}/2-before.png" 640
png_header_only "${WORK}/2-after.png" 640
build() {
  python3 "${SCRIPT}" --title 'feat: <b>bold</b> & more' --base aaaaaaa --head bbbbbbb \
    --pair '1 一覧' "${WORK}/1-before.png" "${WORK}/1-after.png" \
    --pair '2 "詳細"' "${WORK}/2-before.png" "${WORK}/2-after.png" --out "$1"
}

check 'two pairs build' '0' "$(status_of build "${WORK}/a.html")"
page="$(cat "${WORK}/a.html")"
check 'the first element of the body says who made the page' \
  'Claude Code generated' "$(grep -A 1 '^<body>' <<< "${page}" | tail -n 1 | sed 's/<[^>]*>//g')"
check 'the builder leaves the first element of the body as the template has it' \
  "$(grep -A 1 '^<body>' "${TEST_DIR}/../references/ui-diff.html" | tail -n 1)" "$(grep -A 1 '^<body>' <<< "${page}" | tail -n 1)"
check 'the page carries no script and loads nothing from outside' \
  '0 0' "$(grep -ci '<script' <<< "${page}" || true) $(grep -cE '(src|href)="https?:' <<< "${page}" || true)"
check 'each pair has a side-by-side view and an overlay, in the order given' \
  '1 一覧|2 &quot;詳細&quot;|2|2' \
  "$(grep -o '<h2>[^<]*</h2>' <<< "${page}" | sed 's/<[^>]*>//g' | paste -sd '|' -)|$(grep -c 'class="side"' <<< "${page}")|$(grep -c 'class="over"' <<< "${page}")"
check 'every image is embedded as a data: URL' '8 8' \
  "$(grep -o '<img ' <<< "${page}" | wc -l | tr -d ' ') $(grep -o 'src="data:image/png;base64,' <<< "${page}" | wc -l | tr -d ' ')"
check 'the title and the two commits are written, with HTML escaped' \
  '<h1>feat: &lt;b&gt;bold&lt;/b&gt; &amp; more</h1>|Before: <code>aaaaaaa</code> / After: <code>bbbbbbb</code>' \
  "$(grep -o '<h1>.*</h1>' <<< "${page}")|$(grep -o 'Before: <code>.*</code>' <<< "${page}")"
check 'the overlay is as wide as the wider screenshot at a device scale of 2' \
  '--w: 1280px|--w: 320px' "$(grep -o -- '--w: [0-9]*px' <<< "${page}" | paste -sd '|' -)"
check 'no placeholder is left in the page' '0' "$(grep -c '{{' <<< "${page}" || true)"
python3 "${SCRIPT}" --title 't {{base}}' --base a --head b --pair '1 {{after}}' "${WORK}/2-before.png" "${WORK}/2-after.png" --out "${WORK}/g.html"
check 'a label or title that looks like a placeholder is written as text, not filled in' \
  '<h1>t {{base}}</h1>|<h2>1 {{after}}</h2>' "$(grep -o '<h1>.*</h1>' "${WORK}/g.html")|$(grep -o '<h2>.*</h2>' "${WORK}/g.html")"

build "${WORK}/b.html"
check 'the same screenshots give the same bytes' 'same' "$(cmp -s "${WORK}/a.html" "${WORK}/b.html" && echo same || echo differ)"

printf 'not a png' > "${WORK}/bad.png"
check 'a file that is not a PNG is refused' '1' \
  "$(status_of python3 "${SCRIPT}" --title t --base a --head b --pair x "${WORK}/bad.png" "${WORK}/1-after.png" --out "${WORK}/c.html")"
check 'a refused build writes no page' 'no' "$([[ -e "${WORK}/c.html" ]] && echo yes || echo no)"

png_header_only "${WORK}/big.png" 2560 5000000
check 'a page past 6 MB is refused, with the command that halves a screenshot and the scale to pass after it' \
  '1 1' "$(status_of python3 "${SCRIPT}" --title t --base a --head b --pair x "${WORK}/big.png" "${WORK}/1-after.png" --out "${WORK}/d.html") $(grep -c 'the limit is 6 MB.*ffmpeg.*--scale 1' "${WORK}/stderr")"
python3 "${SCRIPT}" --title t --base a --head b --scale 1 --pair x "${WORK}/2-before.png" "${WORK}/2-after.png" --out "${WORK}/f.html"
check '--scale 1 keeps the overlay as wide as a halved screenshot' \
  '--w: 640px' "$(grep -o -- '--w: [0-9]*px' "${WORK}/f.html")"
check '--scale 0 is a usage error, not a division by zero' '2' \
  "$(status_of python3 "${SCRIPT}" --title t --base a --head b --scale 0 --pair x "${WORK}/2-before.png" "${WORK}/2-after.png" --out "${WORK}/h.html")"
check 'a build without a pair is a usage error' '2' \
  "$(status_of python3 "${SCRIPT}" --title t --base a --head b --out "${WORK}/e.html")"

echo
echo "${pass_count} passed, ${fail_count} failed"
[[ "${fail_count}" -eq 0 ]]
