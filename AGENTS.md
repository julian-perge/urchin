# Working on urchin

A port of the Flash game Sonny 2 to Godot 4.8, whose art and data come out of
the original SWF by script, not by hand.

## Commands

Run the project's tasks, such as tests, Godot, extraction and conversion,
through their `just` recipes. `just` lists the recipes. It loads the optional
settings in `.env` and stops with a message when a tool is missing. Run plain
tools such as `git`, `gh`, `rg` and `cat` directly, not through
`just --command`, because they do not read `.env`.

- In a new git worktree, run `just setup-worktree` first. It fills
  `vendor/godot-mcp`, runs Godot's import and warns when the SWFs are
  missing. Run it once in each existing clone too: it sets
  `submodule.recurse` in the clone's config, so a pull or a branch switch
  moves `vendor/godot-mcp` to the pinned commit. Git never shares that
  setting through the repo.
- Extraction and conversion scripts are `[project.scripts]` entry points with
  a recipe each: `just extract-battle-screen`, `just convert-items`, and so on.
  Arguments pass through. `just` lists them.
- `just lookup <query>` finds a function, a signal, a string value, a script
  or a line, in the GDScript and in the original ActionScript. It prints the
  callers, the calls, the signals, the ActionScript that a function ports, and
  the `DECODED_ALGORITHMS.md` sections that cite it. Run it before `rg` on
  `.gd` files and on the export. `just as-lookup` is an alias. The answer says
  where to look. It is not an authority on behavior.
- `just build-resources` rebuilds every generated `.tres` under `resources/`
  from the JSON that the converters and extractors write. `BUILDERS` in
  `scripts/editor/build_resources.gd` lists the files. Run it after one of
  those JSON files changes, and do not edit the `.tres` files by hand. A second
  run must give an empty diff. It takes a Godot slot itself.
- `just trace-swf`, `just trace-run` and `just trace-diff` build a Traced
  copy of the original, play it and save its Trace log, and compare two Trace
  logs. See "Tracing the original" in `docs/agents/actionscript.md`.
- Tests: `just gut` runs the GUT suite. `just gut <path>` runs one test file,
  and `just gut -gunit_test_name=<name>` runs the tests whose names contain
  `<name>`. Trust its exit code. It also fails the runs that GUT exits 0 on: a
  script or parse error, or no tests run. It takes a Godot slot itself.
- The Python package's tests are `just pytest`, under `dev/tests/`. They never
  read the SWF or the XML dump, so they pass on a fresh checkout.
- After a merge conflict, `git add` the resolved files before you run
  `just extract-gd-index`. The index reads git's list of tracked files, and
  that list leaves out unmerged files. This made `test_gd_index` fail in the
  merge of #408 in PR #410.
- After writing anything under `assets/`, run `just import` or tests fail with
  "No loader found for resource". `just gut` runs this import by itself only in
  a checkout with no `.godot` folder.
- Any other Godot command: `just godot <arguments>`.
- `vendor/godot-mcp` is a git submodule, and verify-urchin loads its harness
  from there. A submodule starts on a detached HEAD. Before you edit in it,
  run `git -C vendor/godot-mcp switch -c <branch>`. Push that branch, then
  commit the new pin in urchin. Merge it into godot-mcp `main` with a merge
  commit, and pin that merge commit, before the urchin PR merges. godot-mcp
  deletes a branch when its PR merges, so after a squash the old pin is on no
  branch. With `submodule.recurse` set, git's docs say that `git push` in
  urchin also pushes the submodule commits that the pin needs, and stops when
  it cannot push them. The MCP server runs from `~/code/godot-mcp`, so it does
  not see edits made in the submodule.
- In Codex, if a check cannot write its normal tool cache outside the
  workspace, rerun it with sandbox escalation. A blocked write to prek's
  `prek.log` stopped the #220 checks before any hook ran; the same checks
  passed with escalation. Do not treat that error as a failed code check.

## Hooks

`.claude/hooks/enforce-tools.sh` runs before each Bash command, in Claude Code
through `.claude/settings.json` and in Codex through `.codex/hooks.json`. The
hook stops a command that breaks one of these rules, and its message says what
to run instead. Codex skips the hook until you trust the project and approve the
hook with `/hooks`, and again when its entry in `.codex/hooks.json` changes.
`codex exec` gives no warning when it skips it. In a git worktree, Codex uses
the `.codex/hooks.json` of the main checkout, not the worktree's own, and a
worktree with no `.codex` folder gets no hook. To check the hook, restart the
agent and give it the command after "Try" for a rule. The agent must show the
block message and must not run the command.

- Godot runs only through `just`. Try `godot --version`.
- A script that has a recipe runs through the recipe, not `uv run`. Try
  `uv run gut`.
- `just --command` runs only `uv`. Run plain tools directly. Try
  `just --command git status`.
- ffdec, java with ffdec, and each recipe that requires ffdec run under
  `lockf -k /tmp/urchin-ffdec.lock` on macOS or `flock /tmp/urchin-ffdec.lock`
  on Linux. Try `just extract-faces --help`.
