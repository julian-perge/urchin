from __future__ import annotations

import os
import shutil
import subprocess
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]

pytestmark = pytest.mark.skipif(
    os.name == "nt" or shutil.which("just") is None,
    reason="needs just and a POSIX shell",
)


def require_godot(folder: Path, version: str) -> subprocess.CompletedProcess[str]:
    godot = folder / "godot"
    godot.write_text(f"#!/bin/sh\necho {version}\n")
    godot.chmod(0o755)
    return subprocess.run(
        ["just", "require-godot"],
        cwd=ROOT,
        env={**os.environ, "GODOT_BIN": str(godot)},
        capture_output=True,
        text=True,
    )


def test_the_pinned_version_passes(tmp_path: Path):
    assert require_godot(tmp_path, "4.8.stable.official.6b1d9928d").returncode == 0


@pytest.mark.parametrize(
    "version", ["4.7.2.stable.official.ed1daf0bf", "4.8.1.stable.official.0123456ab"]
)
def test_another_version_stops_the_recipe_and_is_named(tmp_path: Path, version: str):
    result = require_godot(tmp_path, version)
    assert result.returncode == 1
    assert version in result.stderr
    assert "needs 4.8" in result.stderr
