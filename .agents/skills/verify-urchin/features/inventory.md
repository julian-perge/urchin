# Inventory

The inventory window shows the player's doll with seven equip slots, the
experience bar, the element bars (Piercing, Defense and the others), the
party faces, and a 6x6 item grid with the delete slot.

## Sub-features

- `inventory-open` opens the window from the hotbar and closes it with the x.
- `inventory-equip` moves an item between the grid and an equip slot, with one
  click or by drag.
- `inventory-delete` destroys an item through a drag onto the delete slot.
- `inventory-party` shows a companion's gear from the party faces.
- `inventory-deploy` changes the Deployed pair with Shift and a click on a
  party face. Not yet driven, because the harness cannot hold Shift during a
  click.

## How to get to it (user POV)

- Click the first hotbar button (`InventoryButton`) in the hub.

## Driving it with urchin_verify

Preconditions:

- `$V launch v --preset rich:1`, then the `menu-load` steps in
  [main-menu.md](./main-menu.md).

- **Open.** Run `$V click v InventoryButton --label inventory-open --wait 1000`.
  `$V tree v InventoryWindow --depth 1` lists `LeftPanel`, `CenterPanel`,
  `PartyFaces` and `RightColumn`. `ExperienceLabel` reads `Experience:`.
- **Find the slots.** Run `$V tree v InventoryWindow --depth 6 --paths`.
  The equip slots are `Slot0` to `Slot6` under `EquipDollView`, and the
  grid slots are `Slot0` to `Slot5` in each of six rows under
  `RightColumn`.
- **Take off.** Run `$V click v InventoryWindow/LeftPanel/Content/EquipDollView/Slot5 --label inventory-unequip`.
  Sonny's pipe moves to the first free cell, and the Strength label
  `InventoryWindow/CenterPanel/Content/StatValues/Row1/Label` goes from 13 to 7.
- **Equip.** Run `$V click v InventoryWindow/RightColumn/Grid/Row0/Slot0 --label inventory-equip-click`,
  and Strength is 13 again. For the drag, take the pipe off again, read both centers with
  `$V node` and use one `send` with a `mouse_drag` from the cell to the equip
  slot.
- **Delete.** One `send` with a `mouse_drag` from a grid slot's center to the
  center of `InventoryWindow/RightColumn/DeleteSlot` empties the cell. The
  money stays the same.
- **Party.** Run `$V click v InventoryWindow/PartyFaces/Face1/Parts/HitButton --label inventory-party`.
  `InventoryWindow/LeftPanel/Content/Header/NameRow/NameLabel` reads `Veradux`.
  `Face0` is Sonny.
- **Close.** Run `$V click v InventoryWindow/WindowShell/CloseButton`.
- **Proof.** The screenshot of the open window and of the hub after close.

## Gotchas

- A bare `CloseButton` used to hit the hidden Store window's button. The
  harness now takes the first visible match, but a full path is safer.
- The `rich` preset starts with an empty grid. Take off an item Sonny wears to
  have one to equip.
- A refused click shows its reason in
  `InventoryWindow/LeftPanel/Content/StatusLabel`. A refused
  drag shows nothing.
