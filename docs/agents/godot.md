# Godot and GUT

Godot and GUT behavior this project has tripped on, and the QA save presets for
testing the game by hand.

## Find the place before you read it

Run `just lookup <query>` before `rg` on `.gd` files. It answers a function
name (source or outline, callers, calls, signals, and the ActionScript that the
function ports), a signal name (its declaration, connects and emits), a string
value, a repo path such as `scripts/battle/combat_unit.gd`, and a path with a
line such as `scripts/battle/battle_runner.gd:119`. It matches a caller by
name, so it misses a call in class-level code and a callable reference such as
`name.call_deferred()`. It is a guide to where to look, not an authority.

## Godot specifics

- Base resolution is 800x575 with `canvas_items` stretch, the original's Stage
  size (julian-perge/urchin#111, #203). A SWF coordinate is a viewport
  coordinate, so SWF positions drop in 1:1 with no offset. A layout that
  assumes a 600 px high viewport is wrong by 25 px.
- Pixel snapping is off so a piece is drawn at its layout position and SWF
  fractions reach the screen. `gui/common/snap_controls_to_pixels` and
  `rendering/2d/snap/snap_2d_transforms_to_pixel` both have to stay off, because
  the 2D snap alone rounds every Control again. Art draws LINEAR and the
  `NearestText` autoload keeps text NEAREST, so text stays crisp at fractional
  positions and a filter change has to recheck it (julian-perge/urchin#128,
  julian-perge/urchin#130). Doll sprites draw LINEAR_WITH_MIPMAPS through
  `scenes/doll_piece.gdshader`, whose mipmap bias keeps the doll's small parts
  close to Flash (julian-perge/urchin#482). `Viewport.texture_mipmap_bias`
  does not reach 2D, so the bias has to sit in the shader.
- Use `FloatBox` (`scripts/ui/float_box.gd`) for every box whose pitches come
  from the SWF, even when the pitches are whole numbers. A stock BoxContainer
  takes its separation from a whole-pixel theme constant, so it cannot hold a
  pitch such as 19.05. Keep a BoxContainer only where the SWF gives no source.
  `FloatBox` has no expand flags, no alignment and no ratios. Each child gets
  its minimum size along the axis and the box's full size across it. A hidden
  child takes no space and no separation. There is no float grid: build a grid
  as `FloatBox` rows in a `FloatBox` column. A Label is taller than its SWF
  field (23 px for a 12 px label, against 19.05), so put each Label in a
  fixed-height slot, a Control with a set minimum size, to keep the field's
  pitch (spec/107-ui-foundation.md, Part 2).
- `SpriteFrames.new()` ships with a `default` animation already registered, so
  guard `add_animation()` with `has_animation()`.
- Godot's texture importer silently caps width at 32768px and rescales the
  whole image, which desyncs every region of a packed spritesheet. Use
  per-frame folders (`cf81be7`).
- A Tween whose target node is freed keeps running; the property tweener stops
  applying but callbacks still fire. Kill it explicitly (`08dc6a7`).
- A Control never shrinks its own `.size` back down once grown. Resize to
  `get_combined_minimum_size()` (`cbc2257`).
- An instanced scene whose root has offsets keeps them only when the instance
  line sets no `layout_mode`. A bare `layout_mode = 0` override sets the
  offsets to 0 and keeps the size, so the scene draws at its parent's top
  left. The RightColumn instance in `inventory_window.tscn` did this (#212),
  and `test_the_inventory_window_puts_the_right_column_where_the_swf_does`
  now checks it.
- The editor writes that bare `layout_mode = 0` on each save of a scene that
  holds BottomBar, RightColumn or a Window, so delete the line again before the
  commit. The save of every scene in #515 moved 28 nodes this way. It also drops
  a change to a node inside an instance unless the scene declares the instance
  with `[editable path=...]`, as the zone scenes do for their orbs.
- A CanvasGroup applies its ancestors' modulate twice. Its children carry the
  modulate into the screen texture, and its built-in shader multiplies by
  `COLOR`, which carries it again. So `scenes/doll_body.gdshader` leaves `COLOR`
  out. Measured on Godot 4.7.2 for julian-perge/urchin#152: with `COLOR` in, a
  cast-tinted doll drew as the plain doll times the tint again, and a doll faded
  to 0.55 drew at 0.56 of the plain doll's alpha. Godot 4.8 does the same
  (julian-perge/urchin#533).
- A modulate on a CanvasGroup's parent fades each part inside it on its own,
  so two opaque parts that overlap come out at 0.75 alpha when the modulate is
  0.5, and a filter shader sees the faded parts. Flash fades a filtered clip as
  one picture, so the status bar's death fade goes into the `fade` uniform of
  `scenes/drop_shadow.gdshader` instead. Measured for julian-perge/urchin#382:
  with the modulate, a bar at 0.5 drew p90 113 off half the full bar's alpha,
  and with the uniform p90 0.5.
- A CanvasGroup's `fit_margin` and `clear_margin` are in screen px, so they
  cover half as much of the stage in the 2x window, and `clear_margin` grows the
  rect that `fit_margin` already grew (Godot's renderer_canvas_cull.cpp).
- A headless run draws nothing, so a test cannot see what a shader or a clip
  draws. To see one on a fighter, run `dev/battle_render.gd` without
  `--headless`. It lands a hit, heal, focus or Shield block on chosen
  fighters, or plays their Shield clip, and saves the frames you pick, with
  `--alpha` over black and white too. Its header gives the command line. For
  anything else, write a SceneTree script that saves
  `root.get_texture().get_image()`. That script has to `load()` the scenes it
  uses, because autoloads such as `GameTooltip` don't exist yet when it
  compiles. A SCRIPT ERROR in such a script does not quit
  Godot. The window stays open until something kills it, so start the
  script with a timeout or with `--quit-after <frames>`. A #162 render sat
  for 4 minutes this way.
- A headless run still compiles a shader, but only when something first asks
  the renderer for it, such as `get_shader_uniform_list()` or a node that
  draws with it. Loading or preloading the `.gdshader` compiles nothing.
  `test/unit/test_shaders.gd` compiles every shader and checks that some
  shader includes each `.gdshaderinc`. The `shader-compile` commit hook runs
  it when a commit stages a shader, and `just gut` fails a run whose log has
  `SHADER ERROR` (julian-perge/urchin#426).
- A windowed run shows on the user's screen. The script sets its window title
  to `AGENT RENDER - <what>` with `DisplayServer.window_set_title()` as it
  starts, and quits when it is done. The user once took such a render for a bug
  in the game.
- Test tweens with `pause()` plus `custom_step(delta)`. `wait_seconds()` races
  the tween in headless and overshoots.
- GDScript `==` throws on an int/String comparison rather than returning false,
  which is useful: it catches leftover string checks after an enum conversion
  (`02f61b1`).
- The suite's total assert count is stable. It used to drift because
  `test_battle_runner.gd::test_misses_are_move_events_not_a_separate_type` ran
  battle 51 with unseeded RNG and asserted once per miss, which also failed
  outright on a zero-miss run. That test calls `seed()` now and hands the
  global RNG back with `randomize()` when it finishes. A drifting assert count
  means a new test has reintroduced unseeded RNG, so track it down rather than
  ignoring it.
- A test reads another module only through that module's public members: a
  public method or variable, a signal, or a node path in its scene. To run a
  button's handler, emit the button's signal, such as `pressed` or
  `slot_clicked`. Only a module's own test may read its private members. #1
  replaced about 200 reads of other modules' private members, such as
  `GameTooltip._sections` and a doll's `_state`, with public accessors.
- GUT has no seeding support, so a test that needs a deterministic run seeds
  Godot's global RNG itself. `partial_double` plus `stub()` is the other option
  and its stubs do intercept calls an object makes on itself, but stubbing one
  roll leaves every other `randi_range` in the run free, so it settles a single
  branch rather than making a whole battle repeatable.
- `just gut` starts Godot with a new, empty `HOME` for each run and deletes it
  when Godot exits. On macOS Godot builds `user://` from `HOME`, so each run has
  a `user://` of its own. Suites that run at the same time from different
  worktrees no longer overwrite each other's test files. This caused the wave 5
  `fix-bold-menu-font` failures. A test run also no longer shares `battle.log`,
  saves or `achievements.cfg` with a QA game (julian-perge/urchin#106). The
  `--import` step keeps the real `HOME`. Godot started
  by hand and the godot-mcp `run_gut_tests` tool still use the shared real
  `user://`.
- To compile-check one script, run
  `just godot --headless --check-only -s res://<script.gd> --path .`.
  It exits 0 even when the script is broken, so read the log. A "Parse Error"
  is real. "Compile Error: Identifier not found" for an autoload name is not,
  because `--check-only` compiles without the autoloads. The `gd-parse` commit
  hook runs this on each staged `.gd` file and reports only the Parse Errors.
  A multi-line edit once joined a comment to the line below it, and the full
  suite then failed 92 tests with "Cannot infer the type" errors that named
  none of it.
- Build a repeated piece as one small `.tscn` and instance it with
  `PackedScene.instantiate()` per use, as `item_slot.tscn`,
  `talent_node.tscn` and `victory_exp_row.tscn` are. The script holds
  `@onready` references and methods that set `.text`, `.value` and
  `.visible` on nodes the scene already lays out, and does not build the
  nodes itself. Transient pieces that change on every use, such as floating
  combat text and projectiles, stay in code. The project theme,
  `scenes/ui/project_theme.tres`, holds only the fonts and a few Label type
  variations, so each scene sets its own `theme_override_*` properties.
- Declare an enum next to the code that owns it, and pair it with a
  `Dictionary[EnumType, ValueType]` for lookups or an `Array[EnumType]` for
  ordered lists. Fields that are saved or exported, and values read straight
  from data, stay plain `int` or `String` (`PlayerSave.difficulty`,
  `Ability.effect_category`), so `.tres` files and data loading stay simple.
  Only parameters, locals and match targets take the enum type. Id-keyed
  content tables, such as `ZoneManager.ZONES` and `Achievements.NAMES`, are
  not enums. Retyping a saved field's keys changes every save file's shape: the
  `CombatUnit.Element` keys of `PlayerSave.per` and `def` broke older saves
  with "Unable to convert key from String to int".
- After a new `class_name` script lands, run `just import` in each checkout
  that compiles it. Without it, the class cache is stale and Godot reports
  false "not declared" errors, even when the branch that added the class
  passed.

## QA save presets

- To reset the achievements, delete both `user://achievements.cfg` and
  `user://achievements.bak.cfg`. The game reads the second when the first is
  missing or does not load (julian-perge/urchin#539).
- QA save presets are in `dev/save_presets/`, one `.tres` per known game state.
  Copy one into a slot before launching the game, because a running game keeps
  the slot it already loaded: `just apply-preset zone3_boss 3`.
  `just list-presets` names them. A preset that depends on Legend also replaces
  `achievements.cfg` and keeps the first original as `achievements.cfg.bak`,
  which `just restore-achievements` puts back. These recipes run
  `dev/save_presets/apply.gd` in Godot with the real `HOME`, so Godot finds the
  `user://` folder of the game on every OS. A shell script that named the macOS
  folder copied nothing the game read on Linux. Level 99 presets carry set stats, and
  changing equipment recomputes them from a curve that is negative by level 55,
  so use `rich` for equip checks. Rebuild them after `PlayerSave` changes with
  `just godot --headless --path . -s
  res://dev/save_presets/generate.gd --quit-after 30`, then check the output for
  `SCRIPT ERROR`, because a script error still exits 0.
