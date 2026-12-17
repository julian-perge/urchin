---
name: verify-urchin
description: Launch the urchin Godot game (the Sonny 2 port) in its own window with its own save folder, drive it with clicks and keys, and save screenshots and logs as proof. Use it to run the game, to see a change in the real game, or to prove that a fix works for a player in the menus, the hub, a battle, the store or the inventory. The GUT suite does not show these paths.
---

# Verify urchin in the real game

The user surface is the Godot game window: an 800x575 Stage, driven with the
mouse and a few keys. This skill drives it through one helper,
`urchin_verify.py`. The helper starts Godot through `just godot` with the
godot-mcp harness as the main loop, so it can click, type and take
screenshots. The harness also has two read-only commands, `node` and
`tree`, that find a control by its node name or path. Use those names, not
typed coordinates.

Run every command from the repo root (or a worktree root). Each command is
shown with its full path once. Later lines write `$V` for it:

```bash
V=.agents/skills/verify-urchin/urchin_verify.py
```

The helper is a stdlib Python script that `uv run --script` runs. It
needs `just`, a Godot that `just doctor` calls ok, a display, and the
godot-mcp submodule at `vendor/godot-mcp`. It loads
`vendor/godot-mcp/src/scripts/mcp_harness.gd` from the checkout it runs in.
`just setup-worktree` fills the submodule in a new worktree. Set
`URCHIN_VERIFY_HARNESS` to a harness file elsewhere, such as an unpushed
change in `~/code/godot-mcp`, to use that one instead. It runs only on
Linux and macOS. On Windows Godot keeps `user://` under `%APPDATA%`, where
the helper cannot isolate it, so `launch` refuses to start there.

## Isolation

- Each run has a name and a folder: `~/tmp/<date>-verify-urchin/<run>/`.
  `launch` refuses a name that already has pictures that day.
- The game's `user://` is `<run>/data/`, because the helper sets
  `XDG_DATA_HOME` (and `HOME` on macOS). The saves, `achievements.cfg`
  and `battle.log` of the user's own game stay untouched. `doctor` and
  `stop` prove this: they compare the size and mtime of each save,
  achievements file and log in the real `user://` with the values at launch.
- Each run has its own harness port and token, so two runs can go at the
  same time. Every run loads the same harness file, so `doctor` finds the
  run's Godot process by the token in that process's environment. Each run
  opens a window on the user's desktop titled `AGENT VERIFY - <run>`. Audio
  is off unless you pass `--sound`.
- Do not use the godot-mcp `run_project` or `run_scene` tools for
  verification. They use the real `user://` and stop the previous game.
- Never drive a game that this skill did not start. `$V list` shows the runs.

## Before a window opens

A covered or minimized game window draws no frame on Linux and macOS, and the
screenshot then fails with "the game window drew no frame". So a run needs the
screen, and the user cannot work in other windows until it ends.

1. Finish the work that needs no window first: `just gut`, imports and builds.
2. Put all the window work in one script that calls `$V`.
3. Ask the user for the screen, and say how many minutes the script takes. In
   an unattended run ([workflow](../../../docs/agents/workflow.md)), start
   without asking.

On 2026-12-16 the user had to stop a run because they needed their other
windows. A script that drove every feature in this map took 103 seconds that day.

## Launch

```bash
.agents/skills/verify-urchin/urchin_verify.py launch <run> [--preset NAME:SLOT ...] [--scene res://x.tscn] [--sound] [-- game args]
```

- No `--scene`: the main menu (`res://scenes/main_menu.tscn`).
- `--preset rich:1` copies the QA save preset `rich` into slot 1 of the
  run's own `user://` before the game starts. `just list-presets` names the
  presets. `docs/agents/godot.md` ("QA save presets") says what each holds.
- A battle with no save:
  `$V launch b109 --scene res://scenes/battle_scene.tscn -- --battle=109`.
  It uses a throwaway save in slot -1 that the game never writes.
- Ready: the harness prints its listening line, the window draws a frame
  (saved as `001-launch-1.png`), and the log has no `Parse Error`. The
  helper waits for all three and prints `"ready": true`. A launch takes
  about 15 s.
- A launch with a Parse Error fails on purpose. A stale class cache causes
  it: run `just import`, then `$V stop <run>` and launch under another name. On
  2026-11-21 the main checkout at `ce912cb4` failed this way with
  `Could not find type "TitlePanel"`, and the main menu showed two panels
  at once.
- An empty data folder is a new player: no saves, no achievements. The game
  needs no other setup.
- A launch fails when `vendor/godot-mcp` is on a detached HEAD that is not
  the commit urchin pins, because a pull without `submodule.recurse` leaves
  the old harness there. The error says to run
  `git submodule update --init vendor/godot-mcp`. When a branch is checked
  out in the submodule, the launch goes on and prints `harness_note`.

## Doctor

Run it first whenever anything looks wrong. It changes nothing.

```bash
.agents/skills/verify-urchin/urchin_verify.py doctor <run>
```

It exits 1 unless all of these hold: the process group is up, a process in
it other than `just` has this run's `GODOT_MCP_HARNESS_TOKEN` in
`/proc/<pid>/environ` (macOS skips this check), the harness answers with this
run's token, git HEAD is the commit from launch time, the harness commit
that the game loaded at launch is still the pinned commit, or was on a
branch (`harness_matches_pin`), the run's own
`user://` exists, the real saves and achievements files are unchanged
(`real_saves_unchanged`), and the log has no Parse Error. It also prints the
last 10 `SCRIPT ERROR` lines and `real_files_changed`, which do not fail it.
That list can name files under `logs/`, because a game that runs outside this
skill, such as one that `just godot` starts, writes its log there.

## Drive

