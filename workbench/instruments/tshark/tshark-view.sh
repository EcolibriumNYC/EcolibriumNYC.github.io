#!/usr/bin/env bash
# Decode a packet capture with tshark (Wireshark without the GUI) and open the
# result as a web page: in a new Wave pane when run inside Wave.
#   tshark-view.sh                 record a fresh capture: a DNS lookup and a web page, plain and encrypted
#   tshark-view.sh <file.pcapng>   decode a capture you already have
#   tshark-view.sh --record <scenario> <out.pcap>   only record (see capture.sh), e.g. a lab's capture
# Views go to workbench/out/, or to $OUT_DIR. Set NO_OPEN=1 to only build them.
# tshark runs in a container (Podman or Docker), because Wireshark doesn't
# publish Linux builds to pin. The container only records its own traffic, so
# capturing needs no special permissions on your computer.
set -euo pipefail

here=$(dirname "$(realpath "$0")")
out_dir=${OUT_DIR:-$here/../../out}
mkdir -p "$out_dir"
out_dir=$(realpath "$out_dir")
engine=$(command -v podman || command -v docker) || { echo "Install Podman (or Docker) first." >&2; exit 1; }
image=lab-tshark

# Build the image the first time, and again whenever the Containerfile changes.
tag=$(sha256sum "$here/Containerfile" | cut -c1-12)
if ! "$engine" image exists "$image:$tag" 2> /dev/null && ! "$engine" image inspect "$image:$tag" > /dev/null 2>&1; then
  echo "Building the tshark container (once, about a minute)..."
  "$engine" build -q -t "$image:$tag" "$here" > /dev/null
fi
run() { "$engine" run --rm -v "$here:/inst:ro" -v "$out_dir:/out" "$@"; }
# Record with made-up private addresses and no IPv6, so a capture holds the
# container's own lab traffic and none of your computer's real addresses.
record() {
  run --network 'pasta:-4,-a,10.0.2.15,-n,24,-g,10.0.2.2,--mac-addr,02:00:00:00:00:02' \
    --sysctl net.ipv6.conf.all.disable_ipv6=1 --cap-add NET_RAW,NET_ADMIN \
    "$image:$tag" /inst/capture.sh "/out/$1" "$2"
}

if [ "${1:-}" = --record ]; then
  mkdir -p "$(dirname "$3")"
  out_dir=$(realpath "$(dirname "$3")")
  echo "Recording the $2 scenario..."
  record "$(basename "$3")" "$2"
  exit
elif [ $# -eq 0 ]; then
  name=dns-and-web
  echo "Capturing a DNS lookup and a web page, plain and encrypted..."
  record "$name.pcap" dns-and-web
  capture="$name.pcap"
else
  # Copy the capture next to the views so the container can read it.
  name=$(basename "${1%.*}")
  capture=$(basename "$1")
  [ "$(realpath "$1")" = "$out_dir/$capture" ] || cp "$1" "$out_dir/$capture"
fi

run "$image:$tag" python3 /inst/export.py "/out/$capture" "/out/$name" /inst/viewer.html

[ -n "${NO_OPEN:-}" ] && exit
python "$here/../../wave/open_pane.py" "$out_dir/$name.html"
