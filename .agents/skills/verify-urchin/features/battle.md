# Battle

A battle shows the player's side on the left and the enemies on the right,
with HP and focus bars at the top. The player clicks an enemy to open the
radial menu, picks a move orb, and watches the half-turn play. The bottom
bar has the stance rows of the companions, the pass button in the clock,
the retreat x and the Log toggle.

## Sub-features

- `battle-speech` shows the speech box and skips it with Space.
- `battle-attack` opens the radial menu on an enemy and runs a move.
- `battle-pass` passes the turn with the button in the clock.
- `battle-stance` sets a companion stance in the bottom bar.
- `battle-log` opens the combat log with `Log`.
- `battle-retreat` leaves for the main menu with the red x.

## How to get to it (user POV)

- Click the red story orb in the hub (`ZoneHost/Zone1/StoryFight/Control`).
  With the `rich` preset this starts battle 109 against Felicity.
- Click the yellow training orb (`ZoneHost/Zone1/TrainingFight/Control`). It
  starts a random training battle, such as 1001.
- Setup shortcut, not a player path:
  `$V launch v --scene res://scenes/battle_scene.tscn -- --battle=109`.

## Driving it with urchin_verify

Preconditions:

- `$V launch v --scene res://scenes/battle_scene.tscn -- --battle=109`, or
  the hub path above.
- `$V log v --grep "waiting for player"` prints a line. The enemy acts
  first, so this takes a few seconds.

- **Skip speech.** Battle 109 starts with no speech. Use battle 104, which opens
  with a line: `$V launch s --scene res://scenes/battle_scene.tscn -- --battle=104`.
  Run `$V node s UI/SpeechBox --props showing` until `showing` is `true`, about 1 s
  into the battle. Then run
  `$V send s '[{"type":"screenshot"},{"type":"key","key":"Space"},{"type":"wait","duration_ms":1500},{"type":"screenshot"}]' --label battle-skip`.
  `showing` is then `false`, and the second screenshot has no speech box.
- **Stance.** Run `$V click v BottomBar/StanceHost/Row3/Mode3 --label battle-stance`.
  `Row3` is Veradux, and `Mode0` to `Mode4` are Phalanx, Defensive, Tactical,
  Aggressive and Relentless. `$V node` shows `SelectedCover` visible under `Mode3`
  and hidden under `Mode2`, the stance at the start.
- **Log.** Run `$V click v BottomBar/RightPanel/LogToggleButton --label battle-log`.
  `$V node v BottomBar/RightPanel/CombatLogPanel/LogText` reads the last hits,
  such as `Felicity hits Veradux with Black Metal for 94`.
- **Find the enemy.** Run `$V tree v Battlefield --depth 3`. Each fighter
  has an `Overlay/HitButton` (56x100). The enemy is the one on the right.
  In battle 109 it is
  `HallWindow/HallSpace/BattleScreenClip/Battlefield/FighterPresenter/Overlay/HitButton`.
  Run `$V node v <that path>` and read its `center`. On 2026-11-22 it was
  `[637.9, 295.4]`, rect `[609.9, 245.4, 56, 100]`.
- **Attack.** The radial menu opens around the enemy's Overlay. Orb0 is 51 px
  above the menu's center, which is 2 px below the button's. Put the `center`
  you read in the first click and the same x with y less 49 in the second, then
  open and pick in one sequence.
  With the center above:
  `$V send v '[{"type":"click","x":637.9,"y":295.4},{"type":"wait","duration_ms":150},{"type":"screenshot"},{"type":"click","x":637.9,"y":246.4},{"type":"wait","duration_ms":3000},{"type":"screenshot"}]' --label battle-attack`.
  The first screenshot shows the red target ring and the move orbs. The
  second shows a Floating number over the enemy and a lower HP on its bar.
- **Side effect.** Run `$V log v --grep "result shown"`. The last line has
  `target=2 (Felicity)` and an HP under 4044.
- **Pass.** Wait for the next `waiting for player` line, then run
  `$V click v BottomBar/PassButton --label battle-pass --wait 1500`.
  `$V log v --grep '"type":8'` prints an event with `"caster_slot":1`.
- **Retreat.** Run `$V click v BottomBar/RetreatButton --label battle-retreat --wait 2000`.
  `$V tree v --depth 1` prints `scene res://scenes/main_menu.tscn`.
- **Proof.** Both screenshots of the attack and the log line.

## Gotchas

- The radial menu closes about 0.4 s after it opens when the real cursor is away
  from it. Two separate `click` calls take too long, so the second click lands
  on a closed menu and nothing happens. Use one `send`.
- `RadialMenu/Orb<n>` reports `visible: false` while the menu is closed,
  but its rect stays where the menu last opened. After one open,
  `$V node v RadialMenu/Orb3` gives that orb's center.
- A left click outside a Decision shows the "cannot move yet" banner.
  Wait for `waiting for player` in the log first.
- The orb tooltips follow the real cursor. They need `send --warp`,
  which moves the user's cursor. Ask first.
- Only the first presenter has a fixed name. Find the others by rect.
- The two entry points give different teams. From the hub with `rich`,
  battle 109 has Sonny, Roald and Veradux against Felicity. With
  `--battle=109` it has Sonny and Veradux, and the first stance row reads
  `< Team Member Inactive >`. Felicity's HitButton has the same rect in
  both (checked 2026-11-21).
- Companions act in the same half-turn, so the log can show more than one
  `result shown` line for Felicity after one pick. Check that her HP is
  lower than before the pick, not which line came from the player.