Coordinates are Stage coordinates, 800x575, the same as the screenshots.
The window size does not change them.

| Command | What it does |
| --- | --- |
| `$V tree <run> [<node>] [--depth N] [--all] [--paths]` | Lists the visible nodes under a node, with rect and text. `--all` adds hidden nodes. `--paths` prints the path that `click` and `node` take. |
| `$V node <run> <node>... [--props a,b]` | Reads nodes: class, visible, rect, center, text, and the properties you name, under `props`. Read-only. |
| `$V click <run> <node> [--label L] [--wait MS]` | Clicks the center of a visible Control, waits (500 ms by default), and saves a screenshot. It refuses a hidden node. |
| `$V send <run> '<json>' [--label L] [--warp]` | Sends harness commands in one sequence: `click {x,y}`, `mouse_move`, `mouse_drag {from_x,from_y,to_x,to_y}`, `key {key}` (`"Space"`, `"Ctrl+A"`), `text {text}`, `wait {duration_ms}`, `screenshot`. `@file` reads the JSON from a file. |
| `$V shot <run> <label>` | Saves a screenshot. |
| `$V log <run> [-n N] [--grep TEXT]` | Prints the Godot log. Battle lines (`[battle ...]`) go here too. |
| `$V userdir <run>` | Prints the run's `user://` path, to read saves and `logs/battle.log`. |
| `$V compare <run> <other run>` | Compares the screenshots of two runs by label. See [Compare two runs](#compare-two-runs). |

A node argument is a path from the current scene's root, such as
`TitlePanel/Captions/PlaySlot/HitButton`, or a bare name, such as
`InventoryButton`. A bare name takes the first visible node with that name,
so use a path when names repeat (`HitButton`, `CloseButton`, `Slot0`).
`tree --paths` prints the paths.

Each shell call costs a few seconds. Put input that depends
on timing, such as a radial menu pick, in one `send`.

The feature recipes are in [features/README.md](features/README.md). Use the
recipe for the feature you verify.

## Evidence

Everything goes in `~/tmp/<date>-verify-urchin/<run>/evidence/`:

- `NNN-<label>[-i].png`: each screenshot, numbered in the order taken.
  `click` saves one after each click.
- `actions.jsonl`: each request, with its commands and the harness answer.
- `preset-<name>-<slot>.log`: the output of each preset copy.
- `godot.log` and `user_data/` (the run's `saves/`, `achievements.cfg`
  and `logs/battle.log`): copied by `stop`.

Proof standards:

- Drive the player's path: clicks and keys on the controls a player uses.
  `node` and `tree` only read state. Never call game methods or set
  properties to reach a state. A QA preset or `--battle=<id>` is a setup
  step. Name it as setup in the report.
- Save the action and the result: a screenshot before and after, not only
  the last screen.
- Check the side effect as well as the screen: the money label after a
  purchase, the HP in `[battle ...]` log lines after a hit, the slot file in
  `$V userdir <run>`/`saves/` after a save.
- Report the run folder, the screenshots by name, and each `log_errors`
  line from `launch` or `doctor`.

### Compare two runs

To show that a change keeps the picture, play the same script on both versions
with the same labels, then run `$V compare <run> <other run>`. It prints the
labels whose pictures are the `same` and `different`, pixel for pixel. It exits
1 and prints `"comparable": false` when the comparison proves nothing:

- `unpaired`: a label is in one run only, or not as often in both.
- `frozen`: three or more steps in a row left the same picture, so the script
  was stuck on one screen. A step is one `send` or `click`. A single `send`
  that takes many pictures of a stuck screen is not found.

Open one picture of each part of the script as well, and check that it shows the
screen you meant. Moving parts, such as fighters and the hub's orbs, make
pictures differ with no change in the code. When such a picture is the same in
both runs, look at it. On 2026-12-15 a comparison found no
difference in 45 battle pictures, because both runs sat on the World map for 64
of their 74 pictures.

## Cleanup

```bash
.agents/skills/verify-urchin/urchin_verify.py stop <run>
```

`stop` sends SIGTERM to the process group that `launch` started, then
SIGKILL after 10 s. It copies the log and the run's `user://` into
`evidence/`, then deletes `data/`. It keeps `evidence/` and `state.json`.
It prints `real_saves_unchanged` and `left_running`, which must be
`true` and `[]`. It exits 1 when a real save changed. On Linux it signals the process group only while a
process in it still has the run's token, because after a reboot the saved
group number can belong to another program. Run `stop` after every failed
attempt too. Never kill Godot by name: `pkill -f` in a Bash call can kill
the tool's own shell, and it can kill the user's game.

## Gotchas

- Some controls read the real cursor, not the injected one. The radial menu
  closes about 0.4 s after it opens when the real cursor is away from it
  (measured on macOS on 2026-12-16), and hover tooltips follow the real cursor,
  so a tooltip can lie over a part you did not click. `send --warp` moves the
  user's real cursor. Ask the user before you use it.
- On macOS the helper sets `HOME` to isolate `user://`. It ran there first on
  2026-12-15.
- In a text field, `Ctrl+A` selects all on Linux only. On macOS send
  `{"type":"key","key":"A","modifiers":["meta"]}`. The short form `Meta+A` does
  nothing there.
- A `mouse_drag` moves no real cursor. Godot gives a drop the real cursor's
  position (`Viewport::_perform_drop`, 4.8), so a control that reads
  `at_position` in `_can_drop_data` or `_drop_data` sees the wrong place. The
  hover tooltip follows the real cursor too.
- In a battle, only the first fighter presenter has a fixed name,
  `FighterPresenter`. The others get generated names such as
  `@Node2D@126`, which change from run to run. Find a fighter by the rect of
  its `Overlay/HitButton` in `tree` output.
