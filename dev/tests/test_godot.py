# These tests need no Godot. Fake `godot` scripts and app bundles in a temporary
# folder check which one is found, and the slot lock files check how many holders
# run at once.
from __future__ import annotations

import os
from pathlib import Path

import pytest
from urchin_dev import godot
from urchin_dev.godot import find_godot, godot_bin, godot_slot, slot_count

pytestmark = pytest.mark.skipif(os.name == "nt", reason="needs a POSIX shell")

RIGHT = "4.8.stable.official.6b1d9928d"
PATCH = "4.8.1.stable.official.0123456ab"
BINARY = "Contents/MacOS/Godot"


def fake_godot(path: Path, version: str) -> str:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(f"#!/bin/sh\necho {version}\n")
    path.chmod(0o755)
    return str(path)


@pytest.fixture
def mac_apps(tmp_path, monkeypatch) -> Path:
    folder = tmp_path / "Applications"
    monkeypatch.setattr(godot, "APP_FOLDERS", (folder,))
    return folder


@pytest.fixture
def linux(monkeypatch) -> None:
    monkeypatch.setattr(godot, "APP_FOLDERS", ())


def test_godot_on_path_is_found_with_no_setting(linux, tmp_path):
    on_path = fake_godot(tmp_path / "bin/godot", RIGHT)
    assert godot_bin({"PATH": str(tmp_path / "bin")}) == on_path


def test_godot_bin_wins_over_every_other_place(mac_apps, tmp_path):
    fake_godot(mac_apps / "Godot-4.8.app" / BINARY, RIGHT)
    mine = fake_godot(tmp_path / "mine", RIGHT)
    assert godot_bin({"GODOT_BIN": mine, "PATH": ""}) == mine


def test_the_copy_named_for_the_version_wins_after_homebrew_moves_its_own(
    mac_apps, tmp_path, capsys
):
    pinned = fake_godot(mac_apps / "Godot-4.8.app" / BINARY, RIGHT)
    fake_godot(mac_apps / "Godot.app" / BINARY, PATCH)
    brew = fake_godot(tmp_path / "bin/godot", PATCH)
    path = str(tmp_path / "bin")
    assert godot_bin({"PATH": path}) == pinned
    assert capsys.readouterr().err == ""
    assert godot_bin({"GODOT_BIN": brew, "PATH": path}) == pinned
    note = capsys.readouterr().err
    assert f"{brew} (GODOT_BIN): {PATCH}" in note
    assert pinned in note


def test_a_plain_app_bundle_is_found_when_godot_is_not_on_path(mac_apps):
    app = fake_godot(mac_apps / "Godot.app" / BINARY, RIGHT)
    assert godot_bin({"PATH": ""}) == app


@pytest.mark.parametrize("version", ["4.7.2.stable.official.ed1daf0bf", PATCH])
def test_the_error_names_each_godot_tried_its_version_and_its_source(
    mac_apps, tmp_path, version
):
    app = fake_godot(mac_apps / "Godot.app" / BINARY, version)
    on_path = fake_godot(tmp_path / "bin/godot", version)
    env = {"GODOT_BIN": "/nowhere/godot", "PATH": str(tmp_path / "bin")}
    with pytest.raises(SystemExit) as error:
        godot_bin(env)
    message = str(error.value)
    assert "/nowhere/godot (GODOT_BIN): no such program" in message
    assert f"{on_path} (godot on PATH): {version}" in message
    assert f"{app} (app bundle): {version}" in message


def test_a_missing_godot_says_to_download_it_and_put_it_on_path(linux):
    with pytest.raises(SystemExit, match=r"Download Godot 4\.8 .* on your PATH"):
        godot_bin({"PATH": ""})


def test_a_file_that_cannot_run_is_passed_over(linux, tmp_path):
    broken = tmp_path / "broken"
    broken.write_text("#!/nowhere/sh\n")
    broken.chmod(0o755)
    [tried] = find_godot({"GODOT_BIN": str(broken), "PATH": ""})
    assert not tried.right
    assert "does not run" in tried.outcome


def test_a_later_godot_on_path_is_found_behind_a_wrong_one(linux, tmp_path):
    fake_godot(tmp_path / "first/godot", PATCH)
    second = fake_godot(tmp_path / "second/godot", RIGHT)
    path = os.pathsep.join([str(tmp_path / "first"), str(tmp_path / "second")])
    assert godot_bin({"PATH": path}) == second


def test_a_godot_that_prints_the_version_but_fails_is_passed_over(linux, tmp_path):
    failing = Path(fake_godot(tmp_path / "godot", RIGHT))
    failing.write_text(f"{failing.read_text()}exit 8\n")
    [tried] = find_godot({"GODOT_BIN": str(failing), "PATH": ""})
    assert not tried.right
    assert "exited with code 8" in tried.outcome


def test_a_relative_godot_bin_is_not_looked_up_on_path(linux, tmp_path, monkeypatch):
    fake_godot(tmp_path / "bin/godot", RIGHT)
    fake_godot(tmp_path / "here/godot", RIGHT)
    monkeypatch.chdir(tmp_path / "here")
    env = {"GODOT_BIN": "./godot", "PATH": str(tmp_path / "bin")}
    assert godot_bin(env) == "./godot"


def test_slot_count_reads_godot_slots():
    assert slot_count({"GODOT_SLOTS": "5"}) == 5
    assert slot_count({"GODOT_SLOTS": "0"}) == 1


@pytest.mark.parametrize(
    ("gigabytes", "cores", "slots"),
    [(16, 12, 4), (15.5, 12, 4), (7.7, 8, 2), (64, 12, 12), (2, 12, 1)],
)
def test_the_default_slots_fit_the_memory_and_the_cores(
    monkeypatch, gigabytes, cores, slots
):
    pages = {"SC_PHYS_PAGES": int(gigabytes * 2**18), "SC_PAGE_SIZE": 2**12}
    monkeypatch.setattr(godot.os, "sysconf", pages.get)
    monkeypatch.setattr(godot.os, "cpu_count", lambda: cores)
    assert slot_count({}) == slots
    assert slot_count({"GODOT_SLOTS": "auto"}) == slots
    assert slot_count({"GODOT_SLOTS": "many"}) == slots


def test_a_slot_is_free_again_after_its_block_ends(tmp_path):
    with godot_slot(slots=1, slot_dir=tmp_path):
        pass
    with godot_slot(slots=1, slot_dir=tmp_path):
        pass


def test_a_second_holder_waits_while_every_slot_is_taken(tmp_path, monkeypatch):
    waits = []

    def fake_sleep(seconds):
        waits.append(seconds)
        raise TimeoutError

    monkeypatch.setattr(godot.time, "sleep", fake_sleep)
    with (
        godot_slot(slots=1, slot_dir=tmp_path),
        pytest.raises(TimeoutError),
        godot_slot(slots=1, slot_dir=tmp_path),
    ):
        pass
    assert waits == [0.5]
