# doctor.py
# `just doctor` prints the Godot, the SWF folder and the slot count that urchin
# uses on this machine, where each came from and whether each is right. It
# changes nothing, and exits 1 when one of them is wrong.
from __future__ import annotations

import os
from collections.abc import Mapping

from urchin_dev import STEAM_SWF, SWF_DIR, SWF_SOURCE, WEB_SWF, missing_swfs
from urchin_dev.godot import GB_PER_GODOT, find_godot, memory_gb, no_godot, slot_count


def check_godot(env: Mapping[str, str]) -> tuple[bool, str]:
    tried = find_godot(env)
    if not tried or not tried[-1].right:
        return False, no_godot(tried).removeprefix("error: ")
    passed_over = "".join(f"\n  passed over {godot}" for godot in tried[:-1])
    return True, f"{tried[-1]}{passed_over}"


def check_swfs() -> tuple[bool, str]:
    problem = missing_swfs(WEB_SWF, STEAM_SWF)
    return not problem, problem or f"{SWF_DIR} ({SWF_SOURCE})"


def check_slots(env: Mapping[str, str]) -> tuple[bool, str]:
    slots, value = slot_count(env), env.get("GODOT_SLOTS", "")
    if value in ("", "auto"):
        return True, (
            f"{slots} (default: {memory_gb()} GB of memory, {GB_PER_GODOT} GB for"
            f" each Godot, {os.cpu_count()} cores)"
        )
    if not value.isdecimal() or int(value) < 1:
        return False, f"{slots}, because GODOT_SLOTS={value} is not 1 or more"
    return True, f"{slots} (GODOT_SLOTS)"


def main() -> int:
    checks = {
        "Godot": check_godot(os.environ),
        "SWFs": check_swfs(),
        "Godot slots": check_slots(os.environ),
    }
    for name, (right, text) in checks.items():
        print(f"{'ok' if right else 'WRONG':<6}{name}: {text}")
    return 0 if all(right for right, _ in checks.values()) else 1
