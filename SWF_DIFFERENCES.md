# Web SWF vs Steam SWF differences

Tracking file for divergences found between the original web release (`sonny-2-2900.swf`) and the Steam rebundle (`SONNY2.swf`), both in the SWF folder that `just doctor` prints. Both builds define game content the same way -
imperative AVM1 call sequences in frame 42 (`createNewUnitKrin(...)` / `createNewBattle()` / `addNewMove(...)`, etc.) - decompilable with `ffdec -export script`; neither embeds a structured data
format. The readable decompiled code in `source_files/action_script_curated/` is the web release's script (the full ffdec export lives at `source_files/action_script/`).

The raw dumps in `dev/data_json/` are a different thing entirely: a runtime capture of the Steam build's live `_root` arrays taken while the game was running, not anything ffdec or a script
extracts from the SWF itself - confirmed by local variables from inside `krinAddNewUnit` (e.g. `beubUBv`) turning up as object keys, and by top-level names (`UNITS`, `ITEMS`, etc.) that appear
nowhere in either SWF's AS. There is no repo script that produces them and, since they're a point-in-time capture rather than a deterministic export, there cannot be one - they're committed as-is
(restored 2026-08-17 from `git show ccf7375^:python_conversion_scripts/data_json/<file>` after being accidentally deleted alongside the old `python_conversion_scripts/` dir; `convert/*.py` now call
`require_data_json()` and fail with that same restore command if a dump is missing). The data pipeline consumes these Steam-shaped dumps; the web AS3 is the ground truth for semantics and is what
resolved the two bugs below.

## Confirmed identical

- **Game content counts match**: 480 moves, 471 buffs, 450 items, 75 units, ~100 battles in both. (Checked earlier in the revival, 2026-07-18.)
- **Battle definitions use the same unit id numbers** in both (verified via battle 200/202 rosters matching zone content in both id spaces).
- **Full field-by-field parity, verified 2026-08-17.** A throwaway parser (not committed - reconstructing it would mean re-deriving the `for..in` enumeration-order quirks below from scratch) walked
  the web AS3's `frame_42` data blocks directly - `addNewMove`/`addNewBuffKrin`/`createNewUnitKrin`/`createNewBattle`/`createNewItemKrin` calls plus every stateful follow-up line (`_root.hackMove[N] =`,
  `jesivie.field =`, `rengi.field.push(...)`, the `Krin.HealthUP`/`PIU`/`DIU` accumulators reset by `allClearKrinItem()`) - and compared the result field-by-field against `dev/converted_json/*.json`.
  Zero content drift across all five tables: 479/479 moves, 470/470 buffs, 75/75 units, and all 449 items match exactly, including the fully-derived stats (`createNewItemKrin`'s price formula,
  `getStat`/`respecValue`, and the piercing/defense stat-to-tooltip text). All 99 battles match content-for-content once compared by creation order rather than by the `id` field (see the next bullet).
  The only fields intentionally left uncompared: item `looks` (the dump captures it as `Undefined` for every item - `convert_items.py` already sources it from the separate
  `dev/urchin_dev/swf/extract/item_looks.py`, not from `data_json` at all) and battle `id`/`id_name` (see below).
  - Two things that looked like drift turned out to be genuine bugs in the *original web build itself*, faithfully carried through to both the Steam dump and `converted_json`: buff id 416
    references `_root.KrinLang[KLangChoosen].AUX[30]` (frame_42/DoAction_10.as:3154) - no `AUX` table exists, only `AUX1`/`AUX2`/`AUX3` - so its `25_tooltip_description` is `Undefined` on both sides.
    And `createNewItemKrin`'s "for" loop over the 5-slot `statUpdater` array (health/strength/magic/speed/focus) enumerates in *descending* index order, while the same loop over the 8-slot
    `statUpdaterP`/`statUpdaterD` (piercing/defense per element) enumerates *ascending* - the AS2 `for..in` order rule in DECODED_ALGORITHMS.md ("for..in order over arrays"), not a bug, but one that had to be matched exactly to get
    `tool_tip_alt`'s sentence order to agree.
  - **Battle `id` is not `battleCreationID`'s value at creation time.** `battleCreationID = N;` jump statements (nine of them, reserving per-zone id blocks: 49, 99, 199, 299, 399, 499, 599, 699, 999)
    retroactively relabel the *previous* battle - the one whose properties were just being set - rather than the next one; the following `createNewBattle()` then continues incrementing from the
    jumped value. Confirmed by comparing all 99 battles by creation-order position instead of by `id`: zero content mismatches. A real regenerator would need this rule; this investigation didn't need
    to fully pin it down since position-alignment already proved the underlying data has no drift.

    **2026-08-18: pinned down and fixed** for 3 of the 9 reset points (199/499/599, mislabeling zone 1/4/5's true final story battle - 109/409/513 - as the next block's
    seed id instead). `dev/urchin_dev/convert/battles.py`'s `MISLABELED_BATTLE_IDS` corrects these at conversion time.

    **Corrected (2026-11-07): the other 6 reset points matter too.** This note used to say they don't land on a battle any current zone formula needs. Each of them stamps the battle
    populated just before it, so 49/99/299/399/699/999 are AS battles 2/55/212/308/603/703 (`frame_42/DoAction_14.as:325, 365, 750, 884, 1301, 1368`). 299, 399, 699 and 999 are the zone
    2, 3, 6 and 7 bosses under `zone * 100 + progress`, and 49 is the tutorial, battle 2 (`frame_165/DoAction.as:2`). Only 99, AS battle 55, is unreachable: its only launcher sits on the zone
    hub's `BETA` frame, which needs `Krin.betaMode`, and nothing sets that to true (`frame_41/DoAction_2.as:15, 33-36`).

    **Fixed (2026-11-07):** `MISLABELED_BATTLE_IDS` corrects these six too, so all 99 converted battles carry the id `createNewBattle` gives them.

