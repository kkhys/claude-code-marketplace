#!/usr/bin/env bash
set -euo pipefail

# Append one row to a show-me-your-work decision log (TSV).
# Usage: log.sh <logfile> <phase> <decision> <why> <evidence> <result>
#
# The log is append-only: every write below is `>>`, never `>`. A wrong row is
# superseded by a later row, so a rerun or a crash can add to the file but
# never lose what is already in it.

readonly HEADER=$'ts\tphase\tdecision\twhy\tevidence\tresult'

if [[ "$#" -ne 6 ]]; then
  printf 'usage: log.sh <logfile> <phase> <decision> <why> <evidence> <result>\n' >&2
  exit 1
fi

readonly LOGFILE="$1"
shift

mkdir -p "$(dirname -- "${LOGFILE}")"

# A network mount can fail this test for a log that exists. With `>>` the cost
# is one stray header line, not the rows.
if [[ ! -s "${LOGFILE}" ]]; then
  printf '%s\n' "${HEADER}" >> "${LOGFILE}"
fi

# Cells stay on one line, and a cell that a spreadsheet would run as a formula
# (=, +, -, @) gets a leading quote: evidence can carry PR titles, file names
# and generated text, and a reviewer opens this file in a spreadsheet. The
# check also looks past leading spaces and double quotes. Whether an importer
# drops them before it reads the cell was not verified; quoting too much costs
# one character, quoting too little runs a formula.
clean() {
  local first value="${1//[$'\t\n\r']/ }"
  first="${value#"${value%%[![:space:]\"]*}"}"
  case "${first}" in
    =* | +* | -* | @*) printf "'%s" "${value}" ;;
    *) printf '%s' "${value}" ;;
  esac
}

printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
  "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  "$(clean "$1")" "$(clean "$2")" "$(clean "$3")" "$(clean "$4")" "$(clean "$5")" \
  >> "${LOGFILE}"
