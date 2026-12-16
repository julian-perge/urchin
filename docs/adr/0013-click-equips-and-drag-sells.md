# Keep click to equip, and let a drag sell and delete

[#1](https://github.com/julian-perge/urchin/issues/1) asks for an ADR for any departure from the original that a player could notice. The specs [107-store](../../spec/107-store.md) and [107-inventory](../../spec/107-inventory.md) keep the port's click to equip, and no ADR recorded it. The project owner settled it in [#506](https://github.com/julian-perge/urchin/issues/506), and [#509](https://github.com/julian-perge/urchin/issues/509) builds it.

AS paths below are relative to `dev/source_files/action_script/`.

## What the original does

A press on a backpack cell picks the item up onto the cursor, and a second press puts it down (`DefineButton2_2985/BUTTONCONDACTION on(press).as:2-13`). The sell slot and the delete slot take whatever is on the cursor (`DefineButton2_3015/BUTTONCONDACTION on(press).as:2-6`). So a player equips, sells and deletes with two presses, and every item can be sold.

## What the port does

- A click on a backpack item equips it, and a click on a worn item takes it off. The click acts when the mouse button is released, not when it is pressed.
- A drag moves an item between cells and equip slots, sells it on the sell slot and destroys it on the delete slot. A drag sends no click, so the item that moves is the one the player grabbed.
- A worn item can be sold or destroyed with a drag too. A ware and a drop cannot, because they are not the player's yet.
- An item that cannot be equipped stays selected after a click. A click on the sell slot or the delete slot then acts on it.
- The Victory Window's backpack equips nothing. A click there selects the item, and the delete slot destroys it.

## Why

One click to equip is quicker than two presses. The original's cursor would mean rebuilding the Store, the Inventory and the Victory Window around one shared held item. When the click acted on the press, it equipped the item before a drag could start, so an item the player could wear could never be sold.

## Consequences

- `test/integration/test_backpack_drag.gd` pushes a real press, move and release through each Window.
- A change to the original's cursor is a new decision that supersedes this ADR.