- `just gut` and `just test` do not go into a pipe. Try `just gut | tail -1`.
- `git commit` stops when staged Python fails `uv run ruff check` or
  `uv run ruff format --check`. Try it with a staged file that holds `x=1`.

`dev/tests/test_enforce_tools.py` sends sample commands to the hook for each
rule, with no restart. The hook reads its input with `jq`. Without `jq` it
lets every command run.

## Setup

- Install `just`, `uv`, `prek`, `jq`, Godot 4.8, and for the extractors a
  JDK and the ffdec build in `docs/agents/art-extraction.md`.
- No setting is needed. `just doctor` prints the Godot, the SWF folder and the
  slot count in use, where each came from and whether each is right. It exits 1
  when one is wrong.
- Godot: `dev/urchin_dev/godot.py` holds the version and the search, and every
  command uses them. The search takes the first Godot of the right version:
  `GODOT_BIN`, then on macOS Godot-4.8.app in the Applications folder of your
  home folder or in /Applications, then `godot` on `PATH`, then on macOS
  Godot.app in the same two folders. Only the stable 4.8 runs, and 4.8.1 is
  another version, because a fresh import with 4.8 changed 4508 tracked
  `.import` files that 4.7.2 wrote. Homebrew updates `godot` and
  /Applications/Godot.app, so on macOS keep a copy named Godot-4.8.app in one
  of the two folders. On Linux and Windows, download Godot 4.8 and put it on
  `PATH`.
- SWFs: the two SWFs are git-ignored. Put them in the main checkout, and every
  git worktree of the clone, at any path, reads them there. To keep them in
  another folder, set `URCHIN_SWF_DIR` to it.
- `GODOT_SLOTS` is the most Godot processes that run at once. The default is one
  for each 4 GB of memory, and at most one for each CPU core.
- Set these variables in your shell profile to reach every worktree, or in a
  git-ignored `.env` file for one checkout. `.env.example` lists them. A
  variable set in the shell wins over `.env`.

## Every task

- Run `just gut` before each commit.
- Every lesson here and in the docs below records something this project
  already got wrong once. Each one names its evidence so you can check it
  instead of trusting it.
- Do not hand-cut art or hand-place a coordinate. If it exists in the SWF,
  script it. One exception: a Screen or Window may type its numbers into its
  `.tscn` when the rect test compares them with the SWF. Add the scene and its
  pieces to `SCENES` in `dev/urchin_dev/swf/extract/screen_rects.py`, run
  `just extract-screen-rects`, and `test/unit/test_screen_rects.gd` checks
  where each piece lands, to 0.5 px.

## Modules

Each of these game and pipeline concepts sits behind one module. `GLOSSARY.md`
defines the terms, and `DECODED_ALGORITHMS.md` says which part of the
original each module ports or relies on.

- Roster: `BattleSetup.build_units` in `scripts/battle/battle_setup.gd`
  builds the Battle roster and records each unit's Origin.
- Settlement: `BattleSettlement.settle` in
  `scripts/battle/battle_settlement.gd` applies a finished battle to the save
  and the achievements.
- Fighter presenter: `scripts/battle/fighter_presenter.gd` owns one battle
  slot's on-screen state.
- Move legality: `MoveLegality` in `scripts/battle/move_legality.gd` decides
  whether the player may pick a move, and gives the Refusal.
- Timeline: `dev/urchin_dev/swf/timeline.py` folds a sprite's tags into the
  display list on each frame.
- Render-and-locate: `dev/urchin_dev/swf/render.py` draws chosen frames
  through the ffdec_lib driver and gives each piece's rect on the Stage.
- Stripped copy: `dev/urchin_dev/swf/strip.py` deletes the characters the
  game never shows before ffdec draws, and refuses a clip mask.

## Read the doc that matches the task

- Reading the ActionScript, porting the original's logic or data, or tracing
  the original in a Traced run: `docs/agents/actionscript.md`.
- Running or changing an extractor, or anything else that renders through
  ffdec, or scoring a Screen with `just compare-screen`:
  `docs/agents/art-extraction.md`.
- Writing GDScript, a scene or a GUT test, or loading a QA save preset:
  `docs/agents/godot.md`.
- Reviewing a diff, or calling a change verified: `CODING_STANDARDS.md`.
- Dispatching a Build or Bug task to a worker model, or working as one:
  `docs/agents/multi-model.md`.
- Seeing a change in the real game: the verify-urchin skill,
  `.agents/skills/verify-urchin/SKILL.md`.

## Workflow

- Tasks are tracked in GitHub Issues for julian-perge/urchin, with the `gh` CLI. Each task is one sub-issue. `tasks/` is git-ignored scratch, except `tasks/old/`.
- Specs are files at `spec/<issue>-<slug>.md`, not `SPEC.md`. Specs from before this workflow are in `spec/old/`.
- ADRs go in `docs/adr/`. Read `GLOSSARY.md` and `docs/adr/` (those that exist) before design work.
- Before other work in this repo, read all of `docs/agents/workflow.md`.
