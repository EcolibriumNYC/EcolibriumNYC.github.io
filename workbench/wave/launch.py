"""Open Wave with the lab's settings and widgets. Run it with `mise run wave`.

Wave reads its config from a folder we choose (WAVETERM_CONFIG_HOME). Each
launch rebuilds that folder from wave/settings.json and wave/widgets.json,
filling in this computer's paths, so the same files work on every system.
Only the standard library, so it runs anywhere mise's Python does.
"""
import json
import os
import re
import platform
import shutil
import subprocess
import sys
from pathlib import Path

here = Path(__file__).resolve().parent          # workbench/wave
workbench = here.parent
root = workbench.parent                          # the repo
data = workbench / ".data"                       # Wave's own state, kept out of Git
config = data / "config"
system = {"Linux": "linux", "Darwin": "macos", "Windows": "windows"}[platform.system()]


def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")


# Settings: ours, on top of whatever Wave has saved since (Wave edits this file
# itself, e.g. when you change a setting in its menus).
settings_file = config / "settings.json"
saved = json.loads(settings_file.read_text()) if settings_file.exists() else {}
write_json(settings_file, saved | json.loads((here / "settings.json").read_text()))

# Widgets: from our short form to Wave's.
widgets = {}
template = json.loads((here / "widgets.json").read_text())
for order, (key, w) in enumerate((k, v) for k, v in template.items() if not k.startswith("_")):
    if system not in w.get("only", [system]):
        continue
    if "web" in w:
        meta = {"view": "web", "url": w["web"]}
    elif "page" in w:                            # a file in the repo, e.g. a ready-made view
        meta = {"view": "web", "url": (root / w["page"]).as_uri()}
    else:
        # Wave runs widget commands through the user's shell (bash, zsh, fish,
        # PowerShell...). Plain words read the same in all of them, so allow
        # nothing else: no quotes, $variables, &&, pipes or backslashes.
        if not re.fullmatch(r"[\w./:-]+( [\w./:-]+)*", w["run"]):
            sys.exit(f"Widget {key}: use only plain words in run, got: {w['run']}")
        meta = {"view": "term", "controller": "cmd", "cmd": w["run"],
                "cmd:cwd": str(root / w["in"]), "cmd:shell": True}
        if w.get("interactive"):
            meta["cmd:interactive"] = True
    widgets[key] = {"display:order": order, "label": w["label"], "icon": w["icon"],
                    "description": w["description"], "blockdef": {"meta": meta}}
write_json(config / "widgets.json", widgets)

# Start Wave. The program has a different name on each system.
wave = shutil.which({"linux": "waveterm", "macos": "Wave", "windows": "Wave"}[system])
if not wave:
    sys.exit("Wave isn't installed yet. Run `mise install` in the workbench folder.")
env = os.environ | {
    "WAVETERM_CONFIG_HOME": str(config),
    "WAVETERM_DATA_HOME": str(data),
    "WAVETERM_NOPING": "1",                      # no diagnostics ping
}
print(f"Opening Wave with {len(widgets)} lab widgets...")
sys.exit(subprocess.run([wave, *sys.argv[1:]], env=env).returncode)
