# These tests need no Godot and no SWF. They check that `just doctor` names what
# is in use and exits 1 when any part is wrong.
from __future__ import annotations

import pytest
from urchin_dev import doctor
from urchin_dev.godot import Tried

RIGHT = Tried("app bundle", "/Godot", "4.8.stable.official.6b1d9928d")
WRONG = Tried("GODOT_BIN", "/brew/godot", "4.8.1.stable.official.0123456ab")


@pytest.fixture(autouse=True)
def healthy(monkeypatch):
    monkeypatch.setattr(doctor, "find_godot", lambda env: [RIGHT])
    monkeypatch.setattr(doctor, "missing_swfs", lambda *swfs: "")
    monkeypatch.delenv("GODOT_SLOTS", raising=False)


def test_a_healthy_machine_exits_0_and_names_each_source(monkeypatch, capsys):
    monkeypatch.setattr(doctor, "find_godot", lambda env: [WRONG, RIGHT])
    monkeypatch.setenv("GODOT_SLOTS", "3")
    assert doctor.main() == 0
    out = capsys.readouterr().out
    assert f"ok    Godot: {RIGHT}" in out
    assert f"passed over {WRONG}" in out
    assert "ok    Godot slots: 3 (GODOT_SLOTS)" in out


def test_a_wrong_godot_exits_1(monkeypatch, capsys):
    monkeypatch.setattr(doctor, "find_godot", lambda env: [WRONG])
    assert doctor.main() == 1
    assert "WRONG Godot: found no Godot 4.8" in capsys.readouterr().out


def test_missing_swfs_exit_1(monkeypatch, capsys):
    monkeypatch.setattr(doctor, "missing_swfs", lambda *swfs: "no SWF at /x")
    assert doctor.main() == 1
    assert "WRONG SWFs: no SWF at /x" in capsys.readouterr().out


@pytest.mark.parametrize("value", ["many", "0", "-2"])
def test_a_slot_count_that_is_not_a_positive_number_exits_1(monkeypatch, capsys, value):
    monkeypatch.setenv("GODOT_SLOTS", value)
    assert doctor.main() == 1
    assert f"GODOT_SLOTS={value} is not 1 or more" in capsys.readouterr().out
