from __future__ import annotations

import struct

import pytest
from test_swf_index import bits, place2, swf, tag
from urchin_dev.swf.extract import achievement_banner
from urchin_dev.swf.swf_index import (
    TAG_DEFINE_SHAPE,
    TAG_DEFINE_SPRITE,
    TAG_END,
    TAG_SHOW_FRAME,
    parse_swf,
)

SHOW = tag(TAG_SHOW_FRAME)
PLATE = 20
BANNER = 21


def translate(tx: int, ty: int) -> bytes:
    return bits((0, 1), (0, 1), (12, 5), (tx, 12), (ty, 12))


def tint(multiplier: int, added: int) -> bytes:
    return bits(
        (1, 1),
        (1, 1),
        (10, 4),
        *[(multiplier, 10)] * 3,
        (256, 10),
        *[(added, 10)] * 3,
        (0, 10),
    )


def motion(*frames: bytes) -> list[dict | None]:
    shape = tag(TAG_DEFINE_SHAPE, struct.pack("<H", 10) + b"\0\0\0\0\0")
    plate = struct.pack("<HH", PLATE, 1) + place2(1, cid=10) + SHOW + tag(TAG_END)
    body = struct.pack("<HH", BANNER, len(frames)) + b"".join(frames) + tag(TAG_END)
    index = parse_swf(
        swf(shape + tag(TAG_DEFINE_SPRITE, plate) + tag(TAG_DEFINE_SPRITE, body), SHOW)
    )
    return achievement_banner.motion(index, BANNER)


def test_the_motion_holds_each_frames_place_and_whiteness():
    assert motion(
        SHOW,
        place2(1, cid=PLATE, name="ach_Plate", matrix=translate(-39, -122)) + SHOW,
        place2(1, move=True, cxform=tint(0, 255)) + SHOW,
        place2(1, move=True, matrix=translate(-39, -144), cxform=tint(256, 0)) + SHOW,
    ) == [
        None,
        {"scale": 1.0, "white": False, "x": -1.95, "y": -6.1},
        {"scale": 1.0, "white": True, "x": -1.95, "y": -6.1},
        {"scale": 1.0, "white": False, "x": -1.95, "y": -7.2},
    ]


def test_a_half_white_plate_is_refused():
    with pytest.raises(RuntimeError, match="frame 1 has the color transform"):
        motion(place2(1, cid=PLATE, name="ach_Plate", cxform=tint(128, 127)) + SHOW)
