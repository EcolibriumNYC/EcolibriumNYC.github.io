#!/usr/bin/env bash
# Analyze a program with Ghidra (no GUI) and open the result as a web page:
# in a new Wave pane when run inside Wave, otherwise print where it is.
# Views go to workbench/out/, or to $OUT_DIR. Set NO_OPEN=1 to only build them.
set -euo pipefail

bin=$(realpath "$1")
here=$(dirname "$(realpath "$0")")
lab="$here/../../../labs/reverse-engineering"     # where Ghidra and Java are pinned
out="${OUT_DIR:-$here/../../out}/$(basename "$bin")"   # <program>.html and .json
proj=$(mktemp -d)                                  # throwaway Ghidra project
trap 'rm -rf "$proj"' EXIT
mkdir -p "$(dirname "$out")"

ghidra=$(mise -C "$lab" where http:ghidra)
echo "Analyzing $bin with Ghidra (about 15 seconds)..."
mise -C "$lab" exec -- "$ghidra/support/analyzeHeadless" "$proj" view \
  -import "$bin" -scriptPath "$here" -postScript ExportJson.java "$out" \
  -deleteProject > "$proj.log" 2>&1 || { cat "$proj.log"; exit 1; }
rm -f "$proj.log"

[ -n "${NO_OPEN:-}" ] && exit
python "$here/../../wave/open_pane.py" "$out.html"
