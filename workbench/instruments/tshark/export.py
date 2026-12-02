"""Turn a packet capture into one JSON file plus a self-contained HTML view.

Runs inside the container, where tshark is. Usage:
    export.py <capture.pcap> <out-prefix> <viewer.html>
Writes <out-prefix>.json and <out-prefix>.html.

tshark does all the decoding; this only reshapes three of its outputs:
  1. the packet list (the same columns as Wireshark's top pane),
  2. the full field tree with byte positions (PDML, Wireshark's middle pane),
  3. a few chosen fields that tell the story (lookups, plain web, encrypted).
The raw bytes (Wireshark's bottom pane) are read straight from the file.
"""
import json
import os
import struct
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

MAX_PACKETS = 2000  # enough for a lab capture; keeps the page fast


def tshark(*args):
    return subprocess.run(["tshark", "-r", CAPTURE, "-c", str(MAX_PACKETS), *args],
                          check=True, capture_output=True, text=True).stdout


def fields(*names):
    """One row per packet, one value per field ("" if absent, "a,b" if repeated)."""
    out = tshark("-T", "fields", "-E", "separator=\t", "-E", "occurrence=a",
                 "-E", "aggregator=,", *[x for n in names for x in ("-e", n)])
    return [dict(zip(names, line.split("\t"))) for line in out.splitlines()]


def tree(el):
    """A PDML <proto>/<field> as {t: label, p: byte pos, s: size, c: children}."""
    node = {"t": el.get("showname") or el.get("show") or el.get("name")}
    if el.get("size", "0") != "0":
        node["p"], node["s"] = int(el.get("pos", 0)), int(el.get("size"))
    kids = [tree(k) for k in el if k.get("hide") != "yes"]
    if kids:
        node["c"] = kids
    return node


def raw_frames(path):
    """The bytes of each packet, read from a classic pcap file."""
    with open(path, "rb") as f:
        data = f.read()
    magic = data[:4]
    endian = "<" if magic in (b"\xd4\xc3\xb2\xa1", b"\x4d\x3c\xb2\xa1") else ">"
    frames, i = [], 24
    while i + 16 <= len(data) and len(frames) < MAX_PACKETS:
        incl = struct.unpack(endian + "I", data[i + 8:i + 12])[0]
        frames.append(data[i + 16:i + 16 + incl].hex())
        i += 16 + incl
    return frames


source, prefix, viewer = sys.argv[1:4]

# tshark reads any capture format; convert to classic pcap so the bytes are easy to read.
with tempfile.TemporaryDirectory() as tmp:
    CAPTURE = os.path.join(tmp, "capture.pcap")
    subprocess.run(["editcap", "-F", "pcap", source, CAPTURE], check=True, capture_output=True)

    cols = fields("frame.number", "frame.time_relative", "_ws.col.Source", "_ws.col.Destination",
                  "_ws.col.Protocol", "frame.len", "_ws.col.Info", "frame.protocols")
    story = fields("frame.number", "dns.flags.response", "dns.qry.name", "dns.a", "dns.aaaa",
                   "http.request.method", "http.host", "http.request.uri", "http.response.code",
                   "tls.handshake.extensions_server_name", "icmp.type", "icmp.resptime", "ip.src")
    pdml = ET.fromstring(tshark("-T", "pdml"))
    raw = raw_frames(CAPTURE)

packets = []
for row, xml, hexbytes in zip(cols, pdml.findall("packet"), raw):
    layers = []
    for proto in xml.findall("proto"):
        if proto.get("name") != "geninfo":
            layers.append({"n": proto.get("name"), **tree(proto)})  # n: tshark's name, e.g. "dns"
    packets.append({
        "no": int(row["frame.number"]),
        "time": float(row["frame.time_relative"] or 0),
        "src": row["_ws.col.Source"],
        "dst": row["_ws.col.Destination"],
        "proto": row["_ws.col.Protocol"],
        "len": int(row["frame.len"]),
        "info": row["_ws.col.Info"],
        "stack": row["frame.protocols"].split(":"),   # e.g. eth:ethertype:ip:udp:dns
        "tree": layers,
        "bytes": hexbytes,
    })

# The story: what a person would want to know first, before reading packets.
lookups, plain, encrypted, pings = {}, [], {}, []
for s in story:
    no = int(s["frame.number"])
    if s["dns.qry.name"] and s["dns.flags.response"] in ("1", "True"):
        answers = [a for a in (s["dns.a"] + "," + s["dns.aaaa"]).split(",") if a]
        entry = lookups.setdefault(s["dns.qry.name"], {"name": s["dns.qry.name"], "answers": [], "packets": []})
        entry["answers"] += [a for a in answers if a not in entry["answers"]]
        entry["packets"].append(no)
    if s["http.request.method"]:
        plain.append({"packet": no, "request": f'{s["http.request.method"]} http://{s["http.host"]}{s["http.request.uri"]}'})
    if s["http.response.code"]:
        plain.append({"packet": no, "request": f'answer: {s["http.response.code"]}'})
    if s["icmp.type"] == "0" and s["icmp.resptime"]:          # an echo reply, with its round trip
        pings.append({"packet": no, "from": s["ip.src"], "ms": float(s["icmp.resptime"])})
    if s["tls.handshake.extensions_server_name"]:
        name = s["tls.handshake.extensions_server_name"]
        encrypted.setdefault(name, {"name": name, "packets": []})["packets"].append(no)

result = {
    "capture": os.path.basename(source),
    "packets": packets,
    "story": {"lookups": list(lookups.values()), "pings": pings, "plain": plain,
              "encrypted": list(encrypted.values())},
}

with open(prefix + ".json", "w") as f:
    json.dump(result, f)
with open(viewer) as f:
    page = f.read()
# Escape "</" so nothing in the data can close the <script> it sits in.
page = page.replace("/*DATA*/null", json.dumps(result).replace("</", "<\\/"), 1)
with open(prefix + ".html", "w") as f:
    f.write(page)
print(f"{len(packets)} packets → {prefix}.html")
