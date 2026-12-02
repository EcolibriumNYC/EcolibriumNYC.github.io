#!/bin/sh
# Runs inside the container: record the container's own traffic while it runs
# one lab's commands. It only sees its own packets, so it needs no permissions.
#   capture.sh <out.pcap> [networking | dns-and-web]
set -eu
out=$1
scenario=${2:-dns-and-web}
iface=$(awk '$2 == "00000000" { print $1; exit }' /proc/net/route)   # the default route's interface

tshark -q -i "$iface" -F pcap -w "$out" 2> /dev/null &
sleep 2                                         # let the capture start first
case $scenario in
  networking)                                   # the Try it in Networking and the Internet
    nslookup google.com 8.8.8.8 > /dev/null
    ping -c 4 8.8.8.8 > /dev/null ;;
  dns-and-web)                                  # a lookup, then one web page in plain HTTP and over TLS
    nslookup google.com 8.8.8.8 > /dev/null
    curl -s -o /dev/null http://example.com/
    curl -s -o /dev/null https://example.com/ ;;
  *) echo "Unknown scenario: $scenario" >&2; exit 1 ;;
esac
sleep 1
kill -INT $!
wait $! || true
