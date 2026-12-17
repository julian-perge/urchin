# Fails when a script in pyproject.toml has no `just` recipe. AGENTS.md says
# every extraction and conversion script has one, and extract_cs_intro and
# extract_cutscene_skip had none until a full regeneration tried to run them.
from __future__ import annotations

import os
import re
import shutil
import subprocess
import tomllib
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]


def test_every_extract_convert_and_export_script_has_a_recipe():
    scripts = tomllib.loads((ROOT / "pyproject.toml").read_text())["project"]["scripts"]
    recipes = set(
        re.findall(
            r"^([a-z][a-z0-9-]*)\b[^\n]*:",
            (ROOT / "justfile").read_text(),
            re.MULTILINE,
        )
    )
    missing = sorted(
        name
        for name in scripts
        if name.startswith(("extract_", "convert_", "export_"))
        and name.replace("_", "-") not in recipes
    )
    assert missing == []


def test_require_is_the_only_recipe_with_a_script_body():
    justfile = (ROOT / "justfile").read_text()
    scripted = re.findall(
        r"^([a-z][a-z0-9-]*)\b[^\n]*:[^\n]*\n    #!", justfile, re.MULTILINE
    )
    assert scripted == ["require"]
    assert not re.search(r"^\[[^'\n]*\bscript\b", justfile, re.MULTILINE)


@pytest.mark.skipif(shutil.which("just") is None, reason="needs just")
def test_just_reads_every_setting_of_the_env_example(tmp_path):
    example = (ROOT / ".env.example").read_text()
    settings, count = re.subn(r"^# (?=[A-Z_]+=)", "", example, flags=re.MULTILINE)
    assert count > 0
    dotenv = tmp_path / "settings"
    dotenv.write_text(settings)
    result = subprocess.run(
        ["just", "--dotenv-path", dotenv, "--evaluate"],
        cwd=ROOT,
        capture_output=True,
        text=True,
    )
    assert result.returncode == 0, result.stderr


@pytest.mark.skipif(
    os.name == "nt" or shutil.which("just") is None,
    reason="needs just and a POSIX shell",
)
def test_only_a_recipe_that_needs_godot_starts_it(tmp_path):
    started = tmp_path / "started"
    godot = tmp_path / "godot"
    godot.write_text(f"#!/bin/sh\ntouch '{started}'\necho 4.8.stable.official\n")
    godot.chmod(0o755)

    def just(*args: str) -> str:
        env = {**os.environ, "GODOT_BIN": str(godot)}
        return subprocess.run(
            ["just", *args],
            cwd=ROOT,
            env=env,
            capture_output=True,
            text=True,
            check=True,
        ).stdout

    just("--list")
    just("lookup", "--help")
    assert not started.exists()
    assert just("find-godot").strip() == str(godot)
    assert just("godot", "--version").strip() == "4.8.stable.official"


@pytest.mark.skipif(
    os.name == "nt" or shutil.which("just") is None,
    reason="needs just and a POSIX shell",
)
def test_doctor_names_a_missing_uv(tmp_path):
    (tmp_path / "bash").symlink_to(shutil.which("bash"))
    result = subprocess.run(
        [shutil.which("just"), "doctor"],
        cwd=ROOT,
        env={**os.environ, "PATH": str(tmp_path)},
        capture_output=True,
        text=True,
    )
    assert result.returncode == 1
    assert "missing uv" in result.stderr
