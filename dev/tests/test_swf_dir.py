# These tests need no SWF. They run urchin_dev from a real git worktree that is
# outside its main checkout, and read which folder it takes the SWFs from.
from __future__ import annotations

import os
import shutil
import subprocess
import sys
from pathlib import Path

import pytest
import urchin_dev
from urchin_dev.swf.swf_index import read_swf

PRINT_DIR = "import urchin_dev as u; print(u.SWF_DIR, u.SWF_SOURCE, sep='\\n')"
REQUIRE = "import urchin_dev as u; u.require_swf(u.WEB_SWF)"


def git(folder: Path, *args: str) -> None:
    identity = ["-c", "user.name=t", "-c", "user.email=t@example.com"]
    subprocess.run(["git", *identity, *args], cwd=folder, check=True)


def python(checkout: Path, code: str, **env: str) -> subprocess.CompletedProcess[str]:
    unset = {k: v for k, v in os.environ.items() if k != "URCHIN_SWF_DIR"}
    return subprocess.run(
        [sys.executable, "-c", code],
        env={**unset, "PYTHONPATH": str(checkout / "dev"), **env},
        cwd=checkout,
        capture_output=True,
        text=True,
    )


@pytest.fixture
def checkouts(tmp_path, monkeypatch) -> tuple[Path, Path]:
    for name in [name for name in os.environ if name.startswith("GIT_")]:
        monkeypatch.delenv(name)
    main = tmp_path.resolve() / "main"
    worktree = tmp_path.resolve() / "elsewhere/worktree"
    package = main / "dev/urchin_dev"
    package.mkdir(parents=True)
    shutil.copy(Path(urchin_dev.__file__), package)
    git(main, "init", "-q")
    git(main, "add", ".")
    git(main, "commit", "-q", "-m", "package")
    git(main, "worktree", "add", "-q", "--detach", str(worktree))
    return main, worktree


def test_every_checkout_reads_the_swfs_of_the_main_one(checkouts):
    main, worktree = checkouts
    for checkout in (main, worktree):
        for unset in ({}, {"URCHIN_SWF_DIR": ""}):
            lines = python(checkout, PRINT_DIR, **unset).stdout.splitlines()
            assert lines == [str(main), "main checkout"]


def test_urchin_swf_dir_wins(checkouts, tmp_path):
    _, worktree = checkouts
    result = python(worktree, PRINT_DIR, URCHIN_SWF_DIR=str(tmp_path))
    assert result.stdout.splitlines() == [str(tmp_path), "URCHIN_SWF_DIR"]


def test_a_missing_swf_names_the_folder_and_the_fix(checkouts):
    main, worktree = checkouts
    result = python(worktree, REQUIRE)
    assert result.returncode == 1
    assert f"no SWF at {main / 'sonny-2-2900.swf'}" in result.stderr
    assert "set URCHIN_SWF_DIR" in result.stderr
    (main / "sonny-2-2900.swf").touch()
    assert python(worktree, REQUIRE).returncode == 0


def test_reading_a_missing_swf_names_it(tmp_path):
    with pytest.raises(SystemExit, match="no SWF at .*gone.swf"):
        read_swf(tmp_path / "gone.swf")
