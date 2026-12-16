from __future__ import annotations

import re

from urchin_dev import REPO_ROOT

# An export resets a saved packed array to the script's default when the
# property has an array literal: https://github.com/godotengine/godot/issues/124452
INITIALIZED = re.compile(r"^@export.*\bvar \w+\s*:\s*Packed\w+Array\s*=", re.MULTILINE)


def test_the_pattern_finds_an_initialized_packed_array() -> None:
    assert INITIALIZED.search("@export var a: PackedInt32Array = []")
    assert not INITIALIZED.search("@export var a: PackedInt32Array")


def test_no_exported_packed_array_has_a_default() -> None:
    offenders = [
        str(path.relative_to(REPO_ROOT))
        for path in sorted((REPO_ROOT / "scripts").rglob("*.gd"))
        if INITIALIZED.search(path.read_text(encoding="utf-8"))
    ]
    assert offenders == []
