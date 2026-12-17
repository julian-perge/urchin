# export_swf_sources.py
# Regenerates everything in source_files/ from the two SWFs in SWF_DIR,
# using ffdec (JPEXS decompiler CLI at ~/.local/bin/ffdec):
#   source_files/action_script/  - full script export of the web SWF (~2s)
#   source_files/swf_xml/        - swf2xml dumps of BOTH SWFs, only with --xml
#
# The extractors read geometry from the SWFs through swf_index.py and
# timeline.py, and nothing reads the dumps. They stay in LFS so they can be
# grepped, but a rewrite after any ffdec update adds ~284 MB to LFS, so it
# only happens when asked for.
#
# Run: uv run export_swf_sources [--xml]
from __future__ import annotations

import shutil
import sys

from urchin_dev import (
    ACTION_SCRIPT,
    FFDEC,
    STEAM_SWF,
    STEAM_SWF_XML,
    SWF_XML,
    WEB_SWF,
    WEB_SWF_XML,
    require_swf,
)
from urchin_dev.run import run as run_command


def run(args):
    print("$", " ".join(str(a) for a in args), file=sys.stderr)
    run_command(args)


def main():
    require_swf(WEB_SWF)
    if "--xml" in sys.argv[1:]:
        require_swf(STEAM_SWF)
    SWF_XML.mkdir(parents=True, exist_ok=True)
    ACTION_SCRIPT.parent.mkdir(parents=True, exist_ok=True)
    # Full script export lands in <dir>/scripts/ - export to a temp sibling
    # then keep the scripts tree as action_script/.
    tmp = ACTION_SCRIPT.parent / "_action_script_export"
    run([FFDEC, "-export", "script", tmp, WEB_SWF])
    if ACTION_SCRIPT.exists():
        shutil.rmtree(ACTION_SCRIPT)
    (tmp / "scripts").rename(ACTION_SCRIPT)
    shutil.rmtree(tmp)
    if "--xml" in sys.argv[1:]:
        run([FFDEC, "-swf2xml", WEB_SWF, WEB_SWF_XML])
        run([FFDEC, "-swf2xml", STEAM_SWF, STEAM_SWF_XML])
    # Every image asset: raw bitmaps, shape renders (2x), full frame renders
    # (2x) - the frame renders are the ground truth for screen layouts.
    assets = SWF_XML.parent / "exported_assets"
    run([FFDEC, "-export", "image", assets / "images", WEB_SWF])
    run(
        [
            FFDEC,
            "-zoom",
            "2",
            "-format",
            "shape:png",
            "-export",
            "shape",
            assets / "shapes",
            WEB_SWF,
        ]
    )
    run([FFDEC, "-zoom", "2", "-export", "frame", assets / "frames", WEB_SWF])
    # Keep Godot from importing the export tree.
    (SWF_XML.parent / ".gdignore").touch()


if __name__ == "__main__":
    main()
