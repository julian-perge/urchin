# Zone hub

The hub is the zone's art with orbs on it: the story fight (red), the store
(blue) and the training orb (yellow), plus info spots. The hotbar at the
bottom opens the Inventory, Abilities, Options and Achievements windows, saves
the game, resets the abilities, opens the World map and quits to the main menu.
It also shows the zone title, subtitle and stage.

## Sub-features

- `hub-orbs` shows the story, store and training orbs of the zone.
- `hub-info` opens the card of an info spot.
- `hub-hotbar` opens each window from its hotbar button.
- `hub-save` writes the save and shows a card.
- `hub-respec` takes the Respec price and opens the Abilities window.
- `hub-map` opens the World map and travels to a zone.
- `hub-quit` returns to the main menu.
- `hub-zone-label` shows the zone title, subtitle and stage.

## How to get to it (user POV)

- Load a saved game from the main menu.
- Win a battle, then click `Proceed` in the Victory window. Not yet driven. A
  retreat goes to the main menu, not to the hub.

## Driving it with urchin_verify

Preconditions:

- `$V launch v --preset rich:1`, then the `menu-load` steps in
  [main-menu.md](./main-menu.md). The `rich` preset is in Zone 1, Stage 11.

- **Zone label.** Run `$V node v Hotbar/ZoneTitleSlot/ZoneTitle Hotbar/ZoneSubtitleSlot/ZoneSubtitle Hotbar/StageSlot/StageLabel`.
  The texts are `Zone 1`, `New Alcatraz: The Iron Prison` and `Stage 11`.
- **Orbs.** Run `$V tree v ZoneHost --depth 3`. `Zone1` holds
  `StoryFight`, `ItemStore` and `TrainingFight`. Each orb is an Area2D,
  and its `Control` child gives the rect to click, such as
  `ZoneHost/Zone1/StoryFight/Control`.
- **Hotbar window.** Run `$V click v InventoryButton --label hub-inventory --wait 1000`.
  `$V tree v --depth 1` lists `InventoryWindow`. Close it with
  `$V click v InventoryWindow/WindowShell/CloseButton`.
- **The other windows.** Click `AbilitiesButton`, `OptionsButton` and
  `AchievementsButton` the same way. `AbilitiesWindow`, `OptionsWindow` and
  `AchievementsWindow` show, and each one closes the window before it. Their
  close buttons are `AbilitiesWindow/WindowShell/CloseButton`,
  `OptionsWindow/WindowShell/CloseButton` and `AchievementsWindow/CloseButton`.
- **Info spot.** Run `$V click v ZoneHost/Zone1/InfoSpot1 --label hub-info`.
  `$V node v HubCard/Title` reads `Gordon 'Fast-Hands' Smith`. Close the card
  with `HubCard/CloseButton`.
- **Respec.** Run `$V click v RespecButton --label hub-respec --wait 800`. The
  screenshot shows `Re-spec successful.` over the Abilities window. The price is
  7 with the `rich` preset.
- **Save.** Run `$V click v SaveButton --label hub-save --wait 800`.
  `$V node v HubCard/Body` reads `Your game has been saved!`, and the `euro`
  line of `saves/slot1.tres` under `$V userdir v` has the money of now.
  Close the card with `HubCard/CloseButton`.
- **World map.** Run `$V click v ZoneMapButton --label map-open --wait 1000`.
  `ZoneMapOverlay` shows, and `Hotbar` and `ZoneHost` are hidden. Run
  `$V click v ZoneMapOverlay/Zones/Zone2 --label map-zone2 --wait 1500`. The map
  is hidden, the zone title reads `Zone 2` and the stage `Stage 14`.
- **Quit.** Run `$V click v Hotbar/QuitSlot/QuitButton --label hub-quit --wait 2000`.
  `$V tree v --depth 1` prints `scene res://scenes/main_menu.tscn`.
- **Proof.** The hub screenshot after load, the label texts, and a
  screenshot of each window you opened.

## Gotchas

- While a window is open, the hub art (`ZoneHost`) is hidden, so `click`
  refuses an orb. Close the window first.
- The only way out of the World map is a click on an open zone. The zone you are
  in works too. The map has no close button, Escape does nothing, and
  `ZoneMapButton` is hidden under it, so `click` refuses it. A script that
  does not check the answer then stays on the map. A run of 2026-12-15 did that
  for 64 pictures.
- Hidden windows stay in the tree. Use the full path of a close button.
- Other zones use `Zone2` to `Zone7` under `ZoneHost`. Travel there on the World
  map, or use a zone preset such as `zone3_boss`. Zone 7 is hidden on the map
  with `rich`. The `zone7_boss` preset reaches it. Not yet driven.
- The story, store and training orbs are not in every zone. Zone 7 has no
  training orb.
