from __future__ import annotations

import shutil

import pytest
from urchin_dev import CONVERTED_JSON
from urchin_dev.convert import battles, buffs, items, moves, units

OUTPUTS = [
    (battles, ["battles.json"]),
    (buffs, ["buffs.json"]),
    (items, ["items.json", "converted_item_by_id.json"]),
    (moves, ["moves_abilities.json", "converted_moves_by_id.json"]),
    (units, ["units.json", "converted_units_by_id.json"]),
]


@pytest.mark.parametrize(
    ("converter", "outputs"), OUTPUTS, ids=lambda value: getattr(value, "__name__", "")
)
def test_a_converter_writes_the_committed_json(
    converter, outputs, tmp_path, monkeypatch
):
    for source in CONVERTED_JSON.glob("converted_*_by_id.json"):
        if source.name not in outputs:
            shutil.copy(source, tmp_path)
    monkeypatch.setattr(converter, "CONVERTED_JSON", tmp_path)
    converter.main()
    drifted = [
        name
        for name in outputs
        if (tmp_path / name).read_text() != (CONVERTED_JSON / name).read_text()
    ]
    assert drifted == []
