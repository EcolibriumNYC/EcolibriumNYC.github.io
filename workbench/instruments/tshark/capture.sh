#!/bin/sh
# Runs inside the container: record the container's own traffic while it does
# the Networking lab's DNS lookup, then fetches one web page twice, in plain
# HTTP and over TLS. It only sees its own packets, so it needs no permissions.
set -eu
out=$1
iface=$(awk '$2 == "00000000" { print $1; exit }' /proc/net/route)   # the default route's interface

tshark -q -i "$iface" -F pcap -w "$out" 2> /dev/null &
sleep 2                                         # let the capture start first
nslookup google.com 8.8.8.8 > /dev/null         # the lookup from Networking and the Internet
curl -s -o /dev/null http://example.com/        # a page in plain text
curl -s -o /dev/null https://example.com/       # the same page, encrypted
sleep 1
kill -INT $!
wait $! || true