## Bugs introduced by the Steam restructuring (fixed in the conversion pipeline)

- **Two units carry wrong ids in the Steam data** (fixed in `dev/urchin_dev/convert/units.py` `ID_CORRECTIONS`, 2026-07-18). The web SWF assigns unit ids from a sequential counter that is manually jumped twice
  (`createUnitKrinCount = 19` immediately after creating Doctor Hedger, `createUnitKrinCount = 39` immediately after ZPCI Sniper - `frame42/sonny2_createNewUnitKrin.txt`). The Steam data recorded the
  POST-jump counter value as those two units' `id` fields:
  - Doctor Hedger: Steam says 19, true id is **15** (battles 54/107 reference 15).
  - ZPCI Sniper: Steam says 39, true id is **34** (battle 212 references 34; the Steam data labels that battle 299, see the `battleCreationID` note above).

  No battle references 19 or 39 anywhere, so the correction is unambiguous. Ids 16-19 and 35-39 are genuinely unused in both releases.
- **Aggression scalars carry misleading labels in the Steam data.** The web SWF stores each unit's AI tuning as a positional `agressionArray` = `[Aggression, LifeBoundary1, LifeBoundary2,
  FocusAggression, FocusRegenLimit]` (consumed positionally by `krinAddNewUnit`, `frame42/sonny2_createNewBattle.txt`). The Steam data stores the same 5 values keyed by the five aggression MODE names
  (`Phalanx`/`Defensive`/`Tactical`/`Aggressive`/`Relentless`) - which are labels for something else entirely (the arena AI-mode presets in `sonny2_agression.txt`). The values are positionally
  identical to the web arrays (verified: Veradux web `[50,80,20,50,15]` == Steam key order reversed; `LifeBoundary2 <= LifeBoundary1` holds for all 75 units in this mapping and fails in the
  alternative). See `scripts/editor/units.gd` for the decode table.
- **Absolute-move phase locks renamed.** The web `movesABS` entries are `[move_id, phase]` pairs (phase 0 = usable in any battle phase); the Steam data calls the second element `turn`. Naming only -
  values match. Handled in `scripts/editor/units.gd` (`_absolute_moves()`).
- **Item class restrictions carry junk labels too** (fixed in `convert_items.py` `class_unit_id`, 2026-07-18). The raw `KRINITEM[3]` value is a required UNIT id (0 = anyone, 4 = Veradux's Medic/KLIMA
  gear - the only restricted items in the game); the Steam data labeled it with `krinClassArray` names by index, so every unrestricted item read "Dreadnaught" and Veradux's gear read "Phaser". No item
  restricts by player class at all.

## Presentation differences

- **Only the web build draws menu text bold.** The web SWF has two `_sans` device fonts: DefineFont3 65 with `fontFlagsBold` set, used by 190 of its 223 DefineEditText tags, and
  DefineFont3 295 without it, used by 23. The Steam SWF has one, DefineFont3 1987 with the bold flag clear, used by 203 of its 224, so the hub panel, the menus and the victory screen
  that are bold in the web build are regular there. The port follows the web build (#87). The `references/sonny2_*_screen.png` captures checked (abilities, inventory,
  achievements) show regular menu text and no armorgames.com bar, which matches the Steam build, so compare text weight against `references/2026_07_18_flashpoint/`, a capture of
  the web build.
- **`_sans` is a device font, so the SWF only names it.** Flash drew every `_sans` field in whatever the player's machine mapped that name to, and the SWF holds no glyphs for it, so neither
  build carries one look to reproduce. The `references/2026_07_18_flashpoint/` captures were taken on a Mac and show Helvetica. The port ships TeX Gyre Heros in its place, a free Helvetica clone
  under the GUST Font License, with real regular, bold and bold italic faces (#118, #127).
  **Text sits lower than in Flash, so the theme raises it.** TeX Gyre Heros has an ascent of 1.125 em, which puts a Label's baseline lower than Flash puts the baseline of its device font. Measured on 2026-11-17 against
  `references/sonny2_inventory_screen.png`, a real Flash capture, with the same strings in both and the capture's y scale read from the left panel (2.246 px for each Stage px): the stat rows, `Experience:`, `Piercing`
  and `Defense` (12 px) sat 1.1 to 1.7 px lower, `Sonny` (14 px) 2 to 3 px, the 22 px amount about 4.4 px and the 31 px euro sign about 6 px. The project theme wraps each face in a `FontVariation` with
  `baseline_offset` -0.08, which is a fraction of the face's line height (1.432 em), and raises 12 px text by 1.4 px, to within 0.4 px of the capture. `GoldLabel` (the euro sign and the amount, -0.14) and
  `ExpPercentLabel` (-0.22) raise their text further to match the capture. The percent needs the most, because Flash draws it about 2 px above its field's top. The offset does not scale with size, so 14 px text
  still sits about 1 px low. These offsets are fitted to one capture, not read from the SWF.

- **The web build's Wolfgang and Amber portraits are blank (web build only, Steam not checked).** The face clip's frames for party ids 4 and 5 are empty at their labels, so the extracted portraits are blank frames. The
  party data names those ids Teco and Catelin, from the companion seeds, while the face clip's labels say Wolfgang (Rockstar) and Amber. Neither point shows in the web build, because
  party ids 4 and 5 never join there: the only roster writes are `frame_42/DoAction_17.as:10` and `frame_219/DoAction.as:59, 63`, and the last of them stops at party id 3. The names
  are not checked against the Steam build.

## Dropped on purpose (not differences, but scoped out from both)

- The PvP share-code and anti-cheat system (the arena's character codes and their save-code checksums) exists in both releases and is deliberately not being ported (project decision, 2026-07-18).

  **Corrected (2026-11-08): the battle roll table was never part of it.** This entry used to list a deterministic `KRS`/`KRSO`/`KRRR()` RNG array with the PvP system and say battle rolls use fresh
  `randi_range()`/`randf()` instead. Neither `exportPvPCode` nor `loadPvPCode` (`frame_42/DoAction_20.as:127-289`) reads `KRS`, and the table is refilled from unseeded `random(100)` every time a
  battle loads, so no two games ever share one. The port still rolls fresh instead of porting the table, and `docs/adr/0003-keep-fresh-battle-rolls.md` records that decision on its own.
