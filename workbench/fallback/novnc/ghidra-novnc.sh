#!/usr/bin/env bash
# Fallback: the full Ghidra desktop app, in a web page (noVNC). Blurrier and
# slower than a real window or our own views, but any Linux GUI app works this
# way, and it could serve a whole room from one lab machine.
# Stop it with: podman rm -f lab-ghidra-novnc
set -euo pipefail

here=$(dirname "$(realpath "$0")")
lab="$here/../../../labs/reverse-engineering"       # where Ghidra and Java are pinned
work=$(realpath "$here/../../out"); mkdir -p "$work" # shows up as /work inside
engine=$(command -v podman || command -v docker) || { echo "Install Podman (or Docker) first." >&2; exit 1; }
image=lab-novnc:$(cat "$here/Containerfile" "$here/start.sh" | sha256sum | cut -c1-12)
name=lab-ghidra-novnc
url="http://127.0.0.1:6080/vnc.html?autoconnect=1&resize=scale"

"$engine" image inspect "$image" > /dev/null 2>&1 || {
  echo "Building the noVNC container (once, about a minute)..."
  "$engine" build -q -t "$image" "$here" > /dev/null
}
ghidra=$(mise -C "$lab" where http:ghidra)
java=$(mise -C "$lab" where java)

"$engine" rm -f "$name" > /dev/null 2>&1 || true
"$engine" run -d --name "$name" -p 127.0.0.1:6080:6080 \
  -v "$ghidra:/opt/ghidra:ro" -v "$java:/opt/java:ro" -v "$work:/work" \
  -e JAVA_HOME=/opt/java "$image" /start.sh /opt/ghidra/ghidraRun > /dev/null

for _ in $(seq 30); do curl -sf -o /dev/null "$url" && break; sleep 1; done
source "$here/../../instruments/open-in-wave.sh"
open_in_wave "$url"
