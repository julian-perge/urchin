# godot_scripts.py
# `just build-resources` and the save preset recipes. Each runs one GDScript in
# a headless Godot, in a Godot slot. Godot exits 0 after a script error, so each
# also reads the log.
from __future__ import annotations

import re
import sys
from collections.abc import Sequence

from urchin_dev import REPO_ROOT
from urchin_dev.gut import COLOR_CODE, Godot, godot_in_a_slot

HEADLESS = ["--headless", "--path", str(REPO_ROOT)]
# build_resources.gd prints this line last, so a run that stopped early lacks it.
REBUILT = re.compile(r"^rebuilt ", re.MULTILINE)


def build_resources(godot: Godot = godot_in_a_slot) -> int:
    script = "res://scripts/editor/build_resources.gd"
    code, log = godot([*HEADLESS, "-e", "-s", script], None)
    log = COLOR_CODE.sub("", log)
    failed = "SCRIPT ERROR" in log or "Failed to save" in log or not REBUILT.search(log)
    if code == 0 and not failed:
        return 0
    print("error: the resource build failed.", file=sys.stderr)
    return code or 1


def save_preset(
    argv: Sequence[str] | None = None, godot: Godot = godot_in_a_slot
) -> int:
    """Godot keeps the real HOME, so user:// is the folder the game reads."""
    argv = sys.argv[1:] if argv is None else argv
    script = "res://dev/save_presets/apply.gd"
    code, log = godot([*HEADLESS, "-s", script, "--", *argv], None)
    if "SCRIPT ERROR" in log:
        print("error: apply.gd had a script error.", file=sys.stderr)
        return 1
    return code
