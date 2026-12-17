# These tests hand each command a fake Godot that replays a log, so none of
# them needs Godot.
from __future__ import annotations

import pytest
from urchin_dev.godot_scripts import build_resources, save_preset

REBUILT = "rebuilt 734 resources\n"


def godot(code: int, log: str, calls: list | None = None):
    def run(args, home):
        if calls is not None:
            calls.append((list(args), home))
        return code, log

    return run


def test_a_resource_build_that_prints_its_last_line_passes():
    assert build_resources(godot(0, REBUILT)) == 0


@pytest.mark.parametrize(
    ("code", "log", "expected"),
    [
        (0, "SCRIPT ERROR: Invalid call.\n" + REBUILT, 1),
        (0, "ERROR: Failed to save res://resources/items/1.tres\n" + REBUILT, 1),
        (0, "", 1),
        (0, "not rebuilt 3 resources\n", 1),
        (139, REBUILT, 139),
    ],
)
def test_a_resource_build_fails_although_godot_exits_0(code, log, expected, capsys):
    assert build_resources(godot(code, log)) == expected
    assert "the resource build failed" in capsys.readouterr().err


def test_save_preset_hands_its_arguments_to_apply_gd_and_keeps_the_real_home():
    calls = []
    assert save_preset(["zone3_boss", "3"], godot(0, "", calls)) == 0
    [(args, home)] = calls
    assert args[-4:] == ["res://dev/save_presets/apply.gd", "--", "zone3_boss", "3"]
    assert home is None


def test_save_preset_fails_on_a_script_error_although_godot_exits_0(capsys):
    assert save_preset(["--list"], godot(0, "SCRIPT ERROR: Invalid call.\n")) == 1
    assert "apply.gd had a script error" in capsys.readouterr().err


def test_save_preset_keeps_godots_exit_code():
    assert save_preset(["no_such_preset", "1"], godot(2, "no such preset\n")) == 2
