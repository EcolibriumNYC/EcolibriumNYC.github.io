#!/usr/bin/env bash
# Analyze a program with Ghidra (no GUI) and open the result as a web page:
# in a new Wave pane when run inside Wave, otherwise print where it is.
set -euo pipefail

bin=$(realpath "$1")
here=$(dirname "$(realpath "$0")")
lab="$here/../../../labs/reverse-engineering"     # where Ghidra and Java are pinned
out="$here/../../out/$(basename "$bin")"          # out/<program>.html and .json
proj=$(mktemp -d)                                  # throwaway Ghidra project
trap 'rm -rf "$proj"' EXIT
mkdir -p "$(dirname "$out")"

ghidra=$(mise -C "$lab" where http:ghidra)
echo "Analyzing $bin with Ghidra (about 15 seconds)..."
mise -C "$lab" exec -- "$ghidra/support/analyzeHeadless" "$proj" view \
  -import "$bin" -scriptPath "$here" -postScript ExportJson.java "$out" \
  -deleteProject > "$proj.log" 2>&1 || { cat "$proj.log"; exit 1; }
rm -f "$proj.log"

out=$(realpath "$out")

# Inside Wave, open the result in a new pane with wsh. Wave's own shell setup
# trades the block's one-time swap token for wsh's credentials; a widget's
# command doesn't run that setup, so do the same trade here.
wsh=$(command -v wsh || echo "${WAVETERM_DATA_HOME:-$HOME/.local/share/waveterm}/bin/wsh")
if [ -z "${WAVETERM_JWT:-}" ] && [ -n "${WAVETERM_SWAPTOKEN:-}" ] && [ -x "$wsh" ]; then
  eval "$("$wsh" token "$WAVETERM_SWAPTOKEN" bash 2> /dev/null)" || true
fi
if [ -n "${WAVETERM_JWT:-}" ] && [ -x "$wsh" ] && "$wsh" web open "file://$out.html"; then
  echo "Opened in a new pane."
else
  echo "Open file://$out.html in a browser"
fi
