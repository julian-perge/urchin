# godot.py
# Finds the Godot that every urchin command runs, and limits how many Godot
# processes run at once. The limit keeps parallel agents from running more Godot
# processes than the machine has memory for.
from __future__ import annotations

import os
import shutil
import subprocess
import sys
import tempfile
import time
from collections.abc import Iterator, Mapping
from contextlib import ExitStack, contextmanager
from dataclasses import dataclass
from pathlib import Path
from typing import IO

# 4.8.1 is another version. The move from 4.7.2 to 4.8 rewrote thousands of
# tracked .import files (julian-perge/urchin#531 and #533).
GODOT_VERSION = "4.8"
APP_FOLDERS = (
    (Path.home() / "Applications", Path("/Applications"))
    if sys.platform == "darwin"
    else ()
)
SLOT_DIR = Path(tempfile.gettempdir()) / "urchin-godot-slots"
# The owner allows 3 to 4 Godot processes on a Mac with 16 GB of memory.
GB_PER_GODOT = 4


@dataclass(frozen=True)
class Tried:
    """A Godot that the search looked at. The outcome is the version that it
    printed, or why it can't be used."""

    source: str
    path: str
    outcome: str

    @property
    def right(self) -> bool:
        return self.outcome.startswith(f"{GODOT_VERSION}.stable.")

    def __str__(self) -> str:
        return f"{self.path} ({self.source}): {self.outcome}"


def places(env: Mapping[str, str]) -> Iterator[tuple[str, str]]:
    """Each place to look, as its name and a path or command. A bundle named
    for the version comes before PATH and Godot.app, because Homebrew owns
    those two and moves them to a new version without asking."""
    if env.get("GODOT_BIN"):
        yield "GODOT_BIN", env["GODOT_BIN"]
    binary = "Contents/MacOS/Godot"
    for folder in APP_FOLDERS:
        yield "app bundle", str(folder / f"Godot-{GODOT_VERSION}.app" / binary)
    for folder in dict.fromkeys(filter(None, env.get("PATH", "").split(os.pathsep))):
        yield "godot on PATH", str(Path(folder, "godot"))
    for folder in APP_FOLDERS:
        yield "app bundle", str(folder / "Godot.app" / binary)


def version_of(path: str) -> str:
    try:
        result = subprocess.run(
            [path, "--version"], capture_output=True, text=True, timeout=30
        )
    except OSError as error:
        return f"does not run ({error.strerror})"
    except subprocess.TimeoutExpired:
        return "printed no version in 30 s"
    if result.returncode != 0:
        return f"exited with code {result.returncode}"
    return result.stdout.strip() or "printed no version"


def find_godot(env: Mapping[str, str] | None = None) -> list[Tried]:
    """Each Godot tried, in order. The search stops at the first one of the
    right version, so only the last one can be right."""
    env = os.environ if env is None else env
    tried = []
    for source, command in places(env):
        # Path drops the ./ of a relative path, which would then match on PATH.
        if command.startswith("~"):
            command = str(Path(command).expanduser())
        path = shutil.which(command, path=env.get("PATH"))
        if path:
            tried.append(Tried(source, path, version_of(path)))
        elif source == "GODOT_BIN":
            tried.append(Tried(source, command, "no such program"))
        if tried and tried[-1].right:
            break
    return tried


def no_godot(tried: list[Tried]) -> str:
    url = f"https://godotengine.org/download/archive/{GODOT_VERSION}-stable/"
    place = (
        f"save it as {APP_FOLDERS[0]}/Godot-{GODOT_VERSION}.app"
        if APP_FOLDERS
        else "put it on your PATH as `godot`"
    )
    found = "".join(f"\n  tried {godot}" for godot in tried)
    return (
        f"error: found no Godot {GODOT_VERSION}, the only version urchin runs on."
        f"{found}\nDownload Godot {GODOT_VERSION} from {url} and {place}."
    )


def godot_bin(env: Mapping[str, str] | None = None) -> str:
    """The Godot to run. Exits with what was tried when none is right. A
    GODOT_BIN that is not right is passed over with a note, because a shell
    profile can name the Godot that Homebrew updates."""
    tried = find_godot(env)
    if not tried or not tried[-1].right:
        raise SystemExit(no_godot(tried))
    if tried[0].source == "GODOT_BIN" and not tried[0].right:
        print(f"note: not {tried[0]}. Using {tried[-1].path}.", file=sys.stderr)
    return tried[-1].path


def main() -> None:
    print(godot_bin())


def memory_gb() -> int:
    """The memory of the machine, or 0 on Windows, which has no os.sysconf. It
    is rounded, because Linux reports a bit less than the machine has."""
    if not hasattr(os, "sysconf"):
        return 0
    return round(os.sysconf("SC_PHYS_PAGES") * os.sysconf("SC_PAGE_SIZE") / 2**30)


def default_slots() -> int:
    return max(1, min(os.cpu_count() or 1, memory_gb() // GB_PER_GODOT))


def slot_count(env: Mapping[str, str] | None = None) -> int:
    """$GODOT_SLOTS, the most Godot processes that run at once. The memory and
    the CPU cores of the machine decide when it is unset or not a number."""
    env = os.environ if env is None else env
    try:
        return max(1, int(env.get("GODOT_SLOTS", "")))
    except ValueError:
        return default_slots()


@contextmanager
def godot_slot(
    slots: int | None = None, slot_dir: Path | None = None
) -> Iterator[None]:
    """Holds one of `slots` lock files until the block ends, and waits when all
    of them are held. The operating system drops a lock when its process dies,
    so a crashed run never leaves a slot taken."""
    slots = slot_count() if slots is None else slots
    slot_dir = SLOT_DIR if slot_dir is None else slot_dir
    slot_dir.mkdir(parents=True, exist_ok=True)
    with ExitStack() as stack:
        files = [
            stack.enter_context((slot_dir / f"slot-{n}.lock").open("w"))
            for n in range(slots)
        ]
        while not any(try_lock(file) for file in files):
            time.sleep(0.5)
        yield


def try_lock(file: IO[str]) -> bool:
    # Windows has no fcntl, and the search for Godot has to load there.
    import fcntl

    try:
        fcntl.flock(file, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        return False
    return True
