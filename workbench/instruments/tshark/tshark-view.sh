#!/usr/bin/env bash
# Decode a packet capture with tshark (Wireshark without the GUI) and open the
# result as a web page: in a new Wave pane when run inside Wave.
#   tshark-view.sh                 record a fresh capture: a DNS lookup and a web page, plain and encrypted
#   tshark-view.sh <file.pcapng>   decode a capture you already have
# tshark runs in a container (Podman or Docker), because Wireshark doesn't
# publish Linux builds to pin. The container only records its own traffic, so
# capturing needs no special permissions on your computer.
set -euo pipefail

here=$(dirname "$(realpath "$0")")
out_dir=$(realpath "$here/../../out")
mkdir -p "$out_dir"
engine=$(command -v podman || command -v docker) || { echo "Install Podman (or Docker) first." >&2; exit 1; }
image=lab-tshark

# Build the image the first time, and again whenever the Containerfile changes.
tag=$(sha256sum "$here/Containerfile" | cut -c1-12)
if ! "$engine" image exists "$image:$tag" 2> /dev/null && ! "$engine" image inspect "$image:$tag" > /dev/null 2>&1; then
  echo "Building the tshark container (once, about a minute)..."
  "$engine" build -q -t "$image:$tag" "$here" > /dev/null
fi
run() { "$engine" run --rm -v "$here:/inst:ro" -v "$out_dir:/out" "$@"; }

if [ $# -eq 0 ]; then
  name=dns-and-web
  echo "Capturing a DNS lookup and a web page, plain and encrypted..."
  run --cap-add NET_RAW,NET_ADMIN "$image:$tag" /inst/capture.sh "/out/$name.pcap"
  capture="$name.pcap"
else
  # Copy the capture next to the views so the container can read it.
  name=$(basename "${1%.*}")
  capture=$(basename "$1")
  [ "$(realpath "$1")" = "$out_dir/$capture" ] || cp "$1" "$out_dir/$capture"
fi

run "$image:$tag" python3 /inst/export.py "/out/$capture" "/out/$name" /inst/viewer.html

source "$here/../open-in-wave.sh"
open_in_wave "$out_dir/$name.html"
