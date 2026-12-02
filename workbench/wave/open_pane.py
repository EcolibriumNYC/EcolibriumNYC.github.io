"""Open a page in a new Wave pane: `mise run open <file.html or http address>`.

Inside Wave, this uses wsh, Wave's command-line helper. Outside Wave, it says
where the page is so you can open it in a browser instead.
Only the standard library, so it runs anywhere mise's Python does.
"""
import os
import re
import shlex
import shutil
import subprocess
import sys
from pathlib import Path

target = sys.argv[1] if len(sys.argv) > 1 else os.environ.get("usage_page", "")
if not target:
    sys.exit("Usage: mise run open <file.html or http address>")
url = target if re.match(r"https?://", target) else Path(target).resolve().as_uri()

# wsh is on the PATH in Wave's terminals; otherwise it's in Wave's data folder.
data_bin = Path(os.environ.get("WAVETERM_DATA_HOME", ".")) / "bin"
wsh = shutil.which("wsh") or shutil.which("wsh", path=str(data_bin))

# wsh needs Wave's credentials and the pane's tab (WAVETERM_JWT, WAVETERM_TABID...).
# Wave's own shell setup gets them by trading the pane's one-time swap token; a
# widget's command doesn't run that setup, so do the trade here. wsh prints
# them as `export NAME=value` lines.
if wsh and "WAVETERM_TABID" not in os.environ and os.environ.get("WAVETERM_SWAPTOKEN"):
    out = subprocess.run([wsh, "token", os.environ["WAVETERM_SWAPTOKEN"], "bash"],
                         capture_output=True, text=True).stdout
    for name, value in re.findall(r"^export (\w+)=(.*)$", out, re.M):
        os.environ[name] = (shlex.split(value) or [""])[0]

if wsh and "WAVETERM_JWT" in os.environ and subprocess.run([wsh, "web", "open", url]).returncode == 0:
    print("Opened in a new pane.")
else:
    print(f"Open {url} in a browser")
