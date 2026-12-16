# The "New Achievement!" banner, the original's ach_Display (DefineSprite 2836),
# which the Hub frame, Navigation, places at (400, 97.5):
#
#   assets/ui/achievement_banner/plate.png       - the plate with its filter
#   assets/ui/achievement_banner/plate_white.png - the plate as its white frames
#                                                  draw it
#   assets/ui/achievement_banner/banner.json     - where the banner, its plate
#                                                  and its two texts go, and the
#                                                  plate's scale, offset and
#                                                  whiteness on each frame
#
# Frame 1 runs stop() and shows nothing. awardAch() starts the clip with play()
# (frame_46/DoAction_2.as:8), and frame 2 fills the two texts from ACHSAY and
# ACH. The plate shrinks onto its place, blinks white, holds, and slides up off
# the Stage. Then the clip loops to frame 1 and stops.
#
# Run: uv run extract_achievement_banner
from __future__ import annotations

import json
import sys

from urchin_dev import REPO_ROOT, WEB_SWF, png
from urchin_dev.swf import label_layout, render, strip, timeline
from urchin_dev.swf.extract.battle_screen import IDENTITY_COLOR_TRANSFORM, rect_entry
from urchin_dev.swf.swf_index import SwfIndex, character_kind, edit_text, read_swf

OUT_DIR = REPO_ROOT / "assets" / "ui" / "achievement_banner"
PLATE_PNG = OUT_DIR / "plate.png"
WHITE_PNG = OUT_DIR / "plate_white.png"
LAYOUT_JSON = OUT_DIR / "banner.json"

BANNER = 2836
PLATE_NAME = "ach_Plate"
TEXT_VARIABLES = {"title": "ach_Say", "name": "ach_Say2"}
HUB_FRAME = "Navigation"
WHITE_COLOR_TRANSFORM = (0, 0, 0, 256, 255, 255, 255, 0)
ZOOM = 4.0


def motion(index: SwfIndex, sprite: int) -> list[dict | None]:
    """-> one entry per frame of `sprite`: the plate's scale, its offset in
    design px and whether it is drawn white, or None for a frame that shows
    nothing. Raises for a frame that does anything else to the plate."""
    entries = []
    for number, layers in enumerate(timeline.frames(index, sprite), start=1):
        if not layers:
            entries.append(None)
            continue
        where = f"{sprite} frame {number}"
        if len(layers) != 1:
            raise RuntimeError(f"{where} shows {len(layers)} layers, want 1")
        (layer,) = layers.values()
        if layer.name != PLATE_NAME:
            raise RuntimeError(f"{where} shows {layer.name!r}, want {PLATE_NAME!r}")
        scale_x, skew_x, skew_y, scale_y, x, y = layer.matrix
        if scale_x != scale_y or (skew_x, skew_y) != (0, 0):
            raise RuntimeError(f"{where} places {PLATE_NAME} with {layer.matrix}")
        transform = layer.color_transform or IDENTITY_COLOR_TRANSFORM
        if transform not in (IDENTITY_COLOR_TRANSFORM, WHITE_COLOR_TRANSFORM):
            raise RuntimeError(f"{where} has the color transform {transform}")
        entries.append(
            {
                "scale": scale_x,
                "white": transform == WHITE_COLOR_TRANSFORM,
                "x": x / render.TWIPS,
                "y": y / render.TWIPS,
            }
        )
    return entries


def text_fields(index: SwfIndex, plate: int) -> dict[str, int]:
    """-> {name in the JSON: edit text id} for the two texts of the plate."""
    by_variable = {
        edit_text(index, layer.character_id).variable_name: layer.character_id
        for layer in timeline.frames(index, plate)[0].values()
        if character_kind(index, layer.character_id) == "edittext"
    }
    if set(by_variable) != set(TEXT_VARIABLES.values()):
        raise RuntimeError(f"{plate} holds the texts {sorted(by_variable)}")
    return {name: by_variable[variable] for name, variable in TEXT_VARIABLES.items()}


def main():
    index = read_swf(WEB_SWF)
    hub_frame = timeline.frame_of(index, 0, HUB_FRAME)
    layers = timeline.frames(index, 0)[hub_frame - 1]
    (depth,) = [d for d, layer in layers.items() if layer.character_id == BANNER]
    position = render.placement_origin(index, 0, hub_frame, BANNER)

    entries = motion(index, BANNER)
    at_rest = [
        n for n, entry in enumerate(entries, start=1) if entry and entry["scale"] == 1
    ]
    rest = next(n for n in at_rest if not entries[n - 1]["white"])
    white = next(n for n in at_rest if entries[n - 1]["white"])
    place = entries[rest - 1]
    if (entries[white - 1]["x"], entries[white - 1]["y"]) != (place["x"], place["y"]):
        raise RuntimeError(f"{BANNER} frames {rest} and {white} differ in place")

    plate = timeline.frames(index, BANNER)[rest - 1][1].character_id
    fields = text_fields(index, plate)
    stripped = strip.strip_list(
        WEB_SWF,
        {
            field: "the author's placeholder text, which the game fills at runtime"
            for field in fields.values()
        },
    )
    jobs = [
        render.Job(
            0,
            hub_frame,
            ZOOM,
            strip=tuple(stripped),
            only_depths=(depth,),
            goto=((depth, frame),),
        )
        for frame in (rest, white)
    ]
    with render.frames(WEB_SWF, jobs) as rendered:
        trimmed = render.trim_union(rendered)
        if trimmed is None:
            raise RuntimeError(f"{BANNER} rendered empty")
        OUT_DIR.mkdir(parents=True, exist_ok=True)
        for piece, path in zip(trimmed, (PLATE_PNG, WHITE_PNG), strict=True):
            png.save(piece.image, path)
    x, y, w, h = trimmed[0].rect

    layout = {
        "fps": index.frame_rate,
        "frames": entries,
        "plate": rect_entry(
            (x - position[0] - place["x"], y - position[1] - place["y"], w, h)
        ),
        "position": {"x": position[0], "y": position[1]},
        "texts": {
            name: label_layout.text_layout(
                edit_text(index, field), render.placement_origin(index, plate, 1, field)
            )
            for name, field in fields.items()
        },
    }
    LAYOUT_JSON.write_text(json.dumps(layout, indent=1, sort_keys=True) + "\n")
    print(f"wrote {LAYOUT_JSON}", file=sys.stderr)


if __name__ == "__main__":
    main()
