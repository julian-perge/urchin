# Every test here builds battle_scene.tscn and starts a battle from
# resources/battles on a save made for that test. The checks on the battle
# screen's extracted art and layout JSON never build the scene, so they are in
# test_battle_assets.gd.
extends GutTest

const AlphaSteps = preload("res://test/alpha_steps.gd")
const BattleSceneRes = preload("res://scenes/battle_scene.tscn")
const BattleSceneScript = preload("res://scripts/battle/battle_scene.gd")
# `just gut` gives each run a user:// folder of its own, so these paths never
# reach the player's real saves or achievements. The Re-Load test still writes
# its slot in a folder of its own and every win here unlocks into a file of its
# own, for runs that do not use `just gut`.
const TEST_SAVE_DIR: String = "user://test_battle_scene_saves/"
const ACHIEVEMENTS_FILE: String = "user://test_battle_scene_achievements.cfg"

var _achievements_path: String
# The Tutorial's unit slots as they were before a test patched the loaded battle,
# or empty when no test did.
var _tutorial_players_to_restore: Array = []


# BattleAI keeps the original's left-behind AI values between calls, so each
# battle here starts its AI from the state of a fresh game.
func before_each():
	BattleAI.reset_scratch()


func before_all():
	_achievements_path = ZoneManager.achievements_path
	ZoneManager.achievements_path = ACHIEVEMENTS_FILE


func after_each():
	ZoneManager.pending_victory = {}
	ZoneManager.auto_switch_scenes = true
	if not _tutorial_players_to_restore.is_empty():
		BattleSetup.load_battle(ZoneProgression.TUTORIAL_BATTLE_ID).players = _tutorial_players_to_restore
		_tutorial_players_to_restore = []


func after_all():
	ZoneManager.achievements_path = _achievements_path
	if FileAccess.file_exists(ACHIEVEMENTS_FILE):
		DirAccess.remove_absolute(ACHIEVEMENTS_FILE)


func test_full_battle_scene_run():
	var save = PlayerSave.new_game("SceneTest", 0)
	save.skill_points = 8
	TalentTree.learn(save, 0)
	TalentTree.learn(save, 0)
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	seed(1)
	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	watch_signals(scene)
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})

	# Battle 100: players [5, -2, 0, -1, 0] -> player, Prison Guard, Veradux.
	assert_eq(scene._presenters.size(), 3, "player + enemy + Veradux fighters spawned")
	assert_not_null(scene._presenters.get(1))
	assert_eq(scene.units[2].player_name, "Prison Guard")
	assert_eq(scene._presenters[2].displayed.life, scene.units[2].life_n, "each fighter shows its own slot's unit")

	# Let the AI drive the player so the loop runs unattended.
	var player: CombatUnit = scene.units[1]
	player.ai_enabled = true
	player.move_pool_attack = TalentTree.get_known_move_ids(save)
	player.cooldowns_attack = []
	for i in player.move_pool_attack.size():
		player.cooldowns_attack.append(0)

	await wait_for_signal(scene.battle_finished, 30)
	assert_signal_emitted(scene, "battle_finished")
	assert_true(scene.runner.is_over(), "battle ran to completion")
	assert_eq(scene.runner.win_condition, BattleRunner.Outcome.WIN, "the seeded fight is won")
	assert_false(ZoneManager.pending_victory.is_empty(), "the win hands the Hub its Victory")
	randomize()

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# Regression test for a turnTime:0 speech (one meant to play the instant the
# battle begins) reaching the player through the real scene, not just
# runner.events (see battle_runner.gd's setup() and its unit-level coverage
# in test_battle_runner.gd). Battle 105 (Doctor Leath's "Twisted Experiment")
# has exactly one speech, at turnTime:0.
func test_setup_time_speech_plays_through_the_real_scene():
	var save = PlayerSave.new_game("SpeechFlow", 0)
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 105, "is_story_progress": false, "is_boss": false, "train_cap": 9})
	assert_false(scene._pending_setup_events.is_empty(), "setup() handed the scene its pre-loop speech event")

	# Only the player needs driving - companions/enemies already come with
	# their own real AI move pools from CombatUnit.from_character().
	var player: CombatUnit = scene.units[BattleRunner.PLAYER_SLOT]
	player.ai_enabled = true
	player.move_pool_attack = TalentTree.STARTING_MOVES.get(save.player_class, [])
	player.cooldowns_attack = []
	for i in player.move_pool_attack.size():
		player.cooldowns_attack.append(0)

	await wait_for_signal(scene.battle_finished, 30)
	assert_true(scene._pending_setup_events.is_empty(), "_battle_loop() played and cleared the pre-loop event")
	var has_speech: bool = false
	for event in scene.runner.events:
		if event["type"] == BattleRunner.EventType.SPEECH:
			has_speech = true
	assert_true(has_speech, "the speech is still in the real log too")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The tutorial's fourth and fifth lines are the narrator's. The narrator is
# playerKrin0, which every battle names "Information"
# (frame_201/DoAction.as:113-115), and the speech box shows the speaker's
# playerName (frame_217/PlaceObject2_3389_480 enterFrame, line 830).
func test_the_narrator_speaks_as_information():
	var shown: Array = await _speech_box_lines(2, CombatUnit.Difficulty.NORMAL)
	var texts: Array = shown.map(func(line): return line[0])
	assert_eq(texts.slice(3, 5), [
		"Information: Notice the grey 'ring' in the lower middle panel, around the exclamation mark. Wait until it turns blue.",
		"Information: Once the ring is blue, click on the enemy to target him. Your abilities will appear around him.",
	])


# Battle 105 opens with one of the game's two longest lines, 15 seconds
# (frame_42/DoAction_14.as:443). The speech box keeps a line up for
# timeToSay * 30 frames at the SWF's 30 fps (frame_217/PlaceObject2_3389_480
# enterFrame, line 841). Until the lines finish, the conductor neither runs the
# Heroic clock nor takes a pick, because its whole decision block waits for
# speechDone (lines 591-793 there), and so do target clicks
# (frame_217/DoAction_3.as:18).
func test_a_line_stays_up_for_its_whole_time_to_say():
	var shown: Array = await _speech_box_lines(105, CombatUnit.Difficulty.HARD)
	assert_eq(shown.map(func(line): return line[0]), [
		"Twisted Experiment: Oh the horrors! I can't take it anymore! Please. Let me... taste your... blood water.",
	], "battle 105 opens with Twisted Experiment's one line")
	assert_eq(shown.map(func(line): return line[1]), [15.0], "the line stays up for 15 seconds")
	assert_eq(shown.map(func(line): return line[2]), [false], "and the player can't act while it does")


# The conductor starts every battle with timerWait at 30 and counts it down a
# frame at a time (frame_217/PlaceObject2_3389_480 onClipEvent(load), line 6,
# and enterFrame, lines 5-8), and its whole decision block waits for 0 (line
# 589). At the SWF's 30 fps the opening lines start a second in, and the first
# decision, with its Heroic clock, opens only once that second and the lines
# are done. The tutorial runs it because its first half-turn is the player's:
# TeamSelect hands it to team 1 on speed alone, with no roll and no
# absolute_start in the record, so no hit can kill Sonny before that decision
# opens.
func test_the_battle_waits_a_second_before_its_opening_lines():
	var run: Dictionary = await _pauses_to_first_decision(2, CombatUnit.Difficulty.HARD)
	var first_two: Array = run["pauses"].slice(0, 2).map(func(pause): return [pause[0] != "", pause[1], pause[2]])
	assert_eq(first_two, [[false, 1.0, false], [true, 4.5, false]],
		"a second with nothing on screen, then Louis the Blind's 4.5 second line, and no pick open during either")
	assert_almost_eq(run["scene"]._decision_timer, 4.0, 0.25, "the Heroic window is whole when the first decision opens")


# Space during the tutorial's second line ends it, and the conductor then skips
# the third without counting it, so the fourth never matches and the fifth sits
# behind it (frame_217/PlaceObject2_3367_634 onClipEvent(keyDown), lines 2-9,
# and frame_217/PlaceObject2_3389_480 enterFrame, lines 815 and 852-856). The
# runner is left on the fourth line, so nothing later in the battle plays.
func test_space_during_a_line_ends_it_and_skips_the_rest():
	var run: Dictionary = await _pauses_to_first_decision(2, CombatUnit.Difficulty.NORMAL, func(scene, pause):
		if pause[0].begins_with("Sonny: "):
			scene._input(_space_press())
	)
	var shown: Array = run["pauses"].filter(func(pause): return pause[0] != "").map(func(pause): return pause[0])
	assert_eq(shown, [
		"Louis the Blind: I may be blind, but there's no mistaking that smell. Can you take him out?",
		"Sonny: Yes, I...I suppose I can. Ugh...I don't feel too well.",
	], "the opening stops at Sonny's line")
	assert_eq(run["scene"].runner.speech_cursor, 3, "and the runner is left on the fourth line")


# With the cap gone, Space is the only way to take a long line down early. The
# original ends it on the next frame, since Space sets nextSpeechKKK (keyDown,
# line 4) and the conductor moves on as soon as that is set. The battle loop is
# stubbed out so the line plays on its own real 15 second timer.
func test_space_takes_a_long_line_down_at_once():
	var save = PlayerSave.new_game("SpaceCut", 0)
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}
	var scene = partial_double(BattleSceneRes).instantiate()
	stub(scene, "_battle_loop").to_do_nothing()
	add_child_autofree(scene)
	scene.start_battle({"battle_id": 105, "is_story_progress": false, "is_boss": false, "train_cap": 9})
	var line: Dictionary = scene._pending_setup_events[0]
	var done: Array = [false]
	var show_line: Callable = func():
		await scene._play_speech(line)
		done[0] = true
	show_line.call()

	await wait_process_frames(2)
	assert_eq(scene.speech_box.speaker_label.text, "Twisted Experiment", "the 15 second line is up")
	assert_true(scene.speech_box.showing)
	scene._input(_space_press())
	await wait_process_frames(2)
	assert_true(done[0], "Space took it down within two frames")
	assert_false(scene.speech_box.showing, "and the speech box has started to fade out")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The speech box is combatScript, DefineSprite 3367. It sits at x 473.3 for a
# speaker on side 2 and x 21.8 for anyone else, at y 460.7 (frame_217/
# PlaceObject2_3389_480 enterFrame, lines 819-828).
# The numbers come from speech_box.json, which extract_speech_box reads out of
# those scripts.
var _box_numbers: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/ui/battle/speech_box.json"))


# Starts battle 105 with its battle loop stubbed out, and with the scene's own
# _process turned off so a test steps the battle clock by hand, one SWF frame
# per call to _step_frames.
func _speech_scene() -> Node:
	var save = PlayerSave.new_game("SpeechBoxLook", 0)
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}
	var scene = partial_double(BattleSceneRes).instantiate()
	stub(scene, "_battle_loop").to_do_nothing()
	add_child_autofree(scene)
	scene.start_battle({"battle_id": 105, "is_story_progress": false, "is_boss": false, "train_cap": 9})
	scene.set_process(false)
	scene.animation_speed = 1.0
	return scene


func _step_frames(scene: Node, frames: int) -> void:
	for i in frames:
		scene._process(SWF_FRAME_SECONDS)


# A SPEECH event for `slot`, built from battle 105's first line so it carries
# every field the runner gives a real one.
func _line_from(scene: Node, slot: int, name: String, say: String, seconds: float) -> Dictionary:
	var line: Dictionary = scene._pending_setup_events[0].duplicate()
	line["speaker_slot"] = slot
	line["speaker_name"] = name
	line["say"] = say
	line["time_to_say"] = seconds
	line["voice_over"] = ""
	return line


func _end_test_speech(scene: Node) -> void:
	scene._line_cut = true
	scene.set_process(true)
	await wait_process_frames(2)
	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


func test_a_side_two_speakers_box_sits_at_the_right():
	var scene = _speech_scene()
	scene._play_speech(_line_from(scene, 2, "Twisted Experiment", "Hello", 5.0))
	assert_almost_eq(scene.speech_box.position.x, _box_numbers["x_side_two"], 0.05)
	assert_almost_eq(scene.speech_box.position.y, _box_numbers["y"], 0.05)
	await _end_test_speech(scene)


func test_a_side_one_speakers_box_sits_at_the_left():
	var scene = _speech_scene()
	scene._play_speech(_line_from(scene, 1, "Sonny", "Hello", 5.0))
	assert_almost_eq(scene.speech_box.position.x, _box_numbers["x_others"], 0.05)
	assert_almost_eq(scene.speech_box.position.y, _box_numbers["y"], 0.05)
	await _end_test_speech(scene)


func test_the_narrators_box_sits_at_the_left():
	var scene = _speech_scene()
	scene._play_speech(_line_from(scene, 0, BattleRunner.NARRATOR_NAME, "Hello", 5.0))
	assert_almost_eq(scene.speech_box.position.x, _box_numbers["x_others"], 0.05)
	assert_almost_eq(scene.speech_box.position.y, _box_numbers["y"], 0.05)
	await _end_test_speech(scene)


const FLASH_BATTLE_100_CAPTURE: String = "res://references/traced_runs/web_flash_battle100.png"
const CAPTURE_TITLE_BAR_HEIGHT: int = 28
const HALF_COVERED: float = 0.5


func _is_hint_green(pixel: Color) -> bool:
	return pixel.g8 > 150 and pixel.g8 - pixel.b8 > 60


func _hint_ink_in_flash_on_the_left() -> Rect2:
	var capture := Image.load_from_file(ProjectSettings.globalize_path(FLASH_BATTLE_100_CAPTURE))
	var ink := Rect2i()
	for y: int in range(400, 450):
		for x: int in capture.get_width():
			if _is_hint_green(capture.get_pixel(x, y + CAPTURE_TITLE_BAR_HEIGHT)):
				var pixel := Rect2i(x, y, 1, 1)
				ink = ink.merge(pixel) if ink.has_area() else pixel
	return Rect2(ink)


func _text_ink_on_stage(label: Label, outline: int = 0) -> Rect2:
	var text_server: TextServer = TextServerManager.get_primary_interface()
	var font: Font = label.get_theme_font("font")
	var font_size: int = label.get_theme_font_size("font_size")
	var face: RID = font.get_rids()[0]
	var cache := Vector2i(font_size, outline)
	var ink := Rect2()
	for i: int in label.text.length():
		var glyph: int = text_server.font_get_glyph_index(face, font_size, label.text.unicode_at(i), 0)
		var glyph_size: Vector2 = text_server.font_get_glyph_size(face, cache, glyph)
		if glyph_size.x <= 0.0 or label.text[i] == " ":
			continue
		var pen: Vector2 = label.get_character_bounds(i).position + Vector2(0.0, font.get_ascent(font_size))
		var corner: Vector2 = pen + text_server.font_get_glyph_offset(face, cache, glyph)
		var atlas: Image = text_server.font_get_texture_image(face, cache, text_server.font_get_glyph_texture_idx(face, cache, glyph))
		var in_atlas := Rect2i(text_server.font_get_glyph_uv_rect(face, cache, glyph))
		assert_eq(Vector2(in_atlas.size), glyph_size, "the atlas holds the glyph at its drawn size")
		for y: int in in_atlas.size.y:
			for x: int in in_atlas.size.x:
				if atlas.get_pixelv(in_atlas.position + Vector2i(x, y)).a > HALF_COVERED:
					var pixel := Rect2(corner + Vector2(x, y), Vector2.ONE)
					ink = ink.merge(pixel) if ink.has_area() else pixel
	return label.get_global_transform() * ink


func _assert_hint_matches_flash(scene: Node, box_shift: float, who: String) -> void:
	var flash: Rect2 = _hint_ink_in_flash_on_the_left()
	flash.position.x += box_shift
	var port: Rect2 = _text_ink_on_stage(scene.speech_box.hint_label)
	assert_eq(scene.speech_box.hint_label.text, "Press SPACEBAR to Skip")
	assert_true(scene.get_viewport().get_visible_rect().encloses(port), "%s: the whole hint %s is in the window" % [who, port])
	assert_almost_eq(port.position, flash.position, Vector2.ONE, "%s: the hint starts where Flash draws it" % who)
	assert_almost_eq(port.end, flash.end, Vector2.ONE, "%s: the hint ends where Flash draws it" % who)


func test_the_whole_skip_hint_shows_where_flash_draws_it_for_every_speaker():
	var to_the_right: float = _box_numbers["x_side_two"] - _box_numbers["x_others"]
	var scene = _speech_scene()
	scene._play_speech(_line_from(scene, 0, BattleRunner.NARRATOR_NAME, "Hello", 5.0))
	_assert_hint_matches_flash(scene, 0.0, "narrator")
	scene._play_speech(_line_from(scene, 1, "Sonny", "Hello", 5.0))
	_assert_hint_matches_flash(scene, 0.0, "side 1")
	scene._play_speech(_line_from(scene, 2, "Twisted Experiment", "Hello", 5.0))
	_assert_hint_matches_flash(scene, to_the_right, "side 2")
	await _end_test_speech(scene)


func test_the_skip_hints_glow_reaches_as_far_as_the_swfs_and_pulses_with_the_letters():
	var glow: Dictionary = _box_numbers["hint"]["glow"]
	var scene = _speech_scene()
	var hint: Label = scene.speech_box.hint_label
	var letters: Rect2 = _text_ink_on_stage(hint)
	var outlined: Rect2 = _text_ink_on_stage(hint, hint.get_theme_constant("outline_size"))
	assert_eq(outlined, letters.grow(glow["blur_x"] / 2.0), "the glow reaches half its blur past the letters")
	assert_eq(hint.get_theme_color("font_outline_color"), Color(glow["color"], glow["alpha"]), "the glow's own color as the pulse starts")
	scene.speech_box.advance(22)
	assert_eq(hint.get_theme_color("font_color"), Color.WHITE, "the letters at the peak of the pulse")
	assert_eq(hint.get_theme_color("font_outline_color"), Color.WHITE, "the glow at the peak of the pulse")
	await _end_test_speech(scene)


# The box writes the speaker's name and the line in two fields and sends its
# face clip to the frame named after the speaker (conductor lines 829-831).
func test_the_box_shows_the_speakers_name_face_and_line():
	var scene = _speech_scene()
	scene._play_speech(_line_from(scene, 1, "Sonny", "I can take him.", 5.0))
	assert_eq(scene.speech_box.speaker_label.text, "Sonny")
	assert_eq(scene.speech_box.line_label.text, "I can take him.")
	assert_eq(scene.speech_box.face_name, "Sonny")
	await _end_test_speech(scene)


# The face clip, DefineSprite 2978, has no frame for 11 of the battle speakers,
# such as Metabii. The original leaves the last face up for them, and the port
# shows an empty face well instead.
func test_a_speaker_with_no_face_frame_shows_an_empty_face_well():
	var scene = _speech_scene()
	scene._play_speech(_line_from(scene, 1, "Sonny", "Hello", 5.0))
	scene._play_speech(_line_from(scene, 2, "Metabii", "Hello", 5.0))
	assert_eq(scene.speech_box.speaker_label.text, "Metabii", "the box names the new speaker")
	assert_eq(scene.speech_box.face_name, "", "and shows no face")
	assert_null(scene.speech_box.face.texture)
	await _end_test_speech(scene)


# The Traced run replayed combatScript's enterFrame with a line up on frames 1
# to 30, none on 31 to 55, and a line up again from frame 56 (FADE case
# "speech" of alpha_steps_probe.as). The box passes 100 on the frame it gets
# there, and the next frame sets it back to 100.
func _speech_alphas(scene: Node, frames: int) -> Array[float]:
	var shown: Array[float] = []
	for _frame: int in frames:
		_step_frames(scene, 1)
		shown.append(scene.speech_box.alpha)
	return shown


func test_the_box_fades_in_on_the_frames_the_traced_run_measured():
	var measured: Array[float] = AlphaSteps.values("FADE", "speech")
	var scene = _speech_scene()
	scene._play_speech(_line_from(scene, 1, "Sonny", "Hello", 5.0))
	assert_eq(scene.speech_box.alpha, measured[0], "the box starts clear")
	assert_eq(_speech_alphas(scene, 30), measured.slice(1, 31), "every frame of the fade in")
	assert_eq(scene.speech_box.modulate.a, 1.0, "and the box is fully up")
	await _end_test_speech(scene)


func test_the_box_fades_out_and_in_again_on_the_frames_the_traced_run_measured():
	var measured: Array[float] = AlphaSteps.values("FADE", "speech")
	var scene = _speech_scene()
	var done: Array = [false]
	var show_line: Callable = func():
		await scene._play_speech(_line_from(scene, 1, "Sonny", "Hello", 1.0))
		done[0] = true
	show_line.call()
	assert_eq(_speech_alphas(scene, 30), measured.slice(1, 31), "up for the line's 30 frames")
	assert_eq(_speech_alphas(scene, 25), measured.slice(31, 56), "every frame of the fade out")
	assert_eq(scene.speech_box.modulate.a, 0.0, "the box is clear")
	assert_true(done[0], "and _play_speech has returned")
	scene._play_speech(_line_from(scene, 1, "Sonny", "Again", 5.0))
	assert_eq(_speech_alphas(scene, measured.size() - 56), measured.slice(56), "a new line fades in from below 0")
	await _end_test_speech(scene)


# The music plays at 100 - _alpha / 1.2 percent while the box is up, so about
# 16.7 percent when it is fully up, and 100 again once it has faded out.
func test_the_music_drops_to_17_percent_while_the_box_is_up():
	var scene = _speech_scene()
	var done: Array = [false]
	var show_line: Callable = func():
		await scene._play_speech(_line_from(scene, 1, "Sonny", "Hello", 1.0))
		done[0] = true
	show_line.call()
	var measured: Array[float] = AlphaSteps.values("FADE", "speech")
	_step_frames(scene, 25)
	assert_almost_eq(AudioManagerAuto.music_level, 100.0 - 100.0 / _box_numbers["music_divisor"], 0.001, "the music sits at about 17 percent")
	_step_frames(scene, 30)
	assert_almost_eq(AudioManagerAuto.music_level, 100.0 - measured[55] / _box_numbers["music_divisor"], 0.001, "and comes back after the box fades out")
	await _end_test_speech(scene)


# The speaker's own speech clip plays a 57 frame "!" bubble over their head
# (conductor line 842). The narrator has no unit, so no bubble plays for it.
func test_the_bubble_plays_on_the_speaker():
	var scene = _speech_scene()
	scene._play_speech(_line_from(scene, 2, "Twisted Experiment", "Hello", 5.0))
	assert_true(scene._presenters[2].speech_bubble_playing, "the speaker's bubble plays")
	assert_false(scene._presenters[1].speech_bubble_playing, "and nobody else's does")
	await _end_test_speech(scene)


func test_no_bubble_plays_for_the_narrator():
	var scene = _speech_scene()
	scene._play_speech(_line_from(scene, 0, BattleRunner.NARRATOR_NAME, "Hello", 5.0))
	for slot in scene._presenters:
		assert_false(scene._presenters[slot].speech_bubble_playing, "slot %d has no bubble" % slot)
	await _end_test_speech(scene)


func _move_result(kind: MoveResult.Kind, direction: MoveResult.Direction, amount: float) -> MoveResult:
	var result := MoveResult.new()
	result.kind = kind
	result.direction = direction
	result.amount = amount
	return result


func _space_press() -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = KEY_SPACE
	event.pressed = true
	return event


# Starts a battle in a scene whose _pause records every line the speech box
# shows: its text, how many seconds it stays up and whether the player could act
# meanwhile. It returns them at the player's first decision, or at the end of a
# battle that never reaches one, so they hold every line that plays before it.
func _speech_box_lines(battle_id: int, difficulty: CombatUnit.Difficulty) -> Array:
	var run: Dictionary = await _pauses_to_first_decision(battle_id, difficulty)
	return run["pauses"].filter(func(pause): return pause[0] != "")


# What the speech box shows as "speaker: line", or "" while no line is up.
func _line_on_screen_text(scene: Node) -> String:
	if not scene.speech_box.showing:
		return ""
	return "%s: %s" % [scene.speech_box.speaker_label.text, scene.speech_box.line_label.text]


# Starts a battle in a scene whose _pause only records each wait it is asked
# for: the speech box's text, the seconds, and whether the player could act
# meanwhile. during_pause, when given, runs inside each wait with the scene and
# that record, the way a key pressed mid-wait would land. Returns the scene and
# the records at the player's first decision, or once the battle is over when a
# hit kills Sonny before he gets one, as battle 105's opening crit can.
func _pauses_to_first_decision(battle_id: int, difficulty: CombatUnit.Difficulty, during_pause: Callable = Callable()) -> Dictionary:
	var save = PlayerSave.new_game("SpeechBox", 0)
	save.difficulty = difficulty
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = partial_double(BattleSceneRes).instantiate()
	var pauses: Array = []
	stub(scene, "_pause").to_call(func(seconds: float):
		var pause: Array = [_line_on_screen_text(scene), seconds, scene.decision_open]
		pauses.append(pause)
		if during_pause.is_valid():
			during_pause.call(scene, pause)
	)
	add_child_autofree(scene)
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": battle_id, "is_story_progress": false, "is_boss": false, "train_cap": 9})
	await wait_until(func(): return scene.decision_open or scene._finished, 5)

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true
	return {"scene": scene, "pauses": pauses}


func _an_effect_is_playing() -> bool:
	return AudioManagerAuto.is_effect_playing()


# Battle 100 started at animation_speed 0 from a pick that holds `extra` as well,
# the way ZoneManager hands the screen a pick.
func _start_battle_100_with(extra: Dictionary) -> Control:
	GameData.current_save = PlayerSave.new_game("PickStart", 0)
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}
	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	var pick: Dictionary = {"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": BattleSetup.DEFAULT_TRAIN_CAP}
	pick.merge(extra)
	scene.start_battle(pick)
	return scene


# A pick that names a Cutscene plays it before the fight, with every sound
# stopped first. The zone 1 story orb does both for CS_CUT1 at 109
# (DefineButton2_3188 on(press), lines 18-24), and only the clip's end goes on to
# the battle. CS_INTRO2 leads into battle 100 the same way, through IntroSeq2
# (frame_293/DoAction.as:1 and frame_180/DoAction.as).
func test_a_pick_with_a_cutscene_stops_every_sound_and_plays_it_before_the_fight():
	AudioManagerAuto.play_menu_music()
	AudioManagerAuto.play_effect("sfx_hit2")
	assert_true(_an_effect_is_playing(), "sanity: an effect is playing when the pick arrives")

	var scene = _start_battle_100_with({"cutscene_before": "CS_INTRO2"})

	var cutscene: CutscenePlayer = scene.get_node_or_null("CutscenePlayer")
	assert_not_null(cutscene, "the Cutscene is playing")
	if cutscene != null:
		assert_eq(cutscene.video.stream.resource_path, "res://assets/cutscenes/CS_INTRO2.ogv", "and it is the pick's")
	assert_eq(AudioManagerAuto.music_mode, AudioManagerAuto.MusicMode.NONE, "no music plays under it")
	assert_false(_an_effect_is_playing(), "and no effect plays on into it")
	await wait_process_frames(3)
	assert_false(scene.decision_open, "the fight has not reached its first half-turn")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The original loads the battle after the Cutscene (the orb's gotoSceneKrin is
# "LOADBATTLESCENE", and IntroSeq2's last frame goes there too), and the battle
# frame picks its music once, as it loads (frame_201/DoAction.as:86). So the
# music and the first half-turn wait for the clip's end.
func test_the_battle_music_and_the_first_half_turn_start_once_the_cutscene_ends():
	var scene = _start_battle_100_with({"cutscene_before": "CS_INTRO2"})
	var cutscene: CutscenePlayer = scene.get_node_or_null("CutscenePlayer")
	assert_not_null(cutscene, "the Cutscene is playing")
	assert_ne(AudioManagerAuto.music_mode, AudioManagerAuto.MusicMode.BATTLE, "the battle music has not started while the clip plays")
	await wait_process_frames(3)
	assert_false(scene.decision_open, "and the first half-turn has not opened its Decision")
	if cutscene != null:
		cutscene.video.finished.emit()

	assert_eq(AudioManagerAuto.music_mode, AudioManagerAuto.MusicMode.BATTLE, "the battle music starts as the clip ends")
	await wait_until(func(): return scene.decision_open, 5)
	assert_true(scene.decision_open, "and the first half-turn opens its Decision")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The battle frame opens on blacker5's frame 1, which fades the battle in from
# black (DefineSprite_3355/frame_31/DoAction.as), and it loads after the
# Cutscene. So the fade starts when the clip ends and not behind it. The battle
# runs at full speed here, and the Cutscene keeps the speed 0 it was built with,
# so it ends at once.
func test_the_battle_fades_in_from_black_once_the_cutscene_ends():
	var scene = _start_battle_100_with({"cutscene_before": "CS_INTRO2"})
	var cutscene: CutscenePlayer = scene.get_node_or_null("CutscenePlayer")
	assert_not_null(cutscene, "the Cutscene is playing")
	scene.animation_speed = 1.0
	if cutscene != null:
		cutscene.video.finished.emit()

	assert_eq(scene.get_node("Fade/Black").color, Color.BLACK, "the battle opens on full black")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# A pick with no cutscene_before, or an empty one, starts the fight as it always
# did: no Cutscene, and the battle music and the first Decision at once.
func test_a_pick_with_no_cutscene_starts_the_fight_at_once():
	await _assert_the_fight_starts_at_once({})


func test_a_pick_with_an_empty_cutscene_starts_the_fight_at_once():
	await _assert_the_fight_starts_at_once({"cutscene_before": ""})


func _assert_the_fight_starts_at_once(extra: Dictionary) -> void:
	AudioManagerAuto.stop_music()
	var scene = _start_battle_100_with(extra)
	assert_null(scene.get_node_or_null("CutscenePlayer"), "no Cutscene plays")
	assert_eq(AudioManagerAuto.music_mode, AudioManagerAuto.MusicMode.BATTLE, "the battle music starts with the fight")
	await wait_until(func(): return scene.decision_open, 5)
	assert_true(scene.decision_open, "and the first half-turn opens its Decision")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true












# Starts the pick on a save made for the test, wins it before the battle loop
# runs, so no fight is played, and returns the result the battle hands the Hub.
# Autosave is off, and the scene stays, because auto_switch_scenes is off.
func _win(save: PlayerSave, pick: Dictionary) -> Dictionary:
	save.autosave = false
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}
	ZoneManager.pending_victory = {}
	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle(pick)
	scene.runner.win_condition = BattleRunner.Outcome.WIN
	await wait_for_signal(scene.battle_finished, 5)
	return ZoneManager.pending_victory


# A replay of a beaten zone's boss queues no cutscene and still has bossFight on
# (frame_219/DoAction.as:9-16), so the Hub's Proceed opens the map for it
# (DefineButton2_3004 on(release), lines 13-16).
func test_a_boss_replay_win_hands_the_hub_a_boss_win_with_no_cutscene():
	var save = PlayerSave.new_game("BossReplayMap", 0)
	save.quest_progress[1] = 10
	var victory: Dictionary = await _win(save, {"battle_id": 109, "is_story_progress": false, "is_boss": true, "train_cap": 9})
	assert_eq(victory.get("battle_id"), 109)
	assert_true(victory.get("is_boss"), "a boss win")
	assert_eq((victory["settlement"] as BattleSettlement).cutscene, "", "with no cutscene queued")


# The first win over 212 is a boss fight whose win queues no cutscene, so
# Proceed reaches the original's bossJustPwned2 branch with a Story fight that
# moves the zone on, and not only with a replay.
func test_the_first_212_win_hands_the_hub_a_boss_win_with_no_cutscene():
	var save = PlayerSave.new_game("First212Map", 0)
	save.section_in = 2
	save.quest_progress[2] = 12
	var victory: Dictionary = await _win(save, {"battle_id": 212, "is_story_progress": true, "is_boss": true, "train_cap": 9})
	assert_eq(save.quest_progress[2], 13, "the win moved the zone on")
	assert_true(victory.get("is_boss"), "a boss win")
	assert_eq((victory["settlement"] as BattleSettlement).cutscene, "", "with no cutscene queued")


func test_a_win_with_bossfight_off_hands_the_hub_no_boss_win():
	var victory: Dictionary = await _win(PlayerSave.new_game("NonBossMap", 0), {"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	assert_false(victory.get("is_boss", true))


# The player's XP bar sets playerLeveled when it fills
# (DefineSprite_3142/frame_9/PlaceObject3_3002_1197 onClipEvent(enterFrame),
# lines 21-23), and levels_gained above 0 stands for it. The save starts the win
# just short of a full bar, so the win's XP fills it.
func test_a_win_that_fills_the_xp_bar_hands_the_hub_a_level_up():
	var save = PlayerSave.new_game("LevelUpAbilities", 0)
	save.experience = Leveling.EXP_PER_LEVEL - 0.01
	var victory: Dictionary = await _win(save, {"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	assert_eq(save.level, 2, "the win filled the XP bar")
	assert_gt((victory["settlement"] as BattleSettlement).levels_gained, 0)
	assert_eq(victory.get("battle_id"), 100, "and the won battle, whose hint waits")


func test_a_win_that_leaves_the_xp_bar_short_hands_the_hub_no_level_up():
	var save = PlayerSave.new_game("NoLevelUp", 0)
	var victory: Dictionary = await _win(save, {"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	assert_eq(save.level, 1, "the win left the XP bar short of full")
	assert_eq((victory["settlement"] as BattleSettlement).levels_gained, 0)


func test_a_boss_win_that_fills_the_xp_bar_hands_the_hub_both():
	var save = PlayerSave.new_game("BossLevelUp", 0)
	save.quest_progress[1] = 10
	save.experience = Leveling.EXP_PER_LEVEL - 0.01
	var victory: Dictionary = await _win(save, {"battle_id": 109, "is_story_progress": false, "is_boss": true, "train_cap": 9})
	assert_true(victory.get("is_boss"), "a boss win")
	assert_gt((victory["settlement"] as BattleSettlement).levels_gained, 0, "that levelled the player up")


# The first wins over 109, 210 and 513 queue a cutscene and the scene it goes on
# to (frame_219/DoAction.as:32-56). The 210 win also fills the XP bar.
func test_a_cutscene_win_hands_the_hub_its_cutscene_and_goto_scene():
	var cases: Array = [
		{"zone": 1, "progress": 9, "battle": 109, "is_boss": true, "cutscene": "CS_CUT2", "goto": "overMap"},
		{"zone": 2, "progress": 10, "battle": 210, "is_boss": false, "cutscene": "CS_CUT3", "goto": "Navigation"},
		{"zone": 5, "progress": 13, "battle": 513, "is_boss": true, "cutscene": "CS_CUT5", "goto": "endMenu"},
	]
	for c: Dictionary in cases:
		var save = PlayerSave.new_game("CutsceneWin", 0)
		save.section_in = c["zone"]
		save.quest_progress[c["zone"]] = c["progress"]
		save.experience = Leveling.EXP_PER_LEVEL - 0.01
		var victory: Dictionary = await _win(save, {"battle_id": c["battle"], "is_story_progress": true, "is_boss": c["is_boss"], "train_cap": BattleSetup.DEFAULT_TRAIN_CAP})
		var settlement: BattleSettlement = victory["settlement"]
		assert_eq(settlement.cutscene, c["cutscene"], "battle %d" % c["battle"])
		assert_eq(settlement.goto_scene, c["goto"], "battle %d" % c["battle"])
		assert_gt(settlement.levels_gained, 0, "battle %d also levelled the player up" % c["battle"])


# A win over the Tutorial pays no money and no XP. The original applies both on
# the victory screen (DefineSprite_3142/frame_9), which only opens on
# Navigation's load (frame_181/PlaceObject3_3142_175 onClipEvent(load), lines
# 3-7), and a Tutorial win goes to CS_INTRO2 instead (frame_219/DoAction.as:73-77).
# The win is set before the battle loop starts, so no fight is played.
func test_winning_the_tutorial_pays_no_money_or_xp():
	var save = PlayerSave.new_game("TutorialPays", 0)
	save.euro = 120.0
	save.experience = 10.0
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 2, "is_story_progress": false, "is_boss": false, "train_cap": BattleSetup.DEFAULT_TRAIN_CAP})
	scene.runner.win_condition = BattleRunner.Outcome.WIN
	await wait_for_signal(scene.battle_finished, 5)

	assert_eq(save.euro, 120.0, "no money")
	assert_eq(save.experience, 10.0, "no XP")

	ZoneManager.pending_battle = {}
	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# A Tutorial win puts the class's two starting moves back on the first two bar
# slots, where the Tutorial had put its own two moves (frame_219/DoAction.as:65-69).
# Hydraulic has other starting moves than the default class does.
func test_winning_the_tutorial_puts_the_starting_moves_back_on_the_bar():
	var save = PlayerSave.new_game("TutorialBar", PlayerSave.PlayerClass.HYDRAULIC)
	var starting_moves: Array = TalentTree.STARTING_MOVES[PlayerSave.PlayerClass.HYDRAULIC]
	var other_slots: Array = save.move_matrix.slice(starting_moves.size())
	for i in ZoneProgression.TUTORIAL_MOVES.size():
		save.move_matrix[i] = ZoneProgression.TUTORIAL_MOVES[i]
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 2, "is_story_progress": false, "is_boss": false, "train_cap": BattleSetup.DEFAULT_TRAIN_CAP})
	scene.runner.win_condition = BattleRunner.Outcome.WIN
	await wait_for_signal(scene.battle_finished, 5)

	assert_eq(save.move_matrix, starting_moves + other_slots, "the class's starting moves are back, and no other slot changed")

	ZoneManager.pending_battle = {}
	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# A Tutorial win opens no Victory Window, because the original only opens it on
# Navigation's load (frame_181/PlaceObject3_3142_175 onClipEvent(load), lines
# 3-7), and frame_219 sends the win on to CS_INTRO2 instead (lines 73-77).
func test_winning_the_tutorial_hands_the_hub_no_victory():
	var victory: Dictionary = await _win(PlayerSave.new_game("TutorialNoVictory", 0), {"battle_id": 2, "is_story_progress": false, "is_boss": false, "train_cap": BattleSetup.DEFAULT_TRAIN_CAP})
	assert_true(victory.is_empty(), "no Victory Window waits")
	ZoneManager.pending_battle = {}


# The level 1 class split that assignPointsStart (frame_42/DoAction_15.as:57-78)
# adds onto StatSets0, worked out by hand: 19 * ratio / 40 for each of life,
# strength, magic and speed, floored, with the 2 points of residue going to the
# two largest fractions.
const TUTORIAL_CLASS_SPLIT: Dictionary[PlayerSave.PlayerClass, Array] = {
	PlayerSave.PlayerClass.BIOLOGICAL: [3, 7, 1, 8, 0],
	PlayerSave.PlayerClass.PSYCHOLOGICAL: [3, 1, 10, 5, 0],
	PlayerSave.PlayerClass.HYDRAULIC: [8, 5, 3, 3, 0],
}
# ceil(getStat(class ratio, 1, true)) for life, strength, magic and speed,
# which each stat adds to its allocation (DefineButton2_3179 on(release),
# lines 47-50), worked out by hand.
const LEVEL_1_CLASS_STATS: Dictionary[PlayerSave.PlayerClass, Array] = {
	PlayerSave.PlayerClass.BIOLOGICAL: [4, 7, 2, 8],
	PlayerSave.PlayerClass.PSYCHOLOGICAL: [4, 2, 10, 5],
	PlayerSave.PlayerClass.HYDRAULIC: [8, 5, 4, 4],
}


# The fighter's life, strength, magic and speed for an allocation. Life is 33
# times its stat (CombatUnit.VIT_LIFE_FACTOR).
func _fighter_stats(allocation: Array, player_class: PlayerSave.PlayerClass) -> Array:
	var stats: Array = []
	for i in 4:
		stats.append(float(allocation[i] + LEVEL_1_CLASS_STATS[player_class][i]))
	stats[0] *= CombatUnit.VIT_LIFE_FACTOR
	return stats


# Sonny fights the Tutorial in the state that frame_42 and the class button
# leave, because the Tutorial route reaches battle 2 (frame_165/DoAction.as)
# before frame_180 runs. frame_42/DoAction_17.as:50-51 sets equipArray0 with no
# White T-Shirt, and StatSets0, and the class button adds its split to that.
func test_the_tutorial_fighter_holds_the_frame_165_gear_and_class_split():
	var before_story: StartingState = load(PlayerSave.BEFORE_STORY_FILE)
	assert_false(before_story.equip.has(11), "the frame_42 gear has no White T-Shirt")
	ZoneManager.auto_switch_scenes = false
	for player_class in TUTORIAL_CLASS_SPLIT:
		var label: String = PlayerSave.CLASS_NAMES[player_class]
		GameData.new_game(-1, "TutorialGear", player_class)
		var save: PlayerSave = GameData.current_save
		ZoneManager.pending_battle = {}
		var pick: Dictionary = ZoneManager.request_tutorial_fight()
		pick.erase("cutscene_before")
		ZoneManager.pending_battle = {}

		var scene = add_child_autofree(BattleSceneRes.instantiate())
		scene.animation_speed = 0.0
		scene.start_battle(pick)
		var player: CombatUnit = scene.units[BattleRunner.PLAYER_SLOT]
		var allocation: Array = []
		for i in TUTORIAL_CLASS_SPLIT[player_class].size():
			allocation.append(before_story.stat_allocation[i] + TUTORIAL_CLASS_SPLIT[player_class][i])
		assert_eq(save.equip_array, before_story.equip, "%s save's gear" % label)
		assert_eq(player.equipment_ids, before_story.equip, "%s fighter's gear" % label)
		assert_eq(save.stat_allocated, allocation, "%s allocation" % label)
		assert_almost_eq(save.point_residue, 0.158, 0.001, "%s point residue" % label)
		assert_eq([player.base_life, player.base_strength, player.base_magic, player.base_speed], _fighter_stats(allocation, player_class), "%s fighter's life, strength, magic and speed" % label)
		scene.queue_free()
	ZoneManager.pending_battle = {}
	GameData.current_save = null


# A Tutorial win leaves Sonny in the state that frame_180/DoAction.as:7-8 sets
# before battle 100: equipArray0 with the White T-Shirt, and StatSets0 with no
# class split, the same as a new game that skips the Tutorial.
func test_battle_100_after_the_tutorial_uses_the_frame_180_gear_and_stats():
	var story: StartingState = load(PlayerSave.STORY_FILE)
	assert_true(story.equip.has(11), "the frame_180 gear has the White T-Shirt")
	ZoneManager.auto_switch_scenes = false
	GameData.new_game(-1, "TutorialThen100", PlayerSave.PlayerClass.BIOLOGICAL)
	var save: PlayerSave = GameData.current_save
	save.autosave = false
	ZoneManager.pending_battle = {}
	var pick: Dictionary = ZoneManager.request_tutorial_fight()
	pick.erase("cutscene_before")
	ZoneManager.pending_battle = {}
	var tutorial = add_child_autofree(BattleSceneRes.instantiate())
	tutorial.animation_speed = 0.0
	tutorial.start_battle(pick)
	tutorial.runner.win_condition = BattleRunner.Outcome.WIN
	await wait_for_signal(tutorial.battle_finished, 5)

	var next_pick: Dictionary = ZoneManager.pending_battle.duplicate()
	assert_eq(next_pick.get("battle_id"), 100, "the Tutorial win goes on to battle 100")
	next_pick.erase("cutscene_before")
	ZoneManager.pending_battle = {}
	var battle_100 = add_child_autofree(BattleSceneRes.instantiate())
	battle_100.animation_speed = 0.0
	battle_100.start_battle(next_pick)
	var player: CombatUnit = battle_100.units[BattleRunner.PLAYER_SLOT]
	assert_eq(save.equip_array, story.equip, "the save's gear")
	assert_eq(player.equipment_ids, story.equip, "the battle 100 fighter's gear")
	assert_eq(save.stat_allocated, story.stat_allocation, "the class split is gone")
	assert_eq([player.base_life, player.base_strength, player.base_magic, player.base_speed], _fighter_stats(story.stat_allocation, PlayerSave.PlayerClass.BIOLOGICAL), "battle 100 life, strength, magic and speed")
	ZoneManager.pending_battle = {}
	GameData.current_save = null


# A Tutorial win goes on to CS_INTRO2 and then to battle 100 as a Story fight.
# The win jumps to the cutsceneSequence that IntroSeq set
# (frame_165/DoAction.as:8 and frame_219/DoAction.as:73-77), CS_INTRO2's end goes
# to IntroSeq2 (frame_293/DoAction.as:1), and IntroSeq2 starts battle 100 with
# progressFight on (frame_180/DoAction.as:2-3). The pick waits in ZoneManager for
# the next Battle screen.
func test_winning_the_tutorial_goes_on_to_battle_100_after_cs_intro2():
	var save = PlayerSave.new_game("TutorialNext", 0)
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 2, "is_story_progress": false, "is_boss": false, "train_cap": BattleSetup.DEFAULT_TRAIN_CAP})
	scene.runner.win_condition = BattleRunner.Outcome.WIN
	await wait_for_signal(scene.battle_finished, 5)

	var pick: Dictionary = ZoneManager.pending_battle
	assert_eq(pick.get("battle_id"), 100, "the next fight is battle 100")
	assert_true(pick.get("is_story_progress", false), "as a Story fight")
	assert_eq(pick.get("cutscene_before"), "CS_INTRO2", "with CS_INTRO2 before it")

	ZoneManager.pending_battle = {}
	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# START with the Tutorial off goes through CS_INTRO2 to IntroSeq2's last frame,
# which sets soundPlayCounter to 3 and bangStart on (frame_180/DoAction.as:4-6).
# So battle 100 plays _music_battle2 and starts it at full volume.
func test_a_new_game_without_the_tutorial_plays_battle2_at_full_volume_in_battle_100():
	_start_the_main_menu_music()
	GameData.current_save = PlayerSave.new_game("FirstFightMusic", 0)
	ZoneManager.auto_switch_scenes = false
	var pick: Dictionary = ZoneManager.request_new_game_fight()
	ZoneManager.pending_battle = {}

	_start_pick_past_its_cutscene(pick)
	_assert_the_track_plays_at_full_volume("_music_battle2", "battle 100")

	AudioManagerAuto.stop_music()
	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# START with the Tutorial on goes through CS_INTRO to IntroSeq's last frame, which
# sets soundPlayCounter to 1 and bangStart on (frame_165/DoAction.as:4-5), so
# battle 2 plays _music_battle1 at full volume. The win goes through CS_INTRO2 to
# IntroSeq2, which sets the counter to 3 and bangStart on again
# (frame_180/DoAction.as:4-6), so battle 100 plays _music_battle2 at full volume.
func test_the_tutorial_and_the_battle_100_after_it_play_the_original_tracks():
	_start_the_main_menu_music()
	GameData.current_save = PlayerSave.new_game("TutorialMusic", 0)
	ZoneManager.auto_switch_scenes = false
	var tutorial_pick: Dictionary = ZoneManager.request_tutorial_fight()
	ZoneManager.pending_battle = {}

	var tutorial: Control = _start_pick_past_its_cutscene(tutorial_pick)
	_assert_the_track_plays_at_full_volume("_music_battle1", "the Tutorial's battle 2")
	tutorial.runner.win_condition = BattleRunner.Outcome.WIN
	await wait_for_signal(tutorial.battle_finished, 5)
	var next_pick: Dictionary = ZoneManager.pending_battle
	ZoneManager.pending_battle = {}
	assert_eq(next_pick.get("battle_id"), 100, "sanity: the Tutorial win goes on to battle 100")

	_start_pick_past_its_cutscene(next_pick)
	_assert_the_track_plays_at_full_volume("_music_battle2", "battle 100 after the Tutorial")

	AudioManagerAuto.stop_music()
	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The main menu starts the rotation's first track, as a fresh start of the game
# does, so each test begins where a new game begins.
func _start_the_main_menu_music() -> void:
	AudioManagerAuto.stop_music()
	AudioManagerAuto.reset_music_rotation()
	AudioManagerAuto.bang_start = false
	AudioManagerAuto.play_menu_music()


# Starts the pick at animation_speed 0 and ends its Cutscene at once, so the
# battle music starts as it does at the clip's end.
func _start_pick_past_its_cutscene(pick: Dictionary) -> Control:
	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle(pick)
	var cutscene: CutscenePlayer = scene.get_node_or_null("CutscenePlayer")
	assert_not_null(cutscene, "the pick's Cutscene plays first")
	if cutscene != null:
		cutscene.video.finished.emit()
	return scene


# Full volume means the track starts at the level that music_level asks for, with
# no fade running and no other track still playing.
func _assert_the_track_plays_at_full_volume(cue: String, fight: String) -> void:
	var music: AudioStreamPlayer = AudioManagerAuto.music_player()
	var other: AudioStreamPlayer = AudioManagerAuto.previous_music_player()
	assert_eq(music.stream.resource_path, "res://assets/audio/%s.mp3" % cue, "%s plays %s" % [fight, cue])
	assert_true(music.playing, "and the track is playing")
	assert_almost_eq(music.volume_db, AudioManagerAuto.level_db(), 0.001, "%s starts at full volume" % fight)
	var fade: Tween = AudioManagerAuto.music_fade()
	assert_false(fade != null and fade.is_running(), "with no fade running")
	assert_false(other.playing, "and no other track playing")


# A left click on the control's center, pushed through the viewport's GUI input.
func _click(viewport: Viewport, control: Control) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = control.get_global_rect().get_center()
		event.global_position = event.position
		viewport.push_input(event, true)


# Presses and releases the key, because a focused button acts on the release.
func _press(viewport: Viewport, key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		viewport.push_input(event, true)




# The TUNNELS story orb compares the first fight at 409 against progressMax1,
# which questHub never defines, so bossFight stays false (DefineButton2_3239
# on(press), line 14) and addSound("Music", 2) plays the rotation's next track
# instead of _music_boss (frame_42/DoAction.as:55-77). A replay of the beaten
# zone sets bossFight at line 11, so the Hydra at 408 gets _music_boss.
func test_the_first_409_fight_plays_the_rotation_track_and_the_replay_the_boss_track():
	var save = PlayerSave.new_game("TunnelsMusic", 0)
	save.section_in = 4
	GameData.current_save = save
	var previous_zone: int = ZoneManager.current_zone
	ZoneManager.current_zone = 4
	ZoneManager.auto_switch_scenes = false
	for progress in [9, 10]:
		save.quest_progress[4] = progress
		AudioManagerAuto.stop_music()
		var cue: String = "_music_boss" if progress == 10 else AudioManagerAuto.MUSIC_ROTATION[AudioManagerAuto.rotation_counter]
		var info: Dictionary = ZoneManager.request_story_fight()
		ZoneManager.pending_battle = {}
		assert_eq(info.get("battle_id"), 409 if progress == 9 else 408, "the orb's pick at progress %d" % progress)
		var scene = add_child_autofree(BattleSceneRes.instantiate())
		scene.animation_speed = 0.0
		scene.start_battle(info)
		var music: AudioStreamPlayer = AudioManagerAuto.music_player()
		assert_eq(music.stream.resource_path, "res://assets/audio/%s.mp3" % cue, "battle %d's track" % info.get("battle_id"))

	AudioManagerAuto.stop_music()
	ZoneManager.current_zone = previous_zone
	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The Victory Window shows the battle's settlement. Battle 1000, a training
# orb's fight, has only the -2 marker, so with Roald joined and deployed second, Veradux fights it
# and Roald doesn't, and the Window has rows for Sonny and Veradux alone. The
# win pays 7, round(0.7 * respecValue(1)), Sonny's XP is expWorkOut(1, 1), 90,
# and the battle's one drop is a pull from its rare pool. The Hub opens on the
# result the battle hands it.
func test_the_hub_opens_the_victory_window_on_the_battles_settlement():
	var save = PlayerSave.new_game("VictorySettlement", 0)
	save.party_roster = [0, 1, 2, -1, -1, -1]
	await _win(save, {"battle_id": 1000, "is_story_progress": false, "is_boss": false, "train_cap": 9})
	var game: Control = add_child_autofree(load("res://scenes/game.tscn").instantiate())
	var victory: VictoryWindow = game.get_node("VictoryWindow")
	assert_true(victory.visible, "the Hub opens the Victory Window")
	assert_eq(victory.get_node("MoneyValue").text, String.chr(0x20ac) + "7", "with the money the win paid")
	assert_eq(victory.get_node("ExpValue").text, "90%", "the XP Sonny earned")
	var drop_slots: Array = []
	for row: Node in victory.get_node("Drops").get_children():
		drop_slots.append_array(row.get_children().filter(func(slot): return slot is ItemSlot and slot.item != null))
	var rare_pool: Array = [300, 301, 302, 303, 304, 500]
	assert_eq(drop_slots.map(func(slot): return slot.item.id in rare_pool), [true], "the drop")
	var rows: Array = ["PlayerSlot", "CompanionSlot0", "CompanionSlot1"].map(
		func(slot): return victory.get_node("ExpRows/%s/Row" % slot))
	var shown: Array = rows.filter(func(row): return row.visible)
	assert_eq(shown.map(func(row): return row.name_label.text), ["Sonny", "Veradux"], "and rows for Sonny and Veradux alone")
	var drop: ItemSlot = drop_slots[0]
	var item_id: int = drop.item.id
	drop.slot_clicked.emit(drop)
	assert_has(save.item_array, item_id, "a clicked drop lands in the inventory")


# A win's achievements go to ZoneManager.achievements_path, which this file
# points at a file of its own, so a first win of 109 unlocks The Tape there.
func test_a_win_unlocks_into_zone_managers_achievements_file():
	if FileAccess.file_exists(ACHIEVEMENTS_FILE):
		DirAccess.remove_absolute(ACHIEVEMENTS_FILE)
	var save = PlayerSave.new_game("SceneTape", 0)
	save.quest_progress[1] = 9
	save.autosave = false
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 109, "is_story_progress": true, "is_boss": true, "train_cap": 9})
	scene.runner.win_condition = BattleRunner.Outcome.WIN
	await wait_for_signal(scene.battle_finished, 5)
	assert_true(Achievements.load_unlocked(ACHIEVEMENTS_FILE)[0], "The Tape is in ZoneManager's file")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# Battle 100 with its outcome set before the battle loop starts, so the loop
# goes straight to _finish_battle() and no fight is played.
func _finish_battle_100_with(outcome: BattleRunner.Outcome) -> Control:
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}
	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": false, "is_boss": false, "train_cap": 9})
	scene.runner.win_condition = outcome
	await wait_for_signal(scene.battle_finished, 5)
	ZoneManager.auto_switch_scenes = true
	return scene


# The original's end clip sends a draw to loseCombat as well
# (DefineSprite_3355/frame_85/DoAction.as:5-16, frame_241/DoAction.as:1), and
# loseCombat resets the game and opens gameOverMenu, root frame 104
# (frame_230/DoAction.as:1-5, frame_43/DoAction.as:21-25). Frame 104 fills its
# texts from KrinLang.ENGLISH (frame_104/DoAction.as:1-3, with the strings at
# frame_1/DoAction.as:258-259 and 2239), and its Back caption shows MENU[26]
# (frame_46/DoAction.as:1, frame_1/DoAction.as:234). The reset also runs
# stopAllSounds() (frame_41/DoAction_2.as:13).
func _assert_game_over_screen(scene: Control) -> void:
	assert_true(ZoneManager.pending_victory.is_empty(), "no Victory Window waits")
	assert_eq(AudioManagerAuto.music_mode, AudioManagerAuto.MusicMode.NONE, "the music stops")
	var game_over = scene.get_node_or_null("UI/GameOverScreen")
	assert_not_null(game_over, "the game over screen is up")
	if game_over == null:
		return
	assert_true(game_over.is_visible_in_tree(), "and showing")
	var strings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://dev/converted_json/strings.json"))
	assert_eq(game_over.get_node("DeadLabel").text, strings["MENU"][50], "MENU[50]")
	assert_eq(game_over.get_node("ReloadLabel").text, "< %s >" % strings["MENU"][51], "MENU[51] between angle brackets")
	assert_eq(game_over.get_node("TipLabel").text, strings["GOTIP"][0], "GOTIP[0]")
	assert_eq(game_over.get_node("Back/Caption").text, strings["MENU"][26], "MENU[26]")


func test_a_loss_ends_the_game_on_the_game_over_screen():
	GameData.current_save = PlayerSave.new_game("LossFlow", 0)
	var scene = await _finish_battle_100_with(BattleRunner.Outcome.LOSS)
	_assert_game_over_screen(scene)
	GameData.current_save = null


func test_a_draw_ends_the_game_on_the_game_over_screen():
	GameData.current_save = PlayerSave.new_game("DrawFlow", 0)
	var scene = await _finish_battle_100_with(BattleRunner.Outcome.DRAW)
	_assert_game_over_screen(scene)
	GameData.current_save = null


const SWF_FRAME_SECONDS: float = 1.0 / 30.0


# Battle 100 decided as `outcome` before its loop has run, then finished the way
# the loop finishes it once the runner is over. The fade runs at full speed, and
# its tween is paused before its first step so each test steps it itself.
func _decide_battle_100(outcome: BattleRunner.Outcome) -> Control:
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}
	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": false, "is_boss": false, "train_cap": 9})
	scene.runner.win_condition = outcome
	scene.animation_speed = 1.0
	scene._finish_battle()
	var fade: Tween = scene.get("_fade_tween")
	if fade != null:
		fade.pause()
	return scene


# Once winCondition is set, the conductor plays blacker5, DefineSprite 3355, on
# from the stop() on its frame 31 (frame_217/PlaceObject2_3389_480 enterFrame,
# lines 257-261, and DefineSprite_3355/frame_31/DoAction.as). Its frames 32 to 82
# fade black shape 333 in, and its frame 85 takes the shape away and sends the
# result (DefineSprite_3355/frame_85/DoAction.as:5-16), 54 frames or 1.8 s after
# the battle was decided. Each step ends halfway through a frame, so a check reads
# the alpha the SWF gives that frame. black_after is the black that the result's
# own frame shows once frame 85 has sent it.
func _assert_fades_to_black_before(scene: Control, result_is_up: Callable, black_after: float) -> void:
	var fade: Tween = scene.get("_fade_tween")
	assert_not_null(fade, "the decided battle starts a fade")
	if fade == null:
		return
	var black: ColorRect = scene.get_node("Fade/Black")
	fade.custom_step(SWF_FRAME_SECONDS * 0.5)
	assert_eq(black.color.a, 0.0, "frame 31 shows no black")
	fade.custom_step(SWF_FRAME_SECONDS * 2.0)
	assert_eq(black.color.a, 10.0 / 256.0, "frame 33 shows the first black")
	fade.custom_step(SWF_FRAME_SECONDS * 49.0)
	assert_eq(black.color.a, 1.0, "frame 82 is full black")
	fade.custom_step(SWF_FRAME_SECONDS * 2.0)
	assert_eq(black.color.a, 1.0, "and frame 84 still is")
	assert_false(result_is_up.call(), "with no result up yet")
	fade.custom_step(SWF_FRAME_SECONDS)
	assert_true(result_is_up.call(), "frame 85 sends the result")
	assert_eq(black.color.a, black_after, "and the black is as the result's frame shows it")


# The original pays a win on winCombat and on the Victory Window's own frame,
# and both come after blacker5's frame 85 (frame_219/DoAction.as and
# DefineSprite_3142/frame_9). winCombat, root frames 218 and 219, shows black
# shape 333 over the stage and goes on to Navigation, so the black stays until
# the Hub is up.
func test_a_win_fades_to_black_before_it_hands_the_hub_its_victory():
	var save = PlayerSave.new_game("FadeWin", 0)
	save.autosave = false
	GameData.current_save = save
	ZoneManager.pending_victory = {}
	var euro: float = save.euro
	var scene = _decide_battle_100(BattleRunner.Outcome.WIN)
	assert_eq(save.euro, euro, "the win pays nothing when the fade starts")
	_assert_fades_to_black_before(scene, func(): return not ZoneManager.pending_victory.is_empty(), 1.0)
	assert_gt(save.euro, euro, "and pays once the fade has played")
	GameData.current_save = null


func test_a_loss_fades_to_black_before_the_game_over_screen():
	GameData.current_save = PlayerSave.new_game("FadeLoss", 0)
	var scene = _decide_battle_100(BattleRunner.Outcome.LOSS)
	_assert_fades_to_black_before(scene, func(): return scene.get_node_or_null("UI/GameOverScreen") != null, 0.0)
	GameData.current_save = null


func test_a_draw_fades_to_black_before_the_game_over_screen():
	GameData.current_save = PlayerSave.new_game("FadeDraw", 0)
	var scene = _decide_battle_100(BattleRunner.Outcome.DRAW)
	_assert_fades_to_black_before(scene, func(): return scene.get_node_or_null("UI/GameOverScreen") != null, 0.0)
	GameData.current_save = null


# The battle frame opens on blacker5's frame 1, and its frames 1 to 28 fade black
# shape 333 out before the stop() on its frame 31, so every battle fades in from
# black. The clip sits on the battle frame's top depth, and the shape covers the
# whole stage.
func test_a_battle_fades_in_from_black():
	GameData.current_save = PlayerSave.new_game("FadeIn", 0)
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}
	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.start_battle({"battle_id": 100, "is_story_progress": false, "is_boss": false, "train_cap": 9})
	var fade: Tween = scene.get("_fade_tween")
	assert_not_null(fade, "the battle starts a fade")
	if fade != null:
		fade.pause()
		var black: ColorRect = scene.get_node("Fade/Black")
		assert_eq(black.color, Color.BLACK, "the battle opens on full black")
		assert_eq(black.get_global_rect(), scene.get_viewport_rect(), "over the whole window")
		assert_gt(scene.get_node("Fade").layer, scene.get_node("UI").layer, "and over the turn and speech labels")
		fade.custom_step(SWF_FRAME_SECONDS * 27.5)
		assert_eq(black.color.a, 1.0 / 256.0, "frame 28 shows the last black")
		fade.custom_step(SWF_FRAME_SECONDS)
		assert_eq(black.color.a, 0.0, "and frame 29 none")
	ZoneManager.auto_switch_scenes = true
	GameData.current_save = null


# The reset that runs before gameOverMenu calls stopAllSounds()
# (frame_41/DoAction_2.as:13), which stops the effects as well as the music. The
# loss is set before the battle loop starts, so no fight is played and the test
# plays Sonny's death cry itself.
func test_the_game_over_screen_stops_sound_effects_too():
	GameData.current_save = PlayerSave.new_game("LossEffects", 0)
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": false, "is_boss": false, "train_cap": 9})
	scene.runner.win_condition = BattleRunner.Outcome.LOSS
	AudioManagerAuto.play_effect(scene.units[BattleRunner.PLAYER_SLOT].voice_die)
	assert_true(_an_effect_is_playing(), "Sonny's death cry is playing when the battle ends")
	await wait_for_signal(scene.battle_finished, 5)
	assert_not_null(scene.get_node_or_null("UI/GameOverScreen"), "the loss shows the game over screen")
	assert_false(_an_effect_is_playing(), "and no effect plays on over it")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# Starts the menu music the way the hub does when it opens (game.gd's _ready())
# and returns the cue it picked.
func _hub_menu_track() -> String:
	AudioManagerAuto.play_menu_music()
	var player: AudioStreamPlayer = AudioManagerAuto.music_player()
	return player.stream.resource_path.get_file().get_basename()
# The reset before gameOverMenu also sets soundPlayCounter and soundModeKrin back
# to 0 (frame_41/DoAction_2.as:12-14), so the hub that Re-Load opens starts the
# rotation over on its first menu track (frame_181/DoAction.as:15). The test
# leaves the rotation on _music_menu2, where one menu track and one battle track
# leave it.
func test_the_game_over_screen_starts_the_menu_rotation_over():
	GameData.current_save = PlayerSave.new_game("LossRotation", 0)
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": false, "is_boss": false, "train_cap": 9})
	scene.runner.win_condition = BattleRunner.Outcome.LOSS
	AudioManagerAuto.rotation_counter = 2
	await wait_for_signal(scene.battle_finished, 5)
	assert_not_null(scene.get_node_or_null("UI/GameOverScreen"), "the loss shows the game over screen")
	assert_eq(_hub_menu_track(), "_music_menu1", "and the hub Re-Load opens starts on the first menu track")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# Re-Load has to read the slot back from disk. The test saves a slot holding
# 100 euro in a folder of its own, loads it the way the main menu does, then
# sets the euro in memory to 999. Loading the slot again through Godot's
# resource cache would hand back that same PlayerSave, 999 euro and all.
func test_reload_brings_back_the_last_save():
	GameData.save_dir = TEST_SAVE_DIR
	DirAccess.make_dir_recursive_absolute(TEST_SAVE_DIR)
	GameData.new_game(1, "ReloadFlow")
	GameData.current_save.euro = 100.0
	assert_true(GameData.save_game(), "the test slot was written")
	assert_true(GameData.load_game(1), "and loaded back")
	GameData.current_save.euro = 999.0

	var scene = await _finish_battle_100_with(BattleRunner.Outcome.LOSS)
	var game_over = scene.get_node_or_null("UI/GameOverScreen")
	assert_not_null(game_over, "the loss shows the game over screen")
	if game_over != null:
		assert_eq(game_over.reload_last_save(), "res://scenes/game.tscn", "a saved slot reloads into the hub")
		assert_eq(GameData.current_slot, 1, "the same slot")
		assert_eq(GameData.current_save.euro, 100.0, "the saved euro, not the 999 spent since")

	GameData.current_save = null
	GameData.current_slot = -1
	DirAccess.remove_absolute(TEST_SAVE_DIR + "slot1.tres")
	DirAccess.remove_absolute(TEST_SAVE_DIR)
	GameData.save_dir = GameData.SAVE_DIR


# The debug battle's throwaway save sits in slot -1, which save_game() never
# writes, so Re-Load finds no save there and goes to the main menu, the way the
# original does for an empty slot (DefineButton2_2791 on(release), lines 9-12).
func test_reload_without_a_save_goes_to_the_main_menu():
	GameData.new_game(-1, "Debug")
	var scene = await _finish_battle_100_with(BattleRunner.Outcome.LOSS)
	var game_over = scene.get_node_or_null("UI/GameOverScreen")
	assert_not_null(game_over, "the loss shows the game over screen")
	if game_over != null:
		assert_eq(game_over.reload_last_save(), "res://scenes/main_menu.tscn", "no save, so the main menu")
	GameData.current_save = null


# RadialMenu's own tests cover the menu. This is the scene's half of it, through
# real clicks: a unit's hit button opens the menu and a pick reaches the runner.
# Orb 0's centre sits inside that same hit button, so the pick only lands while
# the menu is above the overlays in the tree.
func test_clicking_a_unit_then_an_orb_runs_that_move():
	GameData.current_save = PlayerSave.new_game("MenuWiring", 0)
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	# GUT's window sits above everything in the root viewport and would take
	# the clicks, so the scene gets a viewport of its own.
	var viewport := SubViewport.new()
	viewport.size = Vector2i(800, 575)
	add_child_autofree(viewport)
	var scene = BattleSceneRes.instantiate()
	viewport.add_child(scene)
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	await wait_until(func(): return scene.decision_open, 5)
	var player: CombatUnit = scene.units[BattleRunner.PLAYER_SLOT]
	var first_event: int = scene.runner.events.size()

	var hit_button: Button = scene._presenters[2].hit_area
	_click(viewport, hit_button)
	assert_true(scene.radial_menu.visible, "clicking the enemy opened the menu")
	var orb: Button = scene.radial_menu.orbs[0]
	assert_true(hit_button.get_global_rect().has_point(orb.get_global_rect().get_center()), "sanity: the orb overlaps the hit button")
	_click(viewport, orb)
	assert_false(scene.decision_open, "the click on the orb ended the decision")
	assert_false(scene.radial_menu.visible, "and closed the menu")

	await wait_until(func(): return scene.runner.events.size() > first_event, 5)
	var player_moves: Array = scene.runner.events.slice(first_event).filter(
		func(event): return event["type"] == BattleRunner.EventType.MOVE and int(event["caster_slot"]) == BattleRunner.PLAYER_SLOT
	)
	assert_eq(player_moves.size(), 1, "the player's half-turn ran one move")
	if player_moves.size() == 1:
		assert_eq(int(player_moves[0]["move_id"]), int(player.equipped_moves[0]), "the move on the picked orb")
		assert_eq(int(player_moves[0]["target_slot"]), 2, "on the clicked unit")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# A pick that fails addMoveForPlayer's checks plays KrinCombatText with the
# message and leaves the decision open (frame_42/DoAction_11.as:60-125).
func test_a_refused_pick_says_why_in_the_combat_text_banner():
	var scene = _battle_100_in_its_own_viewport("RefusedPick")
	await wait_until(func(): return scene.decision_open, 5)
	scene.units[BattleRunner.PLAYER_SLOT].ability_cooldowns[0] = 2
	_pick_the_first_move_on_the_enemy(scene)

	assert_true(scene.combat_text_banner.is_up(), "the banner is up")
	assert_eq(scene.combat_text_banner.label.text, "This move is not ready yet.")
	assert_true(scene.radial_menu.visible, "the menu stays open")
	assert_true(scene.decision_open, "and so does the decision")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The retreat button is the original's battle Quit button,
# DefineButton2_3356, which shows SYSTEM[25] over SYSTEM[26]
# (frame_1/DoAction.as:92-93) in place of a native tooltip.
func test_the_retreat_button_shows_the_original_quit_tooltip():
	var save = PlayerSave.new_game("QuitTooltipTest", 0)
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	var retreat: Button = scene.get_node("BottomBar/RetreatButton")
	assert_eq(retreat.tooltip_text, "", "no native tooltip")
	retreat.mouse_entered.emit()
	var texts: Array = []
	if GameTooltip.is_showing():
		for section in GameTooltip.sections():
			for label in section.get_child(0).get_children():
				texts.append(label.text)
	assert_eq(texts, ["Quit", "Click here to exit. Warning! All unsaved progress will be lost!"])
	retreat.mouse_exited.emit()
	assert_false(GameTooltip.is_showing(), "leaving the button hides it")

	GameTooltip.hide_tooltip()
	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The pass button covers krinToMove, whose load script sets its idle tooltip
# for the battle's mode once, when the battle loads
# (frame_217/PlaceObject2_2427_484/CLIPACTIONRECORD onClipEvent(load).as). So a
# mode that changes later, as it does when the player dies on Heroic, leaves
# the texts as they are. The test reads them from tooltip_look.json.
func test_the_pass_button_shows_the_idle_tooltip_of_the_mode_the_battle_loaded_in():
	var texts: Dictionary = _pass_texts()
	for mode in [["turn_based", CombatUnit.Difficulty.NORMAL], ["real_time", CombatUnit.Difficulty.HARD]]:
		GameData.current_save = PlayerSave.new_game("PassTooltipTest", 0)
		GameData.current_save.difficulty = mode[1]
		ZoneManager.auto_switch_scenes = false
		ZoneManager.pending_battle = {}
		var scene = add_child_autofree(BattleSceneRes.instantiate())
		scene.animation_speed = 0.0
		scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
		var pass_button: Button = scene.get_node("BottomBar/PassButton")
		scene._turn_based = not scene._turn_based
		pass_button.mouse_entered.emit()
		assert_eq(_shown_tooltip_texts(), [texts["title"], texts[mode[0]]["idle"]], mode[0])
		pass_button.mouse_exited.emit()
		assert_false(GameTooltip.is_showing())
	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# A pick shows the ability's icon over the alert icon, and krinToMove's tooltip
# names the ability and its target (frame_42/DoAction_11.as:105-109). When the
# fight starts, the body says the pick can't be undone, and the player's own
# action hides the icon and puts the idle texts back
# (frame_217/PlaceObject2_3389_480 enterFrame, lines 396-399 and 777-781).
# Veradux acts first here, so the fight text stays up through his action.
func test_a_pick_shows_its_icon_and_text_on_the_pass_button_until_the_players_action():
	var texts: Dictionary = _pass_texts()
	var scene = _battle_100_in_its_own_viewport("PassIcon")
	var icon: TextureRect = scene.get_node("BottomBar/MoveIcon")
	var pass_button: Button = scene.get_node("BottomBar/PassButton")
	assert_false(icon.visible, "no pick, so the alert icon under it shows")
	await wait_until(func(): return scene.decision_open, 5)
	scene.units[3].team_adder = scene.units[1].team_adder - 1
	scene.animation_speed = 2.0

	_pick_the_first_move_on_the_enemy(scene)
	var move: Ability = MoveManagerAuto.moves_by_id[int(scene.units[1].equipped_moves[0])]
	assert_true(icon.visible, "the pick shows its icon")
	assert_not_null(icon.texture, "sanity: the move has an icon")
	# addMoveForPlayer tints krinToMove's disc with the move's element colour
	# (frame_42/DoAction_11.as:112-120).
	var disc: Color = preload("res://test/disc_reader.gd").disc_color(icon.texture, AbilityIcon.key(move.display_name))
	for channel in 3:
		assert_almost_eq(disc[channel], MenuTheme.ELEMENT_COLORS[move.damage_element_type][channel], 0.02, "the disc takes the element colour")
	pass_button.mouse_entered.emit()
	assert_eq(_shown_tooltip_texts(), [move.display_name, texts["picked"] % scene.units[2].player_name])

	var fight_texts: Array = [move.display_name, texts["turn_based"]["action"]]
	assert_true(await wait_until(func(): return _shown_tooltip_texts() == fight_texts, 5), "the fight text shows")
	assert_true(icon.visible, "the icon stays until the player acts")
	assert_true(await wait_until(func(): return not icon.visible, 10), "the player's action hides the icon")
	assert_true(scene.get_node("BottomBar/AlertIcon").visible)
	assert_eq(_shown_tooltip_texts(), [texts["title"], texts["turn_based"]["idle"]])

	GameTooltip.hide_tooltip()
	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# Button 3383 draws a thin ring in its up state and a thick one in its over and
# down states, and krinToMove sits under it. extract_pass_button writes each
# state's art and where it goes, and the up state's rect is the button's own.
func test_the_pass_button_draws_each_states_extracted_art_where_the_swf_puts_it():
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/ui/battle/pass_button.json"))
	var scene = _battle_100_in_its_own_viewport("PassArt")
	var pass_button: Button = scene.get_node("BottomBar/PassButton")
	var up: Rect2 = _json_rect(layout["states"]["up"]["rect"])
	assert_true(_rects_close(pass_button.get_global_rect(), up), "the button covers its up art")
	for pair in [["normal", "up"], ["hover", "over"], ["pressed", "down"]]:
		var style := pass_button.get_theme_stylebox(pair[0]) as StyleBoxTexture
		assert_not_null(style, "%s draws a texture" % pair[0])
		if style == null:
			continue
		var state: Dictionary = layout["states"][pair[1]]
		assert_eq(style.texture, load(state["texture"]), pair[0])
		var drawn := Rect2(
			up.position - Vector2(style.expand_margin_left, style.expand_margin_top),
			up.size + Vector2(style.expand_margin_left + style.expand_margin_right, style.expand_margin_top + style.expand_margin_bottom)
		)
		assert_true(_rects_close(drawn, _json_rect(state["rect"])), "%s art at %s" % [pair[0], drawn])
	var icon: TextureRect = scene.get_node("BottomBar/MoveIcon")
	assert_true(_rects_close(icon.get_global_rect(), _json_rect(layout["icon"])), "the icon at %s" % icon.get_global_rect())
	var bar: Node = scene.get_node("BottomBar")
	assert_true(bar.get_node("AlertIcon").get_index() < icon.get_index() and icon.get_index() < pass_button.get_index(), "the icon draws over the alert icon and under the button")
	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


func _pass_texts() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://dev/converted_json/tooltip_look.json"))["pass_button"]


func _json_rect(entry: Dictionary) -> Rect2:
	return Rect2(entry["x"], entry["y"], entry["w"], entry["h"])


# pass_button.json rounds its rects to 0.01 px.
func _rects_close(a: Rect2, b: Rect2) -> bool:
	return a.position.distance_to(b.position) < 0.01 and a.end.distance_to(b.end) < 0.01


func _shown_tooltip_texts() -> Array:
	var shown: Array = []
	if GameTooltip.is_showing():
		for section in GameTooltip.sections():
			for label in section.get_child(0).get_children():
				shown.append(label.text)
	return shown


# A heal bigger than an sswitch target's life kills it, and the original plays
# the death at that impact (frame_42/DoAction_8.as:208-228). The runner logs a
# killing blow as the MOVE whose result killed, then a DEATH caused by the move,
# and _play_events() plays nothing for that DEATH, leaving the death itself to
# FighterPresenter.show_result().
func test_heal_that_kills_an_sswitch_target_plays_the_death():
	var save = PlayerSave.new_game("RetrogradeKill", 0)
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	var caster: CombatUnit = scene.units[1]
	var target_slot := 2  # battle 100's Prison Guard
	scene.units[target_slot].life_n = 1.0
	scene._refresh_bars()
	var killing_heal: MoveResult = _move_result(MoveResult.Kind.HEAL, MoveResult.Direction.HARM, 37.0)
	killing_heal.life_before = 1.0
	killing_heal.killed = true

	await scene._play_events([
		{"type": BattleRunner.EventType.MOVE, "caster_slot": 1, "target_slot": target_slot,
			"move_id": 4, "move_name": "Heal", "caster_after_dispatch": scene._presenters[1].displayed,
			"result": killing_heal},
		{"type": BattleRunner.EventType.DEATH, "slot": target_slot, "cause": BattleRunner.DeathCause.MOVE},
	])

	var presenter: FighterPresenter = scene._presenters[target_slot]
	assert_eq(presenter.get_node("Doll").current_state(), CharacterVisual.State.DEAD, "the heal killed the target, so its doll plays the death")
	assert_eq(presenter.displayed.life, 0.0, "the bar drops to empty")
	assert_eq(
		scene._combat_log._log_text.text,
		"%s hits Prison Guard with Heal for 37\nPrison Guard falls" % caster.player_name,
		"the log calls the heal a hit, then the fall"
	)

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


func test_decision_timer_ticks_down_while_player_is_deciding():
	var save = PlayerSave.new_game("TimerTest", 0)
	save.difficulty = CombatUnit.Difficulty.HARD
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})

	scene.decision_open = true
	scene._reset_decision_timer()
	assert_eq(scene._decision_timer, 4.0, "resets to 120 frames at the SWF's 30 fps")

	scene._process(1.5)
	assert_almost_eq(scene._decision_timer, 2.5, 0.001)

	scene._process(9999.0)
	assert_eq(scene._decision_timer, 0.0, "clamps at 0, never goes negative")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


func test_decision_timer_does_not_tick_while_the_decision_is_closed():
	var save = PlayerSave.new_game("TimerTest2", 0)
	save.difficulty = CombatUnit.Difficulty.HARD
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})

	scene.decision_open = false
	scene._decision_timer = 2.0
	scene._process(10.0)
	assert_eq(scene._decision_timer, 2.0, "doesn't tick during an AI turn")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


const CLOCK_RING: String = "BottomBar/Clock/Ring"


# -> the name of the clock render the scene shows, such as "friend_030".
func _clock_shows(scene) -> String:
	var texture: Texture2D = (scene.get_node(CLOCK_RING) as TextureRect).texture
	return texture.resource_path.get_file().get_basename() if texture else ""


# On Heroic the conductor adds 1 to BattleTimeNow each frame of the player's
# decision, from the 0 it set when the last half-turn ended (enterFrame, lines
# 143 and 593-596). The two hands light the ring with it
# (DefineSprite_3386/frame_1, PlaceObject2_3385_2 and PlaceObject2_3385_6). A
# Traced run in Flash Player 14 read the ring grey at 0, its top right quarter
# lit at 30 and three quarters lit at 90.
func test_heroic_clock_lights_the_ring_over_the_decision():
	var save = PlayerSave.new_game("HeroicClock", 0)
	save.difficulty = CombatUnit.Difficulty.HARD
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.set_process(false)
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	await wait_until(func(): return scene.decision_open, 5)
	scene._process(0.0)
	assert_eq(_clock_shows(scene), "friend_000", "the window opens on the grey ring")
	scene._process(1.0)
	assert_eq(_clock_shows(scene), "friend_030", "1 second is 30 SWF frames")
	scene._process(2.0)
	assert_eq(_clock_shows(scene), "friend_090")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The conductor puts thingerClock on enemy when the other side's half-turn
# starts, and sets BattleTimeNow to BattleTimeLimit for every frame of it
# (enterFrame, lines 297-310, 597-600 and 750-754). The test runs the battle at
# a speed above 0, because at 0 a half-turn ends inside one frame.
func test_clock_is_whole_on_enemy_during_the_enemy_half_turn():
	var save = PlayerSave.new_game("EnemyClock", 0)
	save.difficulty = CombatUnit.Difficulty.NORMAL
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 4.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	await wait_until(func(): return scene.decision_open, 10)
	await wait_process_frames(1)
	assert_eq(_clock_shows(scene), "friend_120", "the player's half-turn is on friend")
	scene._on_pass_pressed()
	var seen: bool = await wait_until(func(): return _clock_shows(scene) == "enemy_120", 20)
	assert_true(seen, "the enemy's half-turn shows the whole ring on enemy")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# On Heroic the original's conductor adds 1 to BattleTimeNow every frame while
# the player's team decides, and starts the half-turn when it reaches
# BattleTimeLimit whether or not the player picked
# (frame_217/PlaceObject2_3389_480 enterFrame, lines 593-596 and 769-792).
# BattleTimeLimit is 120 (frame_217/DoAction.as:2) and the SWF runs at 30 fps,
# so the window is 4 seconds. The player's slot still holds the pass that every
# dispatch leaves behind (lines 470-473), so running out is a pass.
func test_heroic_decision_passes_the_turn_when_the_timer_runs_out():
	var save = PlayerSave.new_game("HeroicWindow", 0)
	save.difficulty = CombatUnit.Difficulty.HARD
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	# The test steps _process by hand, so the time the engine spends loading the
	# battle never counts against the window.
	scene.set_process(false)
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	await wait_until(func(): return scene.decision_open, 5)
	var turn: int = scene.runner.turn_count
	var first_event: int = scene.runner.events.size()

	scene._process(3.9)
	assert_true(scene.decision_open, "the player can still pick just before 4 seconds")
	scene._process(0.2)
	assert_false(scene.decision_open, "4 seconds without a pick ends the decision")

	await wait_until(func(): return scene.runner.turn_count > turn, 5)
	assert_gt(scene.runner.turn_count, turn, "the player's half-turn ran")
	var player_events: Array = scene.runner.events.slice(first_event).filter(
		func(event): return event["turn"] == turn and int(event.get("caster_slot", 0)) == BattleRunner.PLAYER_SLOT
	)
	assert_eq(player_events.map(func(event): return event["type"]), [BattleRunner.EventType.PASSED, BattleRunner.EventType.BUFF_TICK], "the player passed, and the pass is followed by his Buff tick")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# On Heroic a pick and a pass both set BattleTimeNow to BattleTimeLimit less
# the pick delay, and the fight starts when BattleTimeNow reaches
# BattleTimeLimit (frame_42/DoAction_11.as:98-101, DefineButton2_3383
# on(release), lines 9-12, and frame_217/PlaceObject2_3389_480 enterFrame,
# lines 769-792). InBattle stays false until then, so the pass button still
# queues a pass that replaces the pick. The pass does not touch krinToMove, so
# the pick's icon and its "Click to cancel this ability." text stay up.
func test_a_pass_before_the_fight_starts_on_heroic_replaces_the_pick():
	var texts: Dictionary = _pass_texts()
	var delay: float = _pick_delay()
	var fps: float = BattleScreenClip.fps()
	var delay_start: String = "friend_%03d" % int(BattleRunner.BATTLE_TIME_LIMIT - delay)
	var scene = _heroic_battle_100_with_process_stepped("HeroicCancel")
	await wait_until(func(): return scene.decision_open, 5)
	var icon: TextureRect = scene.get_node("BottomBar/MoveIcon")
	var pass_button: Button = scene.get_node("BottomBar/PassButton")
	var turn: int = scene.runner.turn_count
	var first_event: int = scene.runner.events.size()

	_pick_the_first_move_on_the_enemy(scene)
	var move: Ability = MoveManagerAuto.moves_by_id[int(scene.units[1].equipped_moves[0])]
	assert_true(scene.decision_open, "the pick leaves the decision open")
	scene._process(0.0)
	assert_eq(_clock_shows(scene), delay_start, "the pick moves the clock to the delay's start")
	scene._process((delay - 1.0) / fps)
	assert_true(scene.decision_open, "1 frame of the delay is left")

	_click(scene.get_viewport(), pass_button)
	assert_true(scene.decision_open, "the pass leaves the decision open too")
	scene._process(0.0)
	assert_eq(_clock_shows(scene), delay_start, "the pass moves the clock back to the delay's start")
	assert_true(icon.visible, "the pass leaves the pick's icon up")
	assert_eq(icon.texture, AbilityIcon.for_move(move))
	pass_button.mouse_entered.emit()
	assert_eq(_shown_tooltip_texts(), [move.display_name, texts["picked"] % scene.units[2].player_name], "and the pick's text")
	pass_button.mouse_exited.emit()

	for frame in int(delay) - 1:
		scene._process(1.0 / fps)
	assert_true(scene.decision_open, "the delay runs from the pass, 1 frame short")
	scene._process(1.0 / fps)
	assert_false(scene.decision_open, "the fight starts on the delay's last frame")
	await wait_until(func(): return scene.runner.turn_count > turn, 5)
	var player_events: Array = scene.runner.events.slice(first_event).filter(
		func(event): return event["turn"] == turn and int(event.get("caster_slot", 0)) == BattleRunner.PLAYER_SLOT
	)
	assert_eq(player_events.map(func(event): return event["type"]), [BattleRunner.EventType.PASSED, BattleRunner.EventType.BUFF_TICK], "the player passed")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The target click that opens the menu checks InBattle and not moveChoosen
# (frame_217/DoAction_3.as:18), so on Heroic the player can pick again inside
# the pick delay. krinAddMove files the second pick in the same MoveArrayFINAL box
# as the first (frame_42/DoAction_4.as:28-33), so the second pick replaces the
# first, and it moves the clock back as the first did.
func test_a_second_pick_before_the_fight_starts_on_heroic_replaces_the_first():
	var delay: float = _pick_delay()
	var fps: float = BattleScreenClip.fps()
	var scene = _heroic_battle_100_with_process_stepped("HeroicRepick")
	await wait_until(func(): return scene.decision_open, 5)
	var player: CombatUnit = scene.units[BattleRunner.PLAYER_SLOT]
	var enemy: CombatUnit = scene.units[2]
	var first_id: int = int(player.equipped_moves[0])
	var second: Ability = MoveManagerAuto.moves_by_id.values().filter(func(move):
		return move.id not in [0, first_id] and MoveLegality.refusal(player, move, 1, enemy, BuffManagerAuto.buffs_by_id) == MoveLegality.Refusal.NONE
	)[0]
	if player.equipped_moves.size() < 2:
		player.equipped_moves.resize(2)
	player.equipped_moves[1] = second.id
	var turn: int = scene.runner.turn_count
	var first_event: int = scene.runner.events.size()

	_pick_the_first_move_on_the_enemy(scene)
	scene._process((delay - 1.0) / fps)
	_click(scene.get_viewport(), scene._presenters[2].hit_area)
	_click(scene.get_viewport(), scene.radial_menu.orbs[1])
	assert_true(scene.decision_open, "the second pick leaves the decision open")
	scene._process((delay - 0.5) / fps)
	assert_true(scene.decision_open, "the delay runs from the second pick")
	scene._process(1.0 / fps)
	assert_false(scene.decision_open)
	await wait_until(func(): return scene.runner.turn_count > turn, 5)
	var player_moves: Array = scene.runner.events.slice(first_event).filter(
		func(event): return event["turn"] == turn and event["type"] == BattleRunner.EventType.MOVE and int(event["caster_slot"]) == BattleRunner.PLAYER_SLOT
	)
	assert_eq(player_moves.map(func(event): return event["move_id"]), [second.id], "the player uses the second pick")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# extract_battle_screen reads the pick delay from the pick and the pass.
func _pick_delay() -> float:
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/backgrounds/battle/battle_layout.json"))
	return float(layout["clock"]["pick_delay"])


# Battle 100 on Heroic in a viewport of its own, so clicks reach its units and
# the pass button. The test steps _process by hand, so real frames never run
# out the Heroic decision timer.
func _heroic_battle_100_with_process_stepped(save_name: String) -> Control:
	var save: PlayerSave = PlayerSave.new_game(save_name, 0)
	save.difficulty = CombatUnit.Difficulty.HARD
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}
	var viewport := SubViewport.new()
	viewport.size = Vector2i(800, 575)
	add_child_autofree(viewport)
	var scene = BattleSceneRes.instantiate()
	viewport.add_child(scene)
	scene.animation_speed = 0.0
	scene.set_process(false)
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	return scene


# Easy and Normal set turnBasedKrin (frame_201/DoAction.as:65-79). There the
# conductor holds the clock just under the limit until the player picks (lines
# 639-642), so the decision never runs out and the clock never moves.
func test_normal_decision_waits_for_the_player_with_no_countdown():
	var save = PlayerSave.new_game("NormalWindow", 0)
	save.difficulty = CombatUnit.Difficulty.NORMAL
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	await wait_until(func(): return scene.decision_open, 5)
	var time_left: float = scene._decision_timer

	for second in 10:
		scene._process(1.0)
	assert_true(scene.decision_open, "10 seconds without a pick still waits for the player")
	assert_eq(scene._decision_timer, time_left, "nothing counts down")
	assert_eq(_clock_shows(scene), "friend_120", "and the clock shows the whole ring, which never moves")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The conductor sets turnBasedKrin at the end of any half-turn that finds the
# player's unit dead (lines 200-202) and nothing clears it, so on Heroic the
# clock stops for the rest of the battle.
func test_heroic_countdown_stops_once_the_player_is_dead():
	var save = PlayerSave.new_game("HeroicDeath", 0)
	save.difficulty = CombatUnit.Difficulty.HARD
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	# Real frames must not run the 4 second window out before the test kills the
	# player, so the test steps _process by hand here too.
	scene.set_process(false)
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	await wait_until(func(): return scene.decision_open, 5)
	scene._process(1.0)
	assert_eq(_clock_shows(scene), "friend_030", "the clock runs while the player is alive")

	var player: CombatUnit = scene.units[BattleRunner.PLAYER_SLOT]
	player.life_n = 0.0
	player.active = false
	scene._on_pass_pressed()
	scene._process(1.0)
	var finished: bool = await wait_for_signal(scene.battle_finished, 30)
	assert_true(finished, "the rest of the battle never waits on the dead player")
	assert_true(scene._turn_based, "the clock stays parked for the rest of the battle")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The conductor picks the clock's frame from the player's teamSide alone, so
# after the player dies his Companions' half-turns still show the blue frame
# (onClipEvent(load), lines 9-16, and enterFrame, lines 297-310).
func test_clock_stays_on_the_player_side_frame_after_the_player_dies():
	var save = PlayerSave.new_game("DeadClock", 0)
	save.difficulty = CombatUnit.Difficulty.NORMAL
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.set_process(false)
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	await wait_until(func(): return scene.decision_open, 5)
	var player: CombatUnit = scene.units[BattleRunner.PLAYER_SLOT]
	player.life_n = 0.0
	player.active = false
	scene.runner.team_move_now = player.team_side
	scene._set_clock_side()
	scene._process(0.0)
	assert_eq(_clock_shows(scene), "friend_120", "the player's side keeps the blue frame")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# Battle 600 runs the CHURCH hall under the ROME sky. The sky is a horizon
# strip whose bottom sits on the ground line, and the layout JSON says that
# line is y = 306.0 for ROME - not the 292.0 the old constant used.
func test_sky_is_placed_from_the_layout_json():
	var save = PlayerSave.new_game("SkyRectTest", 0)
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 600, "is_story_progress": true, "is_boss": false, "train_cap": 9})

	assert_almost_eq(scene.sky.position.y + scene.sky.size.y, 306.0, 0.5,
		"sky bottom sits where the SWF puts it")
	assert_almost_eq(scene.sky.size.y, 176.0, 0.5, "sky strip height from the JSON")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The Hall window is the black rect the original draws under the sky, so it has
# to be opaque. The sky art cannot supply that colour: the SWF renders are
# trimmed to their own soft top edge, so five of the nine skies read alpha 0 at
# row 0 centre. Battle 201 runs the SNOW sky, one of the five.
func test_hall_window_is_opaque_black_under_a_sky_whose_top_row_is_transparent():
	var art: Image = load("res://assets/backgrounds/sky/SKY_SNOW.png").get_image()
	assert_eq(art.get_pixel(int(art.get_width() / 2.0), 0).a, 0.0,
		"SNOW's top row centre is transparent, which is what broke the old fill")

	var save = PlayerSave.new_game("HallWindowTest", 0)
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 201, "is_story_progress": true, "is_boss": false, "train_cap": 9})

	assert_eq(scene.hall_window.color, Color.BLACK, "the window is the black the original paints there")
	assert_true(scene.hall_window.is_ancestor_of(scene.sky), "the sky is drawn inside the window")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


func _scene_with_hall(label: String) -> Node:
	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.battle = BattleFight.new()
	scene.battle.id = 600
	scene.battle.zone_background = label.replace("_", " ")
	scene.battle.sky_background = "ROME"
	scene._load_background()
	return scene


# Every hall sits at the rect of its label, in the window's own space, and the
# PNG is that rect at the extractor's zoom. The hall used to stretch over the
# whole canvas, which put the floor 34 to 35 px from where the fighters stand.
func test_each_hall_sits_at_its_layout_rect_and_is_not_stretched_over_the_canvas():
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/backgrounds/battle/battle_layout.json"))
	assert_eq(layout["halls"].size(), 10, "the layout holds ten halls")
	for label: String in layout["halls"]:
		var rect: Dictionary = layout["halls"][label]
		var scene: Node = _scene_with_hall(label)
		var hall: TextureRect = scene.background
		assert_not_null(hall.texture, "%s has art" % label)
		var expected := Rect2(float(rect["x"]), float(rect["y"]), float(rect["w"]), float(rect["h"]))
		assert_almost_eq(hall.get_global_rect().position, expected.position, Vector2(0.01, 0.01), "%s position" % label)
		assert_almost_eq(hall.get_global_rect().size, expected.size, Vector2(0.01, 0.01), "%s size" % label)
		assert_almost_eq(hall.texture.get_size() / 4.0, expected.size, Vector2(0.01, 0.01), "%s is its PNG at zoom 4" % label)
		assert_true(hall.size != Vector2(800, 575), "%s is not stretched over the canvas" % label)


# SLOT_POSITIONS is a typed table. The record holds where each hall label of the
# SWF puts the fighter rig of each slot, and the hall sits at its label's rect,
# so a fighter whose home is that mark stands on the hall's floor.
func test_each_fighter_home_is_where_every_hall_puts_its_rig():
	var record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://test/fixtures/screen_rects.json"))
	var marks: Dictionary = record["fighter_marks"]
	assert_eq(marks.size(), 10, "the record holds ten halls")
	for label: String in marks:
		for slot: int in BattleSceneScript.SLOT_POSITIONS:
			var mark: Array = marks[label][str(slot)]
			assert_almost_eq(BattleSceneScript.SLOT_POSITIONS[slot], Vector2(mark[0], mark[1]), Vector2(0.5, 0.5), "%s slot %d" % [label, slot])


# The Flash run of battle 408 (references/traced_runs/zone4_boss) logged where
# BATTLESCREEN stands and where each player clip stands inside it, so each doll
# origin is the sum of the two. Slot 5 has no fighter in that battle, but its
# clip still stands at its home.
func test_each_fighter_home_is_where_the_flash_run_of_battle_408_put_its_doll():
	var screen := Vector2.INF
	var checked: int = 0
	for line in FileAccess.get_file_as_string("res://references/traced_runs/zone4_boss/dolls_web_flash.txt").split("\n"):
		var f: PackedStringArray = line.split("\t")
		if f[0] == "BS" and f[1] == "stand01":
			screen = Vector2(float(f[2]), float(f[3]))
		elif f[0] == "DOLL" and f[1] == "stand01":
			var slot: int = int(f[2])
			assert_almost_eq(BattleSceneScript.SLOT_POSITIONS[slot], screen + Vector2(float(f[6]), float(f[7])), Vector2(0.05, 0.05), "slot %d" % slot)
			checked += 1
	assert_eq(checked, 6, "every slot has a DOLL line after the BS line")


# The window clips the hall, the sky, the fighters and the Floating numbers, as
# shape 333 (clipDepth 340) clips depths 73 to 340 of the battle frame. The
# window itself does not zoom or shake, because it is not inside the clip.
func test_hall_window_clips_what_the_screen_clip_zooms_and_shakes():
	var scene: Node = _scene_with_hall("CHURCH")
	var window: ColorRect = scene.hall_window
	assert_true(window.clip_contents, "the window clips what it holds")
	for inside: Node in [scene.sky, scene.background, scene.battle_screen_clip, scene.battlefield, scene.floating_numbers]:
		assert_true(window.is_ancestor_of(inside), "%s is inside the window" % inside.name)
	assert_false(scene.battle_screen_clip.is_ancestor_of(window), "the window is not inside the clip")

	var before: Rect2 = window.get_global_rect()
	scene.battle_screen_clip.zoom(Vector2(560, 300), 0)
	for i in 10:
		scene.battle_screen_clip.advance_frame()
	scene.battle_screen_clip.shake()
	for i in 3:
		scene.battle_screen_clip.advance_frame()
	assert_ne(scene.battle_screen_clip.scale, Vector2.ONE, "the clip zoomed")
	assert_eq(window.get_global_rect(), before, "the window stayed where it is")


# The outline draws above the hall, and the panels draw above the outline.
func test_hall_outline_draws_over_the_hall_and_under_the_panels():
	var scene: Node = _scene_with_hall("CHURCH")
	var outline: Node = scene.get_node("HallOutline")
	assert_gt(outline.get_index(), scene.hall_window.get_index(), "the outline is over the hall")
	assert_gt(scene.get_node("TopPanel").get_index(), outline.get_index(), "the top panel is over the outline")
	assert_gt(scene.get_node("BottomBar").get_index(), outline.get_index(), "the bottom bar is over the outline")
	for node_name in ["HallWindow", "HallOutline", "TopPanel"]:
		assert_eq((scene.get_node(node_name) as Control).mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s lets clicks through" % node_name)


# DefineSprite 3312 places "p5" above "p3" (y 12.60 vs y 50.10), matching the
# battlefield where slot 5 is the upper fighter and slot 3 the lower one
# (SLOT_POSITIONS). Battle 100 (resources/battles/100_KBR100.tres) deploys a
# companion into both: players[1].id == -2 fills slot 3 and players[3].id ==
# -1 fills slot 5. A fresh save only has Veradux (party id 1) in the roster,
# so Roald (party id 2) is added here the way update_roster_after_battle would
# once zone 2's story clears, to get a companion into both slots at once.
func test_stance_rows_stack_with_slot_5_on_top():
	var save = PlayerSave.new_game("StanceOrderTest", 0)
	save.party_roster = [0, 1, 2, -1, -1, -1]
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})

	assert_eq(scene.units[3].player_name, "Veradux", "battle 100 deploys Veradux into slot 3")
	assert_eq(scene.units[5].player_name, "Roald", "battle 100 deploys Roald into slot 5")

	var slot3_row: StanceRow = scene.member_row(3)
	var slot5_row: StanceRow = scene.member_row(5)
	assert_eq(slot3_row.name_label.text, "Veradux", "slot 3's row carries Veradux")
	assert_eq(slot5_row.name_label.text, "Roald", "slot 5's row carries Roald")
	assert_lt(slot5_row.global_position.y, slot3_row.global_position.y,
		"slot 5's row sits above slot 3's row, matching the SWF's p5/p3 stack")
	assert_eq([slot5_row.buttons[0].visible, slot3_row.buttons[0].visible], [true, true], "each shows its five buttons")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


func _two_member_rows_of(scene: Node) -> Array:
	return [scene.member_row(5), scene.member_row(3)]


# A row has a place of its own. With a Companion in slot 3 alone, that Companion's
# row is the lower one, and slot 5's upper row shows the inactive text, which is
# MENU[52]. (references/sonny2_swf_inbattle_one_companion_inactive_row.png shows
# the original this way.) Battle 100 deploys Roald into slot 5 and Veradux into slot
# 3 when both are in the roster, and Veradux alone when only he is.
func test_one_companion_in_slot_3_keeps_the_lower_row_and_slot_5_shows_inactive():
	var save = PlayerSave.new_game("OneCompanionRow", 0)
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})

	assert_eq(scene.units[3].player_name, "Veradux", "Veradux is in slot 3")
	assert_null(scene.units.get(5), "and slot 5 is empty")
	var upper: StanceRow = scene.member_row(5)
	var lower: StanceRow = scene.member_row(3)
	assert_lt(upper.global_position.y, lower.global_position.y, "slot 3's row is the lower one")
	assert_eq(lower.name_label.text, "Veradux")
	assert_true(lower.buttons[0].visible, "it shows its five buttons")
	assert_false(upper.buttons[0].visible, "the upper row shows none")
	assert_true(upper.inactive_label.visible, "it shows the inactive text instead")
	assert_eq(upper.inactive_label.text, Strings.menu(int(JSON.parse_string(FileAccess.get_file_as_string("res://assets/ui/battle/member_rows.json"))["inactive"]["menu_index"])), "which is the text of MENU[52]")
	assert_true(upper.visible, "and the row itself shows")
	assert_false(lower.inactive_label.visible)

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# A Companion who dies has active false, so the conductor shows its row's `inactive`
# frame at the next Decision, and not before.
func test_a_companions_row_flips_to_inactive_at_the_next_decision():
	var save = PlayerSave.new_game("RowFlip", 0)
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	await wait_until(func(): return scene.decision_open, 5)
	var row: StanceRow = scene.member_row(3)
	assert_true(row.buttons[0].visible, "the Decision opens with Veradux's row active")

	scene.units[3].active = false
	assert_true(row.buttons[0].visible, "his death changes nothing yet")
	scene._on_pass_pressed()
	await wait_until(func(): return scene.decision_open or scene._finished, 5)
	assert_false(scene._finished, "the battle goes on to a next Decision")
	assert_false(row.buttons[0].visible, "the next Decision flips it")
	assert_true(row.inactive_label.visible)

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


func test_a_companion_who_dies_after_sonny_gets_an_inactive_row():
	var save = PlayerSave.new_game("RowFlipAfterSonny", 0)
	save.party_roster = [0, 1, 2, -1, -1, -1]
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	await wait_until(func(): return scene.decision_open, 5)
	var row: StanceRow = scene.member_row(3)
	assert_true(row.buttons[0].visible, "the Decision opens with Veradux's row active")

	scene.units[2].base_life = 20000.0
	scene.units[2].start_at_full()
	scene.units[BattleRunner.PLAYER_SLOT].active = false
	scene.units[3].active = false
	var first_half_turn: int = scene.runner.turn_count
	scene._on_pass_pressed()
	await wait_until(func(): return scene.runner.is_over(), 10)
	assert_gt(scene.runner.turn_count, first_half_turn + 2, "Roald's half-turns came without Sonny")
	assert_false(row.buttons[0].visible, "Veradux's buttons are gone")
	assert_true(row.inactive_label.visible)

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The container shows during the player's half-turn and hides during the enemy's
# (frame_217/PlaceObject2_3389_480 enterFrame, lines 696 to 757).
func test_the_member_rows_hide_during_the_enemy_half_turn():
	var save = PlayerSave.new_game("RowsHide", 0)
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	await wait_until(func(): return scene.decision_open, 5)
	assert_true(scene.stance_host.visible, "the player's half-turn shows them")
	var seen: Array = []
	scene.stance_host.visibility_changed.connect(func(): seen.append(scene.stance_host.visible))
	scene._on_pass_pressed()
	await wait_until(func(): return scene.decision_open or scene._finished, 5)
	assert_eq(seen.slice(0, 2), [false, true], "the enemy's half-turn hid them, and the next Decision showed them")
	assert_false(scene._finished, "the battle goes on to a next Decision")
	assert_true(scene.stance_host.visible, "and the next Decision shows them again")
	scene._show_member_rows_for(2)
	assert_false(scene.stance_host.visible, "a half-turn of the other team hides them")
	scene._show_member_rows_for(1)
	assert_true(scene.stance_host.visible, "and one of the player's team shows them")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# Battle 508 places unit template 71, whose name is Felicity, on the player's
# team in slot 3, while the save's companion Felicity (party id 3) hasn't joined.
# The port used to give that guest the companion's stance row by matching the
# name.
func test_a_guest_with_a_companions_name_gets_no_stance_row():
	var save = PlayerSave.new_game("GuestRowTest", 0)
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 508, "is_story_progress": true, "is_boss": false, "train_cap": 9})

	assert_eq(scene.units[3].player_name, "Felicity", "battle 508 fields Felicity in slot 3")
	# What the original shows for a Guest in slot 3 or 5 is not known (spec/67-battle-hud.md,
	# open question 1), so the row stays hidden.
	assert_false(scene.member_row(3).visible, "the guest gets no stance row")
	assert_true(scene._stance_rows.is_empty(), "and nothing keeps a row for the guest")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The original hides the member bar in battle 2 (DefineSprite_3317/frame_1/
# PlaceObject2_3312_7 onClipEvent(load), lines 5-8), where Louis the Blind
# fights in slot 5 as a Guest. The port gives a row to a Companion only, so a
# Guest gets none (DECODED_ALGORITHMS.md has why). The next test covers a
# Companion in battle 2.
func test_battle_2_shows_no_stance_rows():
	var save = PlayerSave.new_game("TutorialRows", 0)
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 2, "is_story_progress": false, "is_boss": false, "train_cap": BattleSetup.DEFAULT_TRAIN_CAP})

	assert_eq(scene.units[5].player_name, "Louis the Blind", "battle 2 fields Louis the Blind in slot 5")
	assert_eq(scene.units[5].origin, CombatUnit.Origin.GUEST, "as a Guest")
	assert_false(scene.member_row(5).visible, "and the Guest's row is hidden")
	await wait_until(func(): return scene.decision_open, 5)
	assert_false(scene.stance_host.visible, "as is the container, through the player's half-turn")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The original hides the member bar in battle 2 whoever fights there
# (DefineSprite_3317/frame_1/PlaceObject2_3312_7 onClipEvent(load), lines 5-8),
# so the port has a rule for it and does not lean on battle 2 fielding no
# Companion. Battle 2's data deploys none, so the test puts the deployed-companion
# marker into slot 3 of the loaded battle, which fields a fresh save's Veradux
# there. after_each puts the data back.
func test_battle_2_shows_no_stance_rows_even_with_a_companion_deployed():
	var save = PlayerSave.new_game("TutorialCompanionRows", 0)
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}
	var tutorial: BattleFight = BattleSetup.load_battle(ZoneProgression.TUTORIAL_BATTLE_ID)
	_tutorial_players_to_restore = tutorial.players.duplicate(true)
	tutorial.players[1] = {"id": -2.0}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": ZoneProgression.TUTORIAL_BATTLE_ID, "is_story_progress": false, "is_boss": false, "train_cap": BattleSetup.DEFAULT_TRAIN_CAP})

	assert_eq(scene.units[3].origin, CombatUnit.Origin.COMPANION, "battle 2 fields a Companion in slot 3")
	await wait_until(func(): return scene.decision_open, 5)
	assert_false(scene.stance_host.visible, "and the container stays hidden through the player's half-turn")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


func test_a_deployed_companion_gets_the_row_the_guest_does_not():
	var save = PlayerSave.new_game("CompanionRowTest", 0)
	save.party_roster = [0, 1, 2, 3, -1, -1]
	save.party_deployed = [3, 1]
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})

	var row: StanceRow = scene._stance_rows[3]
	assert_eq(row.name_label.text, "Felicity", "party id 3's row carries the name Felicity")
	row.buttons[Party.AggressionStance.RELENTLESS].pressed.emit()
	assert_eq(scene.units[3].aggression, 90.0, "the press puts slot 3's Felicity on Relentless")
	assert_eq(scene.units[5].aggression, 50.0, "and leaves slot 5's Veradux on Tactical")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The original builds each companion fresh at the start of every battle on
# Tactical, with agMode 2 (frame_42/DoAction_14.as:208-213). Its stance button
# writes only that battle's unit (DefineButton2_3289 on(press), lines 9-14),
# and the stance row highlights that unit's agMode (setAG, lines 12-14 of both
# copies in DefineSprite 3312). So a pick retunes the companion at once and is
# gone by the next battle. The expected numbers are columns 3 (Aggressive) and
# 2 (Tactical) of agModeAr1 to agModeAr5 (frame_42/DoAction_12.as:2-6), and
# party id 1 is Veradux.
func test_a_stance_pick_does_not_carry_into_the_next_battle():
	var save = PlayerSave.new_game("StanceResetTest", 0)
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}
	var info := {"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9}

	var first = add_child_autofree(BattleSceneRes.instantiate())
	first.animation_speed = 0.0
	first.start_battle(info)
	var veradux: CombatUnit = first.units[3]
	assert_eq(veradux.player_name, "Veradux", "battle 100 deploys Veradux into slot 3")
	var row: StanceRow = first._stance_rows[1]
	row.buttons[Party.AggressionStance.AGGRESSIVE].pressed.emit()
	assert_eq(
		[veradux.aggression, veradux.life_boundary_1, veradux.life_boundary_2,
			veradux.focus_aggression, veradux.focus_regen_limit],
		[70.0, 40.0, 15.0, 15.0, 5.0], "the press puts Veradux on Aggressive at once")
	assert_true(row.buttons[Party.AggressionStance.AGGRESSIVE].get_node("SelectedCover").visible, "the row highlights Aggressive")

	var second = add_child_autofree(BattleSceneRes.instantiate())
	second.animation_speed = 0.0
	second.start_battle(info)
	veradux = second.units[3]
	assert_eq(
		[veradux.aggression, veradux.life_boundary_1, veradux.life_boundary_2,
			veradux.focus_aggression, veradux.focus_regen_limit],
		[50.0, 75.0, 35.0, 70.0, 30.0], "Veradux starts the next battle on Tactical")
	row = second._stance_rows[1]
	assert_true(row.buttons[Party.AggressionStance.TACTICAL].get_node("SelectedCover").visible, "the next battle's row highlights Tactical")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# Battle 600 is one of the five zone-6 fights the original runs in the CHURCH
# hall under the ROME sky (Krin.ZoneBG and Krin.SkyBG are separate fields, and
# 16 of the 99 battles set them to different labels). Deriving the sky from the
# hall name would load SKY_CHURCH here.
func test_sky_comes_from_sky_background_not_the_hall_name():
	var battle: BattleFight = load("res://resources/battles/600_KBR600.tres")
	assert_eq(battle.zone_background, "CHURCH", "fixture still has the mismatched pair")
	assert_eq(battle.sky_background, "ROME")

	var save = PlayerSave.new_game("SkyTest", 0)
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 600, "is_story_progress": true, "is_boss": false, "train_cap": 9})

	assert_eq(
		scene.background.texture.resource_path,
		"res://assets/backgrounds/battle/CHURCH.png",
		"hall comes from zone_background"
	)
	assert_eq(
		scene.sky.texture.resource_path,
		"res://assets/backgrounds/sky/SKY_ROME.png",
		"sky comes from sky_background, not from the hall"
	)

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The bar is the shared bottom_bar.tscn, whose art is one frame for each of the
# three panels.
func test_bottom_bar_is_the_shared_scene_with_one_frame_per_panel():
	var scene = add_child_autofree(BattleSceneRes.instantiate())
	var bar: TextureRect = scene.get_node("BottomBar/Bar")
	assert_eq(bar.scene_file_path, "res://scenes/ui/bottom_bar.tscn", "the bar is the shared scene")
	assert_eq(bar.texture.resource_path, "res://assets/ui/battle/bottom_bar.png", "it draws the extracted bar")


# The Log button and the combat log sit on the bar's right panel, which the
# original leaves empty, and the button still opens and closes the log.
func test_log_button_toggles_the_combat_log_over_the_right_panel():
	var scene = add_child_autofree(BattleSceneRes.instantiate())
	await wait_process_frames(2)
	var panel: Control = scene.get_node("BottomBar/RightPanel")
	var log_panel: CombatLogPanel = scene.get_node("BottomBar/RightPanel/CombatLogPanel")
	var button: Button = scene.get_node("BottomBar/RightPanel/LogToggleButton")
	assert_false(log_panel.visible, "the log starts closed")
	button.pressed.emit()
	await wait_process_frames(2)
	assert_true(log_panel.visible, "the button opens the log")
	assert_eq(log_panel.get_global_rect(), panel.get_global_rect(), "the log fills the right panel")
	assert_true(panel.get_global_rect().encloses(button.get_global_rect()), "the button is on the right panel")
	button.pressed.emit()
	assert_false(log_panel.visible, "the button closes it again")


# FighterPresenter's own tests cover the ring. This is the scene's half of it:
# the mouse reaches a fighter through its hit button, and the ring only comes up
# while a Decision is open. The level label comes and goes with the ring, and
# reading it means the test doesn't have to wait out a fade.
func test_hovering_a_fighter_shows_its_ring_only_during_a_decision():
	GameData.current_save = PlayerSave.new_game("RingGate", 0)
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	var presenter: FighterPresenter = scene._presenters[2]  # battle 100's Prison Guard
	var levels_shown: Callable = func() -> int:
		return presenter.get_node("Overlay").get_children().filter(func(child):
			return child is Label and child.text.begins_with("Lvl.") and not child.is_queued_for_deletion()
		).size()

	scene.decision_open = false
	presenter.hit_area.mouse_entered.emit()
	assert_eq(levels_shown.call(), 0, "nothing shows outside a Decision")

	scene.decision_open = true
	presenter.hit_area.mouse_entered.emit()
	assert_eq(levels_shown.call(), 1, "it shows during one")
	presenter.hit_area.mouse_exited.emit()
	assert_eq(levels_shown.call(), 0, "leaving during the Decision takes it away")

	presenter.hit_area.mouse_entered.emit()
	assert_eq(levels_shown.call(), 1, "sanity: it is back up")
	scene.decision_open = false
	presenter.hit_area.mouse_exited.emit()
	assert_eq(levels_shown.call(), 0, "and leaving takes it away after the Decision has closed too")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


func test_the_ring_of_a_fighter_under_a_resting_mouse_follows_the_decision():
	var scene = _battle_100("RingUnderRestingMouse")
	var presenter: FighterPresenter = scene._presenters[2]
	var levels_shown: Callable = func() -> int:
		return presenter.get_node("Overlay").get_children().filter(func(child):
			return child is Label and child.text.begins_with("Lvl.") and not child.is_queued_for_deletion()
		).size()

	scene.decision_open = false
	presenter.hit_area.mouse_entered.emit()
	scene.decision_open = true
	assert_eq(levels_shown.call(), 1, "the Decision opens under the mouse")
	scene.decision_open = false
	assert_eq(levels_shown.call(), 0, "the Decision closes under the mouse")
	presenter.hit_area.mouse_exited.emit()
	scene.decision_open = true
	assert_eq(levels_shown.call(), 0, "the mouse has left before the next Decision")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


func test_space_and_enter_after_a_click_on_pass_do_not_pass_again():
	var scene = _battle_100_in_its_own_viewport("PassKeepsNoFocus")
	var viewport: Viewport = scene.get_viewport()
	await wait_until(func(): return scene.decision_open, 5)
	var first_decision: int = scene.runner.turn_count
	_click(viewport, scene.get_node("BottomBar/PassButton"))
	await wait_until(func(): return scene.decision_open and scene.runner.turn_count > first_decision, 5)
	assert_gt(scene.runner.turn_count, first_decision, "the click passed the first Decision")

	_press(viewport, KEY_SPACE)
	assert_true(scene.decision_open, "Space leaves the next Decision open")
	_press(viewport, KEY_ENTER)
	assert_true(scene.decision_open, "Enter leaves the next Decision open")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


func test_no_battle_button_takes_the_keyboard_focus():
	var scene = _battle_100("ButtonsWithoutFocus")
	var focusable: Array = scene.find_children("*", "BaseButton", true, false).filter(
		func(button): return button.focus_mode != Control.FOCUS_NONE
	).map(func(button): return String(scene.get_path_to(button)))
	assert_eq(focusable, [])

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# A MOVE event the way the runner logs one, for a move whose costs left its
# caster as the screen already shows it.
func _move_event(scene, caster_slot: int, target_slot: int, move_id: int, result: MoveResult) -> Dictionary:
	return {
		"type": BattleRunner.EventType.MOVE, "caster_slot": caster_slot, "target_slot": target_slot,
		"move_id": move_id, "move_name": MoveManagerAuto.get_move(move_id).display_name,
		"caster_after_dispatch": scene._presenters[caster_slot].displayed, "result": result,
	}


# Returns the status bar that a presenter writes to.
func _status_bar_of(presenter: FighterPresenter) -> StatusBar:
	return presenter.status_bar()


func _buff_icons(presenter: FighterPresenter) -> Array:
	return _status_bar_of(presenter).buff_row.get_children().filter(func(icon): return not icon.is_queued_for_deletion())


# The runner resolves the whole half-turn before the replay, so when the first
# event plays, every unit already holds its Focus, buffs and stun from later in
# the half-turn. An impact on someone else and every other event leave a
# fighter as the screen last showed it.
func test_an_impact_and_each_event_leave_a_bystander_as_it_was():
	GameData.current_save = PlayerSave.new_game("AllSlotsHeldBack", 0)
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	var bystander: CombatUnit = scene.units[BattleRunner.PLAYER_SLOT]
	var presenter: FighterPresenter = scene._presenters[BattleRunner.PLAYER_SLOT]
	var bar: StatusBar = scene.top_status_bar.bar_for_slot(BattleRunner.PLAYER_SLOT)
	var doll: CharacterVisual = presenter.get_node("Doll")
	var focus_shown: float = bar.focus
	bystander.focus_n = 1.0
	bystander.apply_buff(BuffManagerAuto.get_buff_by_name("SHATTERBOLT"), 1, scene.units[2])
	bystander.apply_changes()

	scene._show_move_result(_move_event(scene, 2, 3, 1, _move_result(MoveResult.Kind.MISS, MoveResult.Direction.NONE, 0.0)), 3)
	assert_eq(bar.focus, focus_shown, "an impact on someone else leaves this fighter's Focus")
	assert_eq(_buff_icons(presenter).size(), 0, "and its buff icons")
	assert_ne(doll.current_state(), CharacterVisual.State.STUN, "and its pose")

	await scene._play_events([{"type": BattleRunner.EventType.DISPEL, "caster_slot": 2, "target_slot": 3, "removed": []}])
	assert_eq(bar.focus, focus_shown, "so does any other event")
	assert_eq(_buff_icons(presenter).size(), 0, "with its buff icons")
	assert_ne(doll.current_state(), CharacterVisual.State.STUN, "and its pose")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# Found on battle 100: after only the guard's first hit had played, Veradux
# already showed the SHATTERBOLT icon and stood in his stun, because the runner
# lands the bolt before the replay starts. The icon and the stun wait for the
# bolt's own result, where the original's applyChangesKrin draws them (the
# conductor, line 103).
func test_a_buff_landed_late_in_a_half_turn_shows_its_icon_only_once_its_result_plays():
	GameData.current_save = PlayerSave.new_game("LateBuff", 0)
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	var veradux: CombatUnit = scene.units[3]
	var presenter: FighterPresenter = scene._presenters[3]
	var doll: CharacterVisual = presenter.get_node("Doll")
	var first_hit: MoveResult = _move_result(MoveResult.Kind.DAMAGE, MoveResult.Direction.HARM, 10.0)
	first_hit.target_after = UnitSnapshot.of(scene.units[BattleRunner.PLAYER_SLOT])
	first_hit.target_after.life -= 10.0
	veradux.apply_buff(BuffManagerAuto.get_buff_by_name("SHATTERBOLT"), 1, scene.units[2])
	veradux.apply_changes()
	var bolt: MoveResult = _move_result(MoveResult.Kind.STATUS_ONLY, MoveResult.Direction.NONE, 0.0)
	bolt.buff_applied = "SHATTERBOLT"
	bolt.target_after = UnitSnapshot.of(veradux)

	await scene._play_events([_move_event(scene, 2, BattleRunner.PLAYER_SLOT, 1, first_hit)])
	assert_eq(_buff_icons(presenter).size(), 0, "after the guard's first hit Veradux shows no icon")
	assert_ne(doll.current_state(), CharacterVisual.State.STUN, "and no stun")

	await scene._play_events([_move_event(scene, 2, 3, 521, bolt)])
	assert_eq(_buff_icons(presenter).size(), 1, "the bolt's result shows its icon")
	assert_eq(doll.current_state(), CharacterVisual.State.STUN, "and starts the stun")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The runner resolves the whole half-turn before the replay, so a caster's Focus
# is already down by its move's cost when the replay starts. The original pays
# and redraws the caster's bars as its move dispatches (the conductor, lines
# 357-359), so the cost shows when that move's event starts, and the result
# waits for the blow.
func test_a_focus_cost_shows_on_the_casters_bar_when_its_move_starts():
	GameData.current_save = PlayerSave.new_game("CostAtDispatch", 0)
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	var caster: CombatUnit = scene.units[BattleRunner.PLAYER_SLOT]
	var focus_bar: StatusBar = scene.top_status_bar.bar_for_slot(BattleRunner.PLAYER_SLOT)
	var target_bar: StatusBar = scene.top_status_bar.bar_for_slot(2)
	var focus_shown: float = focus_bar.focus
	var life_shown: float = target_bar.life
	var dispatched: UnitSnapshot = UnitSnapshot.of(caster)
	dispatched.focus = focus_shown - 20.0
	caster.focus_n = focus_shown - 35.0

	await scene._play_events([{"type": BattleRunner.EventType.DISPEL, "caster_slot": 3, "target_slot": 2, "removed": []}])
	assert_eq(focus_bar.focus, focus_shown, "an earlier event leaves the caster's Focus where it was")

	var move: Ability = MoveManagerAuto.get_move(1)  # Leading Strike, a Melee move
	var hit: MoveResult = _move_result(MoveResult.Kind.DAMAGE, MoveResult.Direction.HARM, 10.0)
	hit.target_after = UnitSnapshot.of(scene.units[2])
	hit.target_after.life -= 10.0
	var event: Dictionary = _move_event(scene, BattleRunner.PLAYER_SLOT, 2, move.id, hit)
	event["caster_after_dispatch"] = dispatched
	scene.animation_speed = 1.0
	scene._play_move_event(event)  # not awaited, because this swing never ends
	assert_eq(focus_bar.focus, focus_shown - 20.0, "the move's start shows the Focus its cost left")
	assert_eq(target_bar.life, life_shown, "while the hit waits for the blow")

	scene.animation_speed = 0.0
	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# A stun that a later hit lands is already on its target when the replay
# starts, but the doll takes it at the hit that lands it, the way the original's
# applyChangesKrin does after that strike, and keeps it once the hit's flinch
# has played.
func test_a_stun_starts_at_the_hit_that_lands_it_and_outlasts_its_flinch():
	GameData.current_save = PlayerSave.new_game("StunAtItsHit", 0)
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	var doll: CharacterVisual = scene._presenters[2].get_node("Doll")
	scene.units[2].stun = 1.0

	await scene._play_events([{"type": BattleRunner.EventType.DISPEL, "caster_slot": 1, "target_slot": 3, "removed": []}])
	assert_ne(doll.current_state(), CharacterVisual.State.STUN, "an earlier event doesn't start the stun")

	var stunning_hit: MoveResult = _move_result(MoveResult.Kind.DAMAGE, MoveResult.Direction.HARM, 10.0)
	stunning_hit.target_after = UnitSnapshot.of(scene.units[2])
	scene._show_move_result({"type": BattleRunner.EventType.MOVE, "caster_slot": 1, "target_slot": 2, "move_id": 434, "result": stunning_hit}, 2)
	for frame in 60:
		doll._process(1.0 / 30.0)
	assert_eq(doll.current_state(), CharacterVisual.State.STUN, "the hit that lands it leaves the doll stunned")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# battle.log is the debug record of every event. It is written with
# JSON.stringify, which prints an object as its id and an enum as its number.
func test_battle_log_names_a_results_fields_and_a_failed_moves_cost():
	var scene = autofree(BattleSceneRes.instantiate())
	var hit: MoveResult = _move_result(MoveResult.Kind.DAMAGE, MoveResult.Direction.HARM, 12.0)
	hit.target_after.life = 88.0
	var dispatched := UnitSnapshot.new()
	dispatched.focus = 30.0
	var move_line: Dictionary = JSON.parse_string(scene._event_log_text(
		{"type": BattleRunner.EventType.MOVE, "caster_after_dispatch": dispatched, "result": hit}
	))
	var failed_line: Dictionary = JSON.parse_string(scene._event_log_text(
		{"type": BattleRunner.EventType.MOVE_FAILED, "caster_slot": 1, "reason": BattleRunner.FailReason.HEALTH}
	))
	assert_eq(
		[move_line["result"]["kind"], move_line["result"]["direction"], move_line["result"]["amount"]],
		["DAMAGE", "HARM", 12.0],
		"a result's fields, with its enums by name"
	)
	assert_eq(move_line["result"]["target_after"]["life"], 88.0, "the target it left")
	assert_eq(move_line["caster_after_dispatch"]["focus"], 30.0, "and the caster its costs left")
	assert_eq(failed_line["reason"], "HEALTH", "and a failed move's cost by name")


# battle.log writes a Buff tick's fields the same way, with its direction and
# element by name.
func test_battle_log_names_a_buff_ticks_fields():
	var scene = autofree(BattleSceneRes.instantiate())
	var tick := BuffTick.new()
	tick.direction = MoveResult.Direction.HARM
	tick.amount = 12.0
	tick.element = CombatUnit.Element.POISON
	tick.element_dealt_damage = true
	tick.after.life = 88.0

	var line: Dictionary = JSON.parse_string(scene._event_log_text({"type": BattleRunner.EventType.BUFF_TICK, "caster_slot": 3, "tick": tick}))

	if not line["tick"] is Dictionary:
		fail_test("the tick is written as %s, not as its fields" % line["tick"])
		return
	assert_eq(
		[line["tick"]["direction"], line["tick"]["amount"], line["tick"]["element"], line["tick"]["element_dealt_damage"]],
		["HARM", 12.0, "Poison", true],
		"what the tick did"
	)
	assert_eq(line["tick"]["after"]["life"], 88.0, "and the unit it left")


# ADR 0001 has the combat log write a line for each Buff tick that did something,
# worded by what it did to the unit, and none for a tick that did nothing, which
# draws nothing on the screen either.
func test_the_combat_log_has_a_line_for_a_buff_tick_that_did_something_and_none_for_one_that_did_nothing():
	var scene = _battle_100("TickLog")
	var unit_name: String = scene.units[3].player_name
	var poison: Dictionary = _tick_event(scene, 3, MoveResult.Direction.HARM, 12.0)
	poison["tick"].element = CombatUnit.Element.POISON
	poison["tick"].element_dealt_damage = true
	# No element dealt the damage of this tick, so its line names none. That is the
	# tick of a unit that sswitch hurts through its healing.
	var no_element: Dictionary = _tick_event(scene, 3, MoveResult.Direction.HARM, 300.0)
	var cases: Array = [
		[poison, "%s takes 12 Poison damage from buffs" % unit_name],
		[no_element, "%s takes 300 damage from buffs" % unit_name],
		[_tick_event(scene, 3, MoveResult.Direction.HEAL, 30.0), "%s regains 30 life from buffs" % unit_name],
		[_soaked_tick_event(scene, 3), "%s's shield soaks the damage from buffs" % unit_name],
		[_tick_event(scene, 3, MoveResult.Direction.NONE, 0.0), ""],
	]

	var lines: Array = []
	for case in cases:
		var before: String = scene._combat_log._log_text.text
		await scene._play_events([case[0]])
		lines.append(scene._combat_log._log_text.text.trim_prefix(before).strip_edges())

	assert_eq(lines, cases.map(func(case): return case[1]), "a line for each tick that did something, and none for the one that did nothing")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The original draws a Floating number for any total above 0, and its digit loop
# drops the fraction, so a total between 0 and 1 draws a number with no digits
# (frame_42/DoAction_7.as:8 and 27-61). The log has no digits to show there, so it
# writes no line (ADR 0001).
func test_the_combat_log_has_no_line_for_a_buff_tick_with_a_total_under_1():
	var scene = _battle_100("TickUnderOne")
	var before: String = scene._combat_log._log_text.text

	await scene._play_events([
		_tick_event(scene, 3, MoveResult.Direction.HARM, 0.4),
		_tick_event(scene, 3, MoveResult.Direction.HEAL, 0.4),
	])

	assert_eq(scene._combat_log._log_text.text, before, "a harmful total and a healing total under 1 add no line")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


func _floating_numbers(scene) -> Array[FloatingNumber]:
	return scene.floating_numbers.numbers()


# A stun or a failed move draws no Floating number. The original only tells the
# player about their own, in the Combat text banner. A dispel draws nothing
# either (the conductor, lines 22-53).
func test_the_replay_draws_no_floating_number_for_a_stun_a_failed_move_or_a_dispel():
	GameData.current_save = PlayerSave.new_game("StatusFloats", 0)
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	await scene._play_events([
		{"type": BattleRunner.EventType.STUNNED, "caster_slot": 1},
		{"type": BattleRunner.EventType.MOVE_FAILED, "caster_slot": 3, "reason": BattleRunner.FailReason.FOCUS},
		{"type": BattleRunner.EventType.DISPEL, "caster_slot": 1, "target_slot": 2, "removed": []},
	])
	assert_eq(_floating_numbers(scene), [])

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# Battle 100 in a viewport of its own, because GUT's window sits above
# everything in the root viewport and would take the clicks. `extra` goes into
# the pick as well.
func _battle_100_in_its_own_viewport(save_name: String, extra: Dictionary = {}) -> Control:
	GameData.current_save = PlayerSave.new_game(save_name, 0)
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}
	var viewport := SubViewport.new()
	viewport.size = Vector2i(800, 575)
	add_child_autofree(viewport)
	var scene = BattleSceneRes.instantiate()
	viewport.add_child(scene)
	scene.animation_speed = 0.0
	var pick: Dictionary = {"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9}
	pick.merge(extra)
	scene.start_battle(pick)
	return scene


# Picks the move on the first orb against the enemy in slot 2, the way the
# player does: a click on the enemy, then a click on the orb.
func _pick_the_first_move_on_the_enemy(scene: Control) -> void:
	_click(scene.get_viewport(), scene._presenters[2].hit_area)
	_click(scene.get_viewport(), scene.radial_menu.orbs[0])


# The conductor tells the player their move failed only when the caster is
# the player (frame_217/PlaceObject2_3389_480 enterFrame, lines 536-543).
func test_a_stunned_player_is_told_in_the_combat_text_banner():
	var scene = _battle_100_in_its_own_viewport("StunnedPlayer")
	await wait_until(func(): return scene.decision_open, 5)
	scene.units[BattleRunner.PLAYER_SLOT].stun = 1.0
	_pick_the_first_move_on_the_enemy(scene)
	await wait_until(func(): return scene.combat_text_banner.is_up(), 5)

	assert_true(scene.combat_text_banner.is_up(), "the banner is up")
	assert_eq(
		scene.combat_text_banner.label.text,
		"You failed to use your ability because you are stunned this round."
	)

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


func test_a_stunned_enemy_leaves_the_combat_text_banner_down():
	var scene = _battle_100_in_its_own_viewport("StunnedEnemy")
	await wait_until(func(): return scene.decision_open, 5)
	scene.units[2].stun = 1.0
	var first_event: int = scene.runner.events.size()
	_click(scene.get_viewport(), scene.get_node("BottomBar/PassButton"))
	await wait_until(func(): return scene.decision_open, 5)

	var enemy_stuns: Array = scene.runner.events.slice(first_event).filter(
		func(event): return event["type"] == BattleRunner.EventType.STUNNED and int(event["caster_slot"]) == 2
	)
	assert_eq(enemy_stuns.size(), 1, "sanity: the enemy's move met its stun")
	assert_false(scene.combat_text_banner.is_up(), "the banner stays down")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


func _battle_100(save_name: String) -> Control:
	GameData.current_save = PlayerSave.new_game(save_name, 0)
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}
	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	return scene


# The conductor writes the Focus message when the player's move fails for its
# cost as it dispatches, and then the Health one if life is short too
# (frame_217/PlaceObject2_3389_480 enterFrame, lines 477-488). The runner
# already names Health when both are short.
func test_a_players_move_that_fails_for_its_cost_names_the_cost_in_the_banner():
	var scene = _battle_100("FailedPlayerMove")
	var banner: CombatTextBanner = scene.combat_text_banner

	await scene._play_events([
		{"type": BattleRunner.EventType.MOVE_FAILED, "caster_slot": 1, "reason": BattleRunner.FailReason.FOCUS},
	])
	assert_eq(banner.label.text, "You failed to use your ability because you don't have enough Focus.")
	await scene._play_events([
		{"type": BattleRunner.EventType.MOVE_FAILED, "caster_slot": 1, "reason": BattleRunner.FailReason.HEALTH},
	])
	assert_eq(banner.label.text, "You failed to use your ability because you don't have enough Health.")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


func test_an_enemys_or_companions_failed_move_leaves_the_banner_down():
	var scene = _battle_100("FailedOtherMoves")
	assert_eq(scene.units[3].origin, CombatUnit.Origin.COMPANION, "sanity: slot 3 holds a Companion")

	await scene._play_events([
		{"type": BattleRunner.EventType.MOVE_FAILED, "caster_slot": 2, "reason": BattleRunner.FailReason.FOCUS},
		{"type": BattleRunner.EventType.MOVE_FAILED, "caster_slot": 3, "reason": BattleRunner.FailReason.HEALTH},
	])
	assert_false(scene.combat_text_banner.is_up(), "the banner stays down")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The Battle screen's banner with no battle started and its clock stopped, so
# a test steps it through advance().
func _banner_on_a_stopped_clock() -> CombatTextBanner:
	ZoneManager.pending_battle = {}
	var banner: CombatTextBanner = add_child_autofree(BattleSceneRes.instantiate()).combat_text_banner
	banner.set_process(false)
	return banner


# Edit text 2849 is 12 px, black and centered, and Flash lays its line out 2 px
# inside its bounds, which the inner clip places 372.5 px left of the banner's
# origin and 7.8 px above it.
func test_the_banners_text_takes_edit_text_2849s_rect_size_colour_and_alignment():
	var label: Label = _banner_on_a_stopped_clock().label
	assert_almost_eq(label.position, Vector2(-372.5, -7.8), Vector2(0.001, 0.001), "where the line starts")
	assert_almost_eq(label.size.x, 744.95, 0.001, "how wide it is")
	assert_eq(label.get_theme_font_size("font_size"), 12, "12 px")
	assert_eq(label.get_theme_color("font_color"), Color.BLACK, "black")
	assert_eq(label.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER, "centered")


# KrinCombatText sits at (400, 148.5) on the battle frame. Its GO frame places
# the inner clip 10 px down and clear, by frame 12 it has slid up into place at
# full alpha, frame 125 empties the text, and frame 136 has it back down and
# clear (DefineSprite 2852 in dev/source_files/swf_xml/sonny-2-2900.xml).
func test_the_banner_slides_and_fades_where_the_original_draws_it():
	var banner := _banner_on_a_stopped_clock()
	banner.show_text("You cannot use this move on that target.")
	assert_almost_eq(banner.position, Vector2(400, 158.5), Vector2(0.001, 0.001), "the GO frame is 10 px down")
	assert_eq(banner.modulate.a, 0.0, "and clear")

	banner.advance(10.5 / 30.0)
	assert_almost_eq(banner.position, Vector2(400, 148.5), Vector2(0.001, 0.001), "frame 12 is in place")
	assert_eq(banner.modulate.a, 1.0, "at full alpha")

	banner.advance(113.0 / 30.0)
	assert_eq(banner.label.text, "", "frame 125 empties the text")
	assert_true(banner.is_up(), "while the banner is still up")

	banner.advance(11.0 / 30.0)
	assert_almost_eq(banner.position, Vector2(400, 158.5), Vector2(0.001, 0.001), "frame 136 is 10 px down again")
	assert_eq(banner.modulate.a, 0.0, "and clear")
	banner.advance(1.0 / 30.0)
	assert_false(banner.is_up(), "and then the clip stops on its empty frame 1")


# The original's gotoAndPlay("GO") starts KrinCombatText over with the new
# text, so a banner shown again late in its run stays up for a whole run more.
func test_a_new_message_replaces_the_banners_text_and_starts_it_over():
	var banner := _banner_on_a_stopped_clock()
	banner.show_text("You cannot use this move on that target.")
	banner.advance(100.5 / 30.0)
	banner.show_text("This move is not ready yet.")
	assert_eq(banner.label.text, "This move is not ready yet.", "the new message replaces the old")
	banner.advance(100.0 / 30.0)
	assert_true(banner.is_up(), "and is still up 200 frames after the first")


# The original's click listener calls a bare play(), which leaves a
# KrinCombatText that is already playing alone (frame_217/DoAction.as:19-26).
func test_an_idle_only_message_changes_nothing_while_the_banner_is_up():
	var banner := _banner_on_a_stopped_clock()
	banner.show_text("You cannot use this move on that target.")
	banner.advance(100.5 / 30.0)
	banner.show_if_idle("You cannot move yet.")
	assert_eq(banner.label.text, "You cannot use this move on that target.", "the message stays")
	banner.advance(40.0 / 30.0)
	assert_false(banner.is_up(), "and the banner ends when the first run does")

	banner.show_if_idle("You cannot move yet.")
	assert_eq(banner.label.text, "You cannot move yet.", "once it is down, the message shows")
	assert_true(banner.is_up(), "and the banner is up")


# A Buff tick's death has no Impact to play at, so its DEATH event plays it. A
# move's death already played at the Impact, so its DEATH event plays nothing.
func test_the_death_event_plays_only_the_deaths_no_move_landed():
	GameData.current_save = PlayerSave.new_game("DeathEvent", 0)
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	var doll: CharacterVisual = scene._presenters[2].get_node("Doll")

	await scene._play_events([{"type": BattleRunner.EventType.DEATH, "slot": 2, "cause": BattleRunner.DeathCause.MOVE}])
	assert_ne(doll.current_state(), CharacterVisual.State.DEAD, "a move's DEATH event plays nothing")

	await scene._play_events([{"type": BattleRunner.EventType.DEATH, "slot": 2, "cause": BattleRunner.DeathCause.DAMAGE_OVER_TIME}])
	assert_eq(doll.current_state(), CharacterVisual.State.DEAD, "a Buff tick's death plays here")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The test moves the player's life by hand, as a change that no event states. It
# does so after the player's own events have played, while the replay of the
# half-turn waits for its last frames. Only the end of the half-turn then shows the
# new life. The replay ends 2 frames later, and the guard's half-turn starts 2
# frames after that (see
# test_an_ai_half_turn_dispatches_2_frames_after_the_last_half_turn_ends).
func test_the_end_of_a_half_turn_snaps_every_fighter_to_its_unit():
	var scene = await _battle_100_on_a_stepped_clock("HalfTurnSnap")
	var player: CombatUnit = scene.units[BattleRunner.PLAYER_SLOT]
	scene.units[3].ai_enabled = false  # Veradux passes too, so the replay is two passes and their ticks.
	scene._on_pass_pressed()
	await wait_process_frames(1)  # The turn loop takes the pass on the next frame.
	player.life_u = 999999.0
	player.life_n = 500000.0
	var presenter: FighterPresenter = scene._presenters[BattleRunner.PLAYER_SLOT]
	assert_ne(presenter.displayed.life, player.life_n, "sanity: no event has shown the new life")

	for frame in 3:
		_step_frame(scene)

	assert_eq(presenter.displayed.life, player.life_n, "the bar caught up with the unit")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# Battle 100 at the player's first Decision, with the scene's processing
# stopped and animation_speed back at 1, so the test steps the battle's frames
# itself through _step_frame().
func _battle_100_on_a_stepped_clock(save_name: String) -> Control:
	var scene = _battle_100(save_name)
	await wait_until(func(): return scene.decision_open, 5)
	scene.process_mode = Node.PROCESS_MODE_DISABLED
	scene.animation_speed = 1.0
	return scene


# One SWF frame of a battle on a stepped clock. The scene runs first, as the
# engine runs a parent before its children, and then every doll and bolt that
# was on the battlefield when the frame began.
func _step_frame(scene: Control) -> void:
	var movers: Array = scene.battlefield.find_children("*", "", true, false).filter(
		func(node): return node is CharacterVisual or node is Projectile
	)
	scene._process(SWF_FRAME_SECONDS)
	for mover in movers:
		if is_instance_valid(mover) and not mover.is_queued_for_deletion():
			mover._process(SWF_FRAME_SECONDS)


func _damage_event(scene, caster_slot: int, target_slot: int, move: Ability, amount: float) -> Dictionary:
	return _move_event(scene, caster_slot, target_slot, move.id, _move_result(MoveResult.Kind.DAMAGE, MoveResult.Direction.HARM, amount))


# The conductor's AttackEndCounterLimit, which battle_screen_motion.json reads out
# of the SWF. A move's Buff tick comes due that many frames after its Impact, and
# the next Dispatch comes one frame more after any tick or Impact it counts from.
func _attack_end_counter_limit() -> int:
	return int(BattleScreenClip.motion()["conductor"]["AttackEndCounterLimit"])


# A Shock's Floating number shows 1 frame after its Dispatch, because the
# conductor runs its Impact block before its Dispatch block. A test that reads
# a Dispatch from a Shock's number adds this frame
# (test_a_shock_lands_1_frame_after_its_dispatch_and_the_count_starts_there).
const SHOCK_LANDS_AFTER_DISPATCH: int = 1


# Returns a BUFF_TICK event as the runner logs it. The tick left its unit as the
# unit stands now, so a test that wants the bars to move changes the tick's
# `after`.
func _tick_event(scene, slot: int, direction: MoveResult.Direction, amount: float) -> Dictionary:
	var tick := BuffTick.new()
	tick.direction = direction
	tick.amount = amount
	tick.after = UnitSnapshot.of(scene.units[slot])
	return {"type": BattleRunner.EventType.BUFF_TICK, "caster_slot": slot, "tick": tick}


# Returns a BUFF_TICK event for a tick that a shield soaked whole. Its direction is
# HARM and its amount is 0, as tick_buffs states it.
func _soaked_tick_event(scene, slot: int) -> Dictionary:
	var event: Dictionary = _tick_event(scene, slot, MoveResult.Direction.HARM, 0.0)
	event["tick"].shield_took_all = true
	return event


# Returns a BUFF_TICK event for a tick that took its unit's last life. The tick
# says it killed and states the unit with no life, as tick_buffs does.
func _killing_tick_event(scene, slot: int, amount: float) -> Dictionary:
	var event: Dictionary = _tick_event(scene, slot, MoveResult.Direction.HARM, amount)
	event["tick"].killed = true
	event["tick"].after = event["tick"].after.with_life(0.0)
	return event


# What each Floating number on the battle screen shows, oldest first: its
# digits, or the word of a miss or a Shield block.
func _floating_texts(scene) -> Array:
	return _floating_numbers(scene).map(func(number): return "".join(number.glyphs))


func _first_move_of_type(animation_type: String) -> Ability:
	return MoveManagerAuto.moves_by_id.values().filter(func(move): return move.attack_animation_type == animation_type)[0]


# Starts playing `events` on a battle on a stepped clock and steps it until
# every text in `wanted` has shown as a Floating number over a fighter. Returns
# the frame each Floating number's text first showed on, by its text, where
# frame 0 is the one the events start on.
func _frames_texts_float(scene: Control, events: Array, wanted: Array) -> Dictionary:
	var shown: Dictionary = {}
	scene._play_events(events)  # Nothing awaits this, because the test steps the frames.
	for frame in 300:
		for text in _floating_texts(scene):
			if not shown.has(text):
				shown[text] = frame
		if wanted.all(func(text): return shown.has(text)):
			break
		_step_frame(scene)
	return shown


# The conductor restarts its AttackEndCounter at every Impact and dispatches the
# next action once the counter runs past AttackEndCounterLimit = 25, which is 26
# frames after the Impact whatever the move's type (frame_217/PlaceObject2_3389_480
# enterFrame, lines 12-15 and 112-138). The next action is a Shock, so its
# number shows 1 frame after the next Dispatch.
func test_the_next_action_dispatches_26_frames_after_each_kind_of_impact():
	var scene = await _battle_100_on_a_stepped_clock("ImpactToDispatch")
	var shock: Ability = _first_move_of_type("Shock")
	var kinds: Array = ["Melee", "Shock", "Missile"]
	for index in kinds.size():
		var kind: String = kinds[index]
		var first: String = str(11 + 10 * index)
		var second: String = str(12 + 10 * index)
		var shown: Dictionary = _frames_texts_float(scene, [
			_damage_event(scene, BattleRunner.PLAYER_SLOT, 2, _first_move_of_type(kind), float(first)),
			_damage_event(scene, 3, 2, shock, float(second)),
		], [first, second])
		assert_true(shown.has(first) and shown.has(second), "sanity: both %s's number and the next move's show" % kind)
		assert_eq(shown.get(second, -1) - shown.get(first, -1), 26 + SHOCK_LANDS_AFTER_DISPATCH, "the next action dispatches 26 frames after a %s's Impact, and the Shock's number shows 1 frame after it" % kind)
		for frame in 120:
			_step_frame(scene)

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# A Shock raises the impact flag in the conductor's Dispatch block, but the
# Impact block comes first in the same enterFrame handler, so the Shock lands on
# the frame after its Dispatch (frame_217/PlaceObject2_3389_480 enterFrame,
# lines 12 and 468). The Buff tick and the next Dispatch count from that Impact.
# The caster's doll starts its cast on the Dispatch frame, so the test reads the
# Dispatch from it.
func test_a_shock_lands_1_frame_after_its_dispatch_and_the_count_starts_there():
	var shock: Ability = _first_move_of_type("Shock")
	var limit: int = _attack_end_counter_limit()
	# Each case is a name, the tick's direction and amount, the frame after the
	# Dispatch that the tick's number shows on (-1 when a tick that did nothing
	# shows no number), and the frame after the Dispatch of the next Dispatch.
	var cases: Array = [
		["a tick that did nothing", MoveResult.Direction.NONE, 0.0, -1, SHOCK_LANDS_AFTER_DISPATCH + limit + 1],
		["a tick that did something", MoveResult.Direction.HARM, 5.0, SHOCK_LANDS_AFTER_DISPATCH + limit, SHOCK_LANDS_AFTER_DISPATCH + limit + (limit + 1)],
	]
	for case in cases:
		var scene = await _battle_100_on_a_stepped_clock("ShockImpactLag")
		var guard_doll: CharacterVisual = scene._presenters[3].get_node("Doll")
		var player_doll: CharacterVisual = scene._presenters[BattleRunner.PLAYER_SLOT].get_node("Doll")
		# Nothing awaits this, because the test steps the frames.
		scene._play_events([
			_damage_event(scene, 3, 2, shock, 11.0),
			_tick_event(scene, 3, case[1], case[2]),
			_damage_event(scene, BattleRunner.PLAYER_SLOT, 2, shock, 12.0),
		])
		var frames: Dictionary = {}
		for frame in 300:
			if guard_doll.current_state() == CharacterVisual.State.CAST and not frames.has("dispatch"):
				frames["dispatch"] = frame
			if player_doll.current_state() == CharacterVisual.State.CAST and not frames.has("next dispatch"):
				frames["next dispatch"] = frame
			for text in _floating_texts(scene):
				if not frames.has(text):
					frames[text] = frame
			if frames.has("next dispatch"):
				break
			_step_frame(scene)
		assert_true(frames.has("dispatch") and frames.has("next dispatch"), "sanity: with %s, both casters' dolls start their cast" % case[0])
		var dispatch: int = frames.get("dispatch", -100)
		assert_eq(frames.get("11", -1) - dispatch, SHOCK_LANDS_AFTER_DISPATCH, "with %s, the Shock's number shows 1 frame after its Dispatch" % case[0])
		if case[3] != -1:
			assert_eq(frames.get("5", -1) - dispatch, case[3], "with %s, the tick comes %d frames after the Dispatch" % [case[0], case[3]])
		assert_eq(frames.get("next dispatch", -1) - dispatch, case[4], "with %s, the next action dispatches %d frames after the Dispatch" % [case[0], case[4]])
		for frame in 120:
			_step_frame(scene)

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# A melee caster starts its Runback 14 frames after Impact and the next action
# dispatches 26 frames after it, so the original starts the next action while
# the caster is still running home.
func test_a_melee_caster_is_still_in_its_runback_when_the_next_action_dispatches():
	var scene = await _battle_100_on_a_stepped_clock("RunbackAtDispatch")
	var doll: CharacterVisual = scene._presenters[BattleRunner.PLAYER_SLOT].get_node("Doll")
	var home: Vector2 = doll.position
	var shown: Dictionary = _frames_texts_float(scene, [
		_damage_event(scene, BattleRunner.PLAYER_SLOT, 2, _first_move_of_type("Melee"), 11.0),
		_damage_event(scene, 3, 2, _first_move_of_type("Shock"), 12.0),
	], ["11", "12"])
	assert_true(shown.has("12"), "sanity: the next action dispatched")
	var at_dispatch: Vector2 = doll.position
	assert_gt(at_dispatch.x, home.x, "the caster isn't home when the next action dispatches")
	_step_frame(scene)
	assert_lt(doll.position.x, at_dispatch.x, "and is still running home")
	for frame in 120:
		_step_frame(scene)
	assert_eq(doll.position, home, "until it gets there")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# A missed bolt flies on past its target and raises the impact flag again on
# every frame until it is more than krinBoltMissX px from BATTLESCREEN's origin
# (frame_42/DoAction_4.as:188-205). Each raise starts the conductor's count
# again, so the next action dispatches 26 frames after the bolt is gone.
func test_the_next_action_dispatches_26_frames_after_a_missed_bolt_is_gone():
	var scene = await _battle_100_on_a_stepped_clock("MissedBolt")
	var miss: Dictionary = _damage_event(scene, BattleRunner.PLAYER_SLOT, 2, _first_move_of_type("Missile"), 0.0)
	miss["result"] = _move_result(MoveResult.Kind.MISS, MoveResult.Direction.NONE, 0.0)
	# Nothing awaits this, because the test steps the frames.
	scene._play_events([miss, _damage_event(scene, 3, 2, _first_move_of_type("Shock"), 12.0)])
	var bolt: Projectile = scene.battlefield.get_children().filter(func(child): return child is Projectile)[0]
	var frames: Dictionary = {}
	for frame in 300:
		if bolt.is_queued_for_deletion() and not frames.has("gone"):
			frames["gone"] = frame
		for text in _floating_texts(scene):
			if not frames.has(text):
				frames[text] = frame
		if frames.has("12"):
			break
		_step_frame(scene)
	assert_true(frames.has("miss") and frames.has("gone"), "sanity: the bolt missed and then left")
	assert_lt(frames.get("miss", -1), frames.get("gone", -1), "sanity: it missed before it left")
	assert_eq(frames.get("12", -1) - frames.get("gone", -1), 26 + SHOCK_LANDS_AFTER_DISPATCH, "the next action dispatches 26 frames after the bolt is gone, and the Shock's number shows 1 frame after it")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# A caster that is stunned or can't pay for its move ticks its buffs on its
# Dispatch frame, and when the tick does nothing the next action dispatches on
# the frame after (frame_217/PlaceObject2_3389_480 enterFrame, lines 511-530
# and 565-584).
func test_a_stunned_caster_or_a_failed_cost_holds_the_next_action_1_frame():
	var scene = await _battle_100_on_a_stepped_clock("StoppedCasterFrames")
	var shock: Ability = _first_move_of_type("Shock")
	var stopped_actions: Array = [
		{"type": BattleRunner.EventType.STUNNED, "caster_slot": 3},
		{"type": BattleRunner.EventType.MOVE_FAILED, "caster_slot": 3, "move_id": shock.id, "reason": BattleRunner.FailReason.FOCUS},
	]
	for index in stopped_actions.size():
		var first: String = str(11 + 10 * index)
		var second: String = str(12 + 10 * index)
		var shown: Dictionary = _frames_texts_float(scene, [
			_damage_event(scene, BattleRunner.PLAYER_SLOT, 2, shock, float(first)),
			stopped_actions[index],
			_damage_event(scene, BattleRunner.PLAYER_SLOT, 2, shock, float(second)),
		], [first, second])
		assert_eq(shown.get(second, -1) - shown.get(first, -1), 26 + 1 + SHOCK_LANDS_AFTER_DISPATCH,
			"%s dispatches 26 frames after the Impact, and the next action 1 frame after it, and the Shock's number shows 1 frame after it" % BattleRunner.EventType.find_key(stopped_actions[index]["type"]))

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# A pass takes the path a stun takes in the conductor. It ticks the caster's
# buffs on its Dispatch frame, and the next action dispatches on the frame
# after, both when the tick does nothing and when it kills the caster
# (frame_217/PlaceObject2_3389_480 enterFrame, lines 557-584).
func test_a_pass_holds_the_next_action_1_frame_whether_or_not_its_buff_tick_kills():
	var scene = await _battle_100_on_a_stepped_clock("PassFrames")
	var shock: Ability = _first_move_of_type("Shock")
	var passes: Array = [
		[
			{"type": BattleRunner.EventType.PASSED, "caster_slot": 3},
			_tick_event(scene, 3, MoveResult.Direction.NONE, 0.0),
		],
		[
			{"type": BattleRunner.EventType.PASSED, "caster_slot": 3},
			_killing_tick_event(scene, 3, 5.0),
			{"type": BattleRunner.EventType.DEATH, "slot": 3, "cause": BattleRunner.DeathCause.DAMAGE_OVER_TIME},
		],
	]
	for index in passes.size():
		var first: String = str(11 + 10 * index)
		var second: String = str(12 + 10 * index)
		var events: Array = [_damage_event(scene, BattleRunner.PLAYER_SLOT, 2, shock, float(first))]
		events.append_array(passes[index])
		events.append(_damage_event(scene, BattleRunner.PLAYER_SLOT, 2, shock, float(second)))
		var shown: Dictionary = _frames_texts_float(scene, events, [first, second])
		assert_eq(shown.get(second, -1) - shown.get(first, -1), 26 + 1 + SHOCK_LANDS_AFTER_DISPATCH,
			"the pass dispatches 26 frames after the Impact, and the next action 1 frame after it, and the Shock's number shows 1 frame after it, %s" % [
				"with a tick that kills" if index == 1 else "with a tick that does nothing",
			])

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The conductor ends a Half-turn on the frame its last action's count runs out.
# On the next frame the AI picks its moves at once, and on the frame after that
# the first of them dispatches (frame_217/PlaceObject2_3389_480 enterFrame,
# lines 139-312 and 589-792). Here the player passes and Veradux is off AI, so
# both of them pass, and each pass holds the next action 1 frame (lines
# 557-584). The guard's only move is a Shock, whose number shows 1 frame after
# its Dispatch.
func test_an_ai_half_turn_dispatches_2_frames_after_the_last_half_turn_ends():
	var scene = await _battle_100_on_a_stepped_clock("AiHalfTurnStart")
	var shock: Ability = MoveManagerAuto.moves_by_id.values().filter(func(move):
		return move.attack_animation_type == "Shock" and move.can_target_others and not move.targets_allies and move.focus_cost == 0
	)[0]
	var guard: CombatUnit = scene.units[2]
	guard.move_pool_absolute = [{"id": shock.id, "phase": 0}]
	guard.cooldowns_absolute = [0]
	scene.units[3].ai_enabled = false
	scene._on_pass_pressed()
	await wait_process_frames(1)  # The turn loop takes the pass on the next frame.
	assert_eq(scene.runner.team_move_now, 2, "sanity: the guard's Half-turn is next")
	var numbers: int = _floating_numbers(scene).size()
	var frames: int = 0
	while _floating_numbers(scene).size() == numbers and frames < 60:
		_step_frame(scene)
		frames += 1
	assert_eq(frames, 2 + 2 + SHOCK_LANDS_AFTER_DISPATCH, "the guard's move dispatches 2 frames after the two passes end the player's Half-turn, and the Shock's number shows 1 frame after it")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The caster's Buff tick comes due 25 frames after its Impact. A tick that did
# something, as one that kills its caster has, raises the impact flag again, so
# the next action dispatches 26 frames after the tick, 51 after the Impact
# (frame_217/PlaceObject2_3389_480 enterFrame, lines 116-127). The runner logs the
# DEATH after the tick that causes it, and the death plays on the tick's frame.
func test_a_buff_tick_that_kills_its_caster_holds_the_next_action_to_frame_51():
	var scene = await _battle_100_on_a_stepped_clock("TickDeathFrames")
	var shock: Ability = _first_move_of_type("Shock")
	var doll: CharacterVisual = scene._presenters[3].get_node("Doll")
	# Nothing awaits this, because the test steps the frames.
	scene._play_events([
		_damage_event(scene, 3, 2, shock, 11.0),
		_killing_tick_event(scene, 3, 5.0),
		{"type": BattleRunner.EventType.DEATH, "slot": 3, "cause": BattleRunner.DeathCause.DAMAGE_OVER_TIME},
		_damage_event(scene, BattleRunner.PLAYER_SLOT, 2, shock, 12.0),
	])
	var frames: Dictionary = {}
	for frame in 300:
		if doll.current_state() == CharacterVisual.State.DEAD and not frames.has("death"):
			frames["death"] = frame
		for text in _floating_texts(scene):
			if not frames.has(text):
				frames[text] = frame
		if frames.has("12"):
			break
		_step_frame(scene)
	assert_eq(frames.get("death", -1) - frames.get("11", -1), 25, "the caster's doll dies 25 frames after the Impact")
	assert_eq(frames.get("death", -1), frames.get("5", -2), "on the frame the tick's number shows")
	assert_eq(frames.get("12", -1) - frames.get("11", -1), 51 + SHOCK_LANDS_AFTER_DISPATCH, "and the next action dispatches 26 frames after the tick, and the Shock's number shows 1 frame after it")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# A caster its own move killed has no Buff tick at frame 25, and the conductor
# dispatches the next action on that frame instead (frame_217/PlaceObject2_3389_480
# enterFrame, lines 116-137).
func test_a_caster_its_own_move_killed_holds_the_next_action_25_frames():
	var scene = await _battle_100_on_a_stepped_clock("SelfKillFrames")
	var shock: Ability = _first_move_of_type("Shock")
	var kills_its_caster: Dictionary = _damage_event(scene, 3, 3, shock, 11.0)
	kills_its_caster["result"].killed = true
	var shown: Dictionary = _frames_texts_float(scene, [
		kills_its_caster,
		{"type": BattleRunner.EventType.DEATH, "slot": 3, "cause": BattleRunner.DeathCause.MOVE},
		_damage_event(scene, BattleRunner.PLAYER_SLOT, 2, shock, 12.0),
	], ["11", "12"])
	assert_eq(shown.get("12", -1) - shown.get("11", -1), 25 + SHOCK_LANDS_AFTER_DISPATCH, "the next action dispatches on frame 25, and the Shock's number shows 1 frame after it")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The conductor ticks the caster's buffs 25 frames after its Impact, and
# buffTicker draws the number and moves the caster's bars there
# (frame_217/PlaceObject2_3389_480 enterFrame, lines 116-122, and
# frame_42/DoAction_10.as:94-97 and 135). Nothing of the tick shows before then.
func test_a_buff_tick_shows_its_number_and_moves_the_bars_25_frames_after_the_impact():
	var scene = await _battle_100_on_a_stepped_clock("TickAt25")
	var caster: FighterPresenter = scene._presenters[3]
	var life_shown: float = caster.displayed.life
	var tick: Dictionary = _tick_event(scene, 3, MoveResult.Direction.HARM, 77.0)
	tick["tick"].after.life = life_shown - 77.0
	# Nothing awaits this, because the test steps the frames.
	scene._play_events([_damage_event(scene, 3, 2, _first_move_of_type("Shock"), 11.0), tick])
	var frames: Dictionary = {}
	for frame in 100:
		for text in _floating_texts(scene):
			if not frames.has(text):
				frames[text] = frame
		if caster.displayed.life != life_shown and not frames.has("bar"):
			frames["bar"] = frame
		if frames.has("77") and frames.has("bar"):
			break
		_step_frame(scene)
	assert_eq(frames.get("77", -1) - frames.get("11", -1), _attack_end_counter_limit(), "the tick's number shows 25 frames after the Impact")
	assert_eq(frames.get("bar", -1), frames.get("77", -2), "and the bar moves on that same frame, not before")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# A Buff tick whose total isn't 0, one a shield soaked whole included, raises the
# impact flag again, so the conductor counts its AttackEndCounterLimit from the
# tick and the next action dispatches 26 frames after the tick, 51 after the
# Impact (frame_217/PlaceObject2_3389_480 enterFrame, lines 99 and 116-127). A
# tick that did nothing leaves the next Dispatch 26 frames after the Impact.
func test_a_buff_tick_that_did_something_holds_the_next_action_to_frame_51_and_one_that_did_nothing_does_not():
	var scene = await _battle_100_on_a_stepped_clock("TickWait")
	var shock: Ability = _first_move_of_type("Shock")
	# A tick that did something comes due `limit` frames after the Impact, and the
	# next Dispatch comes a count of `limit + 1` frames after it.
	var limit: int = _attack_end_counter_limit()
	var held: int = limit + (limit + 1)
	var cases: Array = [
		["a damage tick", _tick_event(scene, 3, MoveResult.Direction.HARM, 5.0), held],
		["a heal tick", _tick_event(scene, 3, MoveResult.Direction.HEAL, 5.0), held],
		["a tick a shield soaked whole", _soaked_tick_event(scene, 3), held],
		["a tick that did nothing", _tick_event(scene, 3, MoveResult.Direction.NONE, 0.0), limit + 1],
	]
	for index in cases.size():
		var first: String = str(11 + 10 * index)
		var second: String = str(12 + 10 * index)
		var shown: Dictionary = _frames_texts_float(scene, [
			_damage_event(scene, 3, 2, shock, float(first)),
			cases[index][1],
			_damage_event(scene, BattleRunner.PLAYER_SLOT, 2, shock, float(second)),
		], [first, second])
		assert_eq(shown.get(second, -1) - shown.get(first, -1), cases[index][2] + SHOCK_LANDS_AFTER_DISPATCH, "after %s the next action dispatches %d frames after the Impact, and the Shock's number shows 1 frame after it" % [cases[index][0], cases[index][2]])
		for frame in 120:
			_step_frame(scene)

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# In the scene, a damage tick draws in the color of its strongest element, a heal
# tick draws in heal green, a tick that a shield soaked whole draws SHIELDED, and a
# tick of nothing draws nothing (frame_42/DoAction_10.as:64-98). The port also plays
# the Shield clip for the soaked tick, which the original does not (ADR 0005). The
# Prison Guard in slot 2 ticks for real here, so the numbers are the ones
# tick_buffs works out. Cold Justice deals Ice damage, whose color is #68CBF4, and
# The Immortal Flame heals.
func test_a_buff_tick_draws_in_the_scene_by_what_it_did():
	var cases: Array = [
		["a damage tick", ["PERSECUTE"], 0.0],
		["a heal tick", ["FIRESAM"], 0.0],
		["a tick a shield soaked whole", ["PERSECUTE"], 100000.0],
		["a tick of nothing", [], 0.0],
	]
	for case in cases:
		var scene = _battle_100("TickKinds")
		var guard: CombatUnit = scene.units[2]
		for buff_name in case[1]:
			guard.apply_buff(BuffManagerAuto.get_buff_by_name(buff_name), 1, scene.units[BattleRunner.PLAYER_SLOT])
		guard.apply_changes()
		guard.shield = case[2]
		var tick: BuffTick = guard.tick_buffs(BuffManagerAuto.buffs_by_id)

		await scene._play_events([{"type": BattleRunner.EventType.BUFF_TICK, "caster_slot": 2, "tick": tick}])

		var numbers: Array[FloatingNumber] = _floating_numbers(scene)
		match case[0]:
			"a damage tick":
				assert_eq(_floating_texts(scene), [str(int(tick.amount))], "%s draws its amount" % case[0])
				assert_eq(numbers[0].tint, Color("68CBF4"), "%s is Ice blue" % case[0])
			"a heal tick":
				assert_eq(_floating_texts(scene), [str(int(tick.amount))], "%s draws its amount" % case[0])
				assert_eq(numbers[0].tint, Color("66FF00"), "%s is heal green" % case[0])
			"a tick a shield soaked whole":
				assert_eq(_floating_texts(scene), ["shield"], "%s draws SHIELDED" % case[0])
				assert_true(scene._presenters[2].get_node("ShieldClip").is_playing(), "%s plays the Shield clip on the guard" % case[0])
			"a tick of nothing":
				assert_eq(_floating_texts(scene), [], "%s draws nothing" % case[0])

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# A Buff tick lands on the unit whose buffs ticked: its number draws on that unit's
# rig, and its Shield clip plays there and nowhere else. The original's call for the
# clip names IDKT, which buffTicker never declares (frame_42/DoAction_10.as:72), so
# it plays none, and ADR 0005 counts that as an Original bug.
func test_a_buff_tick_draws_its_number_and_plays_its_shield_clip_on_the_unit_that_ticked():
	var scene = await _battle_100_on_a_stepped_clock("TickOnItsUnit")
	# Nothing awaits this, because the test steps the frames.
	scene._play_events([_damage_event(scene, BattleRunner.PLAYER_SLOT, 2, _first_move_of_type("Shock"), 11.0), _soaked_tick_event(scene, 3)])
	for frame in SHOCK_LANDS_AFTER_DISPATCH + _attack_end_counter_limit():
		_step_frame(scene)

	assert_eq(_floating_texts(scene), ["11", "shield"], "the hit's number, then SHIELDED")
	assert_eq(_floating_numbers(scene)[-1].position, scene.SLOT_POSITIONS[3], "on the unit that ticked")
	assert_true(scene._presenters[3].get_node("ShieldClip").is_playing(), "its Shield clip plays")
	assert_false(scene._presenters[2].get_node("ShieldClip").is_playing(), "and the unit the last move hit has none")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# Judge's Hammer takes 15% off max life and Iricin takes 25%. The unit already
# holds the max and the life that the buff's running out gives back when the replay
# starts, but its bar keeps the max and the fill it had until the tick that does it.
func test_a_bar_keeps_the_max_life_and_fill_a_buff_cut_until_the_tick_that_runs_it_out():
	for buff_name in ["JUDGESHAMMER", "IRICIN"]:
		var scene = await _battle_100_on_a_stepped_clock("TickMaxLife")
		var unit: CombatUnit = scene.units[BattleRunner.PLAYER_SLOT]
		var presenter: FighterPresenter = scene._presenters[BattleRunner.PLAYER_SLOT]
		var health_bar: StatusBar = scene.top_status_bar.bar_for_slot(BattleRunner.PLAYER_SLOT)
		unit.apply_buff(BuffManagerAuto.get_buff_by_name(buff_name), 1, scene.units[2])
		unit.apply_changes()
		for slot in unit.buff_slots:
			if slot["cd"] > 0:
				slot["cd"] = 1
		presenter.snap_to_unit()
		var cut: Array = [health_bar.life_max, health_bar.life]
		var tick: BuffTick = unit.tick_buffs(BuffManagerAuto.buffs_by_id)
		var restored: Array = [unit.life_u, unit.life_n]
		assert_gt(restored[0], cut[0], "sanity: %s's running out gives max life back" % buff_name)

		# Nothing awaits this, because the test steps the frames.
		scene._play_events([
			_damage_event(scene, BattleRunner.PLAYER_SLOT, 2, _first_move_of_type("Shock"), 11.0),
			{"type": BattleRunner.EventType.BUFF_TICK, "caster_slot": BattleRunner.PLAYER_SLOT, "tick": tick},
		])
		var tick_frame: int = SHOCK_LANDS_AFTER_DISPATCH + _attack_end_counter_limit()
		var bars: Array = []
		for frame in tick_frame + 1:
			bars.append([health_bar.life_max, health_bar.life])
			_step_frame(scene)

		assert_eq(bars.slice(0, tick_frame), range(tick_frame).map(func(_frame): return cut), "%s: the bar keeps its cut max and fill until the tick" % buff_name)
		assert_eq(bars[tick_frame], restored, "%s: and the tick gives it both back" % buff_name)
		for frame in 120:
			_step_frame(scene)

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# A caster that did not move, because it passed or was stunned, ticks on its
# Dispatch frame. A tick that did something holds the next action 26 frames, and
# a tick that kills the caster doesn't, because the conductor first checks that it
# lived through the tick (lines 511-530 and 565-584).
func test_a_buff_tick_after_a_pass_or_a_stun_holds_the_next_action_26_frames_unless_it_kills_the_caster():
	var scene = await _battle_100_on_a_stepped_clock("StoppedTickWait")
	var shock: Ability = _first_move_of_type("Shock")
	# The pass or the stun dispatches a count after the move's Impact. Its tick holds
	# the next action a count more, and without that it holds it 1 frame.
	var count: int = _attack_end_counter_limit() + 1
	var cases: Array = [
		["a pass and a tick that did something", [{"type": BattleRunner.EventType.PASSED, "caster_slot": 3}, _tick_event(scene, 3, MoveResult.Direction.HARM, 5.0)], count + count],
		["a stun and a tick that did something", [{"type": BattleRunner.EventType.STUNNED, "caster_slot": 3}, _tick_event(scene, 3, MoveResult.Direction.HEAL, 5.0)], count + count],
		["a stun and a tick that did nothing", [{"type": BattleRunner.EventType.STUNNED, "caster_slot": 3}, _tick_event(scene, 3, MoveResult.Direction.NONE, 0.0)], count + 1],
		["a pass and a tick that kills", [{"type": BattleRunner.EventType.PASSED, "caster_slot": 3}, _killing_tick_event(scene, 3, 5.0), {"type": BattleRunner.EventType.DEATH, "slot": 3, "cause": BattleRunner.DeathCause.DAMAGE_OVER_TIME}], count + 1],
	]
	for index in cases.size():
		var first: String = str(11 + 10 * index)
		var second: String = str(12 + 10 * index)
		var events: Array = [_damage_event(scene, BattleRunner.PLAYER_SLOT, 2, shock, float(first))]
		events.append_array(cases[index][1])
		events.append(_damage_event(scene, BattleRunner.PLAYER_SLOT, 2, shock, float(second)))
		var shown: Dictionary = _frames_texts_float(scene, events, [first, second])
		assert_eq(shown.get(second, -1) - shown.get(first, -1), cases[index][2] + SHOCK_LANDS_AFTER_DISPATCH, "after %s the next action dispatches %d frames after the Impact, and the Shock's number shows 1 frame after it" % [cases[index][0], cases[index][2]])
		for frame in 120:
			_step_frame(scene)

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


func test_a_hit_number_takes_its_moves_element_color():
	GameData.current_save = PlayerSave.new_game("HitColor", 0)
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	var move: Ability = MoveManagerAuto.get_move(5)  # Nuke
	scene._show_move_result(
		{"type": BattleRunner.EventType.MOVE, "caster_slot": 1, "target_slot": 2, "move_id": move.id,
			"result": _move_result(MoveResult.Kind.DAMAGE, MoveResult.Direction.HARM, 10.0)},
		2
	)
	var number: FloatingNumber = _floating_numbers(scene)[-1]
	assert_ne(number.tint, Color.WHITE, "sanity: this move's color isn't the no-move white")
	assert_eq(number.tint, MenuTheme.ELEMENT_COLORS[move.damage_element_type], "the move's element color")
	assert_eq(number.position, scene.SLOT_POSITIONS[2], "on the target's slot")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# In the tests' instant mode a Melee move reaches Impact at once. At full speed
# Impact waits for the swing, which goes to the target with the move's own
# attack label.
func test_a_melee_move_swings_at_its_target_with_its_own_label():
	GameData.current_save = PlayerSave.new_game("MeleeWiring", 0)
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	var move: Ability = MoveManagerAuto.moves_by_id.values().filter(func(candidate):
		return candidate.attack_animation_type == "Melee" and candidate.animation_label == "Attack_Stab" and not candidate.impact_effect_name.is_empty()
	)[0]
	var event: Dictionary = {
		"type": BattleRunner.EventType.MOVE, "caster_slot": 1, "target_slot": 2, "move_id": move.id,
		"caster_after_dispatch": scene._presenters[1].displayed,
		"result": _move_result(MoveResult.Kind.DAMAGE, MoveResult.Direction.HARM, 10.0),
	}
	var impacts: int = _count_impact_effects(scene)

	scene._play_move_event(event)  # Nothing awaits this, because instant mode doesn't suspend.
	assert_eq(_count_impact_effects(scene), impacts + 1, "instant mode reaches Impact at once")

	scene.animation_speed = 1.0
	scene._play_move_event(event)  # Nothing awaits this, because the test steps the swing.
	assert_eq(_count_impact_effects(scene), impacts + 1, "at full speed Impact waits for the swing")
	var doll: CharacterVisual = scene._presenters[1].get_node("Doll")
	assert_eq(doll.attack_label(), move.animation_label, "the move's own swing")
	for frame in 60:
		if _count_impact_effects(scene) > impacts + 1:
			break
		doll._process(1.0 / 30.0)
	var guard: CharacterVisual = scene._presenters[2].get_node("Doll")
	assert_between(guard.position.x - doll.position.x, 0.0, 120.0, "Impact comes just short of the target")

	scene.animation_speed = 0.0
	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The scene is the only place that reads these two tables, and a presenter
# handed empty ones would still pass all of its own tests.
func test_a_fighter_wears_its_items_and_shows_its_buffs_from_the_real_tables():
	var save = PlayerSave.new_game("FighterTables", 0)
	var armor: GameItem = ItemManagerAuto.items_by_id.values().filter(func(item): return item.looks == "ARCTIC")[0]
	save.equip_array[1] = armor.id
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	var presenter: FighterPresenter = scene._presenters[BattleRunner.PLAYER_SLOT]
	assert_eq(presenter.get_node("Doll").part("chest").get_child_count(), 2, "the chest's skin plus the armor")

	var player: CombatUnit = scene.units[BattleRunner.PLAYER_SLOT]
	player.apply_buff(BuffManagerAuto.get_buff_by_name("TIEDYE"), 1, player)
	player.apply_changes()
	scene._refresh_bars()
	assert_eq(_status_bar_of(presenter).buff_row.get_child_count(), 1, "the buff row found the buff")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# A fighter's voices only reach the speakers through these two connections, and
# a presenter with neither connected would still pass all of its own tests.
func test_each_fighter_sends_its_sounds_to_the_audio_manager():
	GameData.current_save = PlayerSave.new_game("FighterAudio", 0)
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	for slot in scene._presenters:
		var presenter: FighterPresenter = scene._presenters[slot]
		assert_true(presenter.voice_cue.is_connected(AudioManagerAuto.voice), "slot %d's voices" % slot)
		assert_true(presenter.effect_cue.is_connected(AudioManagerAuto.play_effect), "slot %d's effects" % slot)

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


func test_combat_log_toggle_and_live_narration():
	var save = PlayerSave.new_game("LogTest", 0)
	save.skill_points = 8
	TalentTree.learn(save, 0)
	TalentTree.learn(save, 0)
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	seed(1)
	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	assert_false(scene._combat_log.visible, "off by default")
	scene._on_log_toggle_pressed()
	assert_true(scene._combat_log.visible, "toggled on")
	scene._on_log_toggle_pressed()
	assert_false(scene._combat_log.visible, "toggled back off")

	var player: CombatUnit = scene.units[1]
	player.ai_enabled = true
	player.move_pool_attack = TalentTree.get_known_move_ids(save)
	player.cooldowns_attack = []
	for i in player.move_pool_attack.size():
		player.cooldowns_attack.append(0)

	await wait_for_signal(scene.battle_finished, 30)
	assert_eq(scene.runner.win_condition, BattleRunner.Outcome.WIN, "the seeded fight is won")
	var first_hit: Dictionary = scene.runner.events.filter(func(event): return event["type"] == BattleRunner.EventType.MOVE)[0]
	var lines: PackedStringArray = scene._combat_log._log_text.text.split("\n")
	assert_eq(lines.slice(0, 3), PackedStringArray([
		"Prison Guard: More hostiles! You've made a big mistake by breaking in here.",
		"Sonny: Sorry about the gate, I couldn't find the doorbell.",
		"Veradux hits Prison Guard with Dux Electro for %d" % first_hit["result"].amount,
	]), "the log opens with the two lines of speech and the first hit")
	randomize()

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# Counts ImpactEffect instances specifically, not battlefield.get_child_count()
# as a whole, because battlefield also holds every Fighter presenter and any
# bolt in flight.
func _count_impact_effects(scene) -> int:
	var count: int = 0
	for child in scene.battlefield.get_children():
		if child is ImpactEffect:
			count += 1
	return count


func test_melee_hit_spawns_an_impact_effect_at_the_target():
	var save = PlayerSave.new_game("ImpactMeleeTest", 0)
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})

	var before: int = _count_impact_effects(scene)
	var event: Dictionary = {
		"type": BattleRunner.EventType.MOVE, "caster_slot": 1, "target_slot": 2,
		"move_id": 1, "move_name": "Leading Strike",  # Melee, impact_effect_name BOOM_SPARK
		"caster_after_dispatch": scene._presenters[1].displayed,
		"result": _move_result(MoveResult.Kind.DAMAGE, MoveResult.Direction.HARM, 10.0),
	}
	await scene._play_move_event(event)

	assert_gt(_count_impact_effects(scene), before, "an ImpactEffect was added to the battlefield")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


func test_melee_miss_does_not_spawn_an_impact_effect():
	var save = PlayerSave.new_game("ImpactMissTest", 0)
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})

	var before: int = _count_impact_effects(scene)
	var event: Dictionary = {
		"type": BattleRunner.EventType.MOVE, "caster_slot": 1, "target_slot": 2,
		"move_id": 1, "move_name": "Leading Strike",
		"caster_after_dispatch": scene._presenters[1].displayed,
		"result": _move_result(MoveResult.Kind.MISS, MoveResult.Direction.NONE, 0.0),
	}
	await scene._play_move_event(event)

	assert_eq(_count_impact_effects(scene), before, "a miss shows no impact effect, matching strikeSuccess")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# Plays one move by the player on battle 100's enemy and returns every effect
# that starts while it plays, voices included, in the order they start.
func _effects_heard_during(move: Ability, result: MoveResult) -> Array:
	GameData.current_save = PlayerSave.new_game("MoveSounds", 0)
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}
	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})

	var heard: Array = []
	var listen: Callable = func(cue: String): heard.append(cue)
	AudioManagerAuto.effect_played.connect(listen)
	await scene._play_move_event(_move_event(scene, BattleRunner.PLAYER_SLOT, 2, move.id, result))
	AudioManagerAuto.effect_played.disconnect(listen)

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true
	return heard


# The original plays a move's own sound only when the move lands (the conductor,
# lines 19-21). A miss plays missToMake instead (lines 105-108), which a Melee
# move sets to undefined on purpose (line 407), and addSound plays nothing for
# undefined (frame_42/DoAction.as:7).
func test_a_melee_miss_is_silent():
	var move: Ability = MoveManagerAuto.get_move(1)  # Move 1 is Leading Strike, a Melee move.
	var heard: Array = await _effects_heard_during(move, _move_result(MoveResult.Kind.MISS, MoveResult.Direction.NONE, 0.0))
	assert_eq(heard, [], "neither the move's sound nor sfx_magicmiss")


# A Missile sets missToMake to sfx_magicmiss (the conductor, line 415). Its
# sfx_cast plays at Dispatch either way (line 414).
func test_a_missile_miss_plays_only_the_miss_sound():
	var move: Ability = MoveManagerAuto.get_move(5)  # Move 5 is Nuke, a Missile.
	var heard: Array = await _effects_heard_during(move, _move_result(MoveResult.Kind.MISS, MoveResult.Direction.NONE, 0.0))
	assert_eq(heard, ["sfx_cast", "sfx_magicmiss"])


func test_a_hit_plays_the_moves_own_sound():
	for id in [1, 5]:  # Moves 1 and 5 are Leading Strike, a Melee move, and Nuke, a Missile.
		var move: Ability = MoveManagerAuto.get_move(id)
		var heard: Array = await _effects_heard_during(move, _move_result(MoveResult.Kind.DAMAGE, MoveResult.Direction.HARM, 10.0))
		assert_has(heard, move.sound_effect_name, "a %s hit plays its sound" % move.attack_animation_type)
		assert_does_not_have(heard, "sfx_magicmiss", "and not the miss sound")


# A move whose cost failed at dispatch lands for free when a buff then ticks on
# its caster (see BattleRunner._land_bound_move). The conductor's impact block runs
# it on the frame after the tick, and the tick holds the next Dispatch back as
# any tick that did something does, 26 frames after the tick
# (frame_217/PlaceObject2_3389_480 enterFrame, lines 12-19 and 112-138). The next
# action is a Shock, so its number shows 1 frame after the next Dispatch.
func test_a_free_move_lands_1_frame_after_its_tick_and_leaves_the_next_dispatch_where_the_tick_put_it():
	var scene = await _battle_100_on_a_stepped_clock("FreeMove")
	var shock: Ability = _first_move_of_type("Shock")
	var free: Dictionary = _damage_event(scene, 3, 2, MoveManagerAuto.get_move(10), 12.0)  # Move 10 is Dux Electro.
	free["free"] = true
	var shown: Dictionary = _frames_texts_float(scene, [
		{"type": BattleRunner.EventType.MOVE_FAILED, "caster_slot": 3, "move_id": 10, "reason": BattleRunner.FailReason.FOCUS},
		_tick_event(scene, 3, MoveResult.Direction.HARM, 77.0),
		free,
		_damage_event(scene, BattleRunner.PLAYER_SLOT, 2, shock, 13.0),
	], ["77", "12", "13"])
	assert_eq(shown.get("12", -1) - shown.get("77", -1), 1, "the free move's number shows 1 frame after the tick's")
	assert_eq(
		shown.get("13", -1) - shown.get("77", -1), _attack_end_counter_limit() + 1 + SHOCK_LANDS_AFTER_DISPATCH,
		"and the next action dispatches 26 frames after the tick"
	)

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


func test_a_free_move_that_dispels_lands_1_frame_after_its_tick():
	var scene = await _battle_100_on_a_stepped_clock("FreeDispel")
	var free: Dictionary = _damage_event(scene, 3, 2, MoveManagerAuto.get_move(10), 12.0)
	free["free"] = true
	var shown: Dictionary = _frames_texts_float(scene, [
		{"type": BattleRunner.EventType.MOVE_FAILED, "caster_slot": 3, "move_id": 10, "reason": BattleRunner.FailReason.FOCUS},
		_tick_event(scene, 3, MoveResult.Direction.HARM, 77.0),
		{"type": BattleRunner.EventType.DISPEL, "caster_slot": 3, "target_slot": 2, "removed": ["Haste"], "free": true},
		free,
	], ["77", "12"])
	assert_eq(shown.get("12", -1) - shown.get("77", -1), 1)

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# A free move plays only what the conductor's impact block plays: the sound that
# the last paid move left in soundToMake for a hit, or in missToMake for a miss
# (lines 19-21 and 105-109). A Missile leaves its own sound and sfx_magicmiss
# (lines 412-416), and a Shock leaves undefined in both (lines 445-448). The free
# move plays no sfx_cast, because it has no cast.
func test_a_free_move_plays_the_landing_sound_the_last_paid_move_left():
	var nuke: Ability = MoveManagerAuto.get_move(5)  # Move 5 is Nuke, a Missile.
	var dux_electro: Ability = MoveManagerAuto.get_move(10)
	var hit: MoveResult = _move_result(MoveResult.Kind.DAMAGE, MoveResult.Direction.HARM, 10.0)
	var miss: MoveResult = _move_result(MoveResult.Kind.MISS, MoveResult.Direction.NONE, 0.0)
	var after_nuke: Array = await _effects_heard_during_moves([[nuke, hit, false], [dux_electro, hit, true], [dux_electro, miss, true]])
	# A hit also plays the target's hit voice, so these count the move sounds only.
	assert_eq(after_nuke.count("sfx_cast"), 1, "only the paid Nuke casts")
	assert_eq(after_nuke.count(nuke.sound_effect_name), 2, "a free hit after Nuke plays Nuke's sound")
	assert_eq(after_nuke.count("sfx_magicmiss"), 1, "and a free miss plays sfx_magicmiss")

	var shock: Ability = _first_move_of_type("Shock")
	var after_shock: Array = await _effects_heard_during_moves([[shock, hit, false], [dux_electro, hit, true], [dux_electro, miss, true]])
	assert_eq(after_shock.count(shock.sound_effect_name), 1, "only the paid Shock plays its sound")
	assert_does_not_have(after_shock, "sfx_magicmiss", "and a free miss after a Shock plays nothing")


# Plays each [move, result, free] as a move by the player on battle 100's enemy
# and returns every effect that starts while they play, in the order they start.
func _effects_heard_during_moves(moves: Array) -> Array:
	GameData.current_save = PlayerSave.new_game("FreeMoveSounds", 0)
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}
	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})

	var heard: Array = []
	var listen: Callable = func(cue: String): heard.append(cue)
	AudioManagerAuto.effect_played.connect(listen)
	for entry in moves:
		var event: Dictionary = _move_event(scene, BattleRunner.PLAYER_SLOT, 2, entry[0].id, entry[1])
		event["free"] = entry[2]
		await scene._play_move_event(event)
	AudioManagerAuto.effect_played.disconnect(listen)

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true
	return heard


func test_missile_fire_spawns_a_bolt_and_its_impact_on_arrival():
	# The one test that runs _fire_projectile for real. Every other test on
	# this scene uses animation_speed 0, which returns from the top of that
	# function before it touches anything - the gap that hid a stale
	# Projectile.new() call through five tasks of this plan.
	var save = PlayerSave.new_game("MissileFireTest", 0)
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})

	var move: Ability = MoveManagerAuto.get_move(5)  # Nuke: Missile, Krin.Magicbolt, BOOM_SLASHORANGE
	var result: MoveResult = _move_result(MoveResult.Kind.DAMAGE, MoveResult.Direction.HARM, 10.0)
	var impacts_before: int = _count_impact_effects(scene)
	# Deliberately not awaited: _fire_projectile suspends on the bolt's
	# reached_target, and the bolt has to be hand-driven from out here to
	# get there, exactly as test_projectile.gd drives it.
	scene.animation_speed = 1.0
	scene._fire_projectile(1, 2, move, result)

	var bolt: Projectile = null
	for child in scene.battlefield.get_children():
		if child is Projectile:
			bolt = child
	assert_not_null(bolt, "a real Projectile was added to the battlefield")
	var krin: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/battle/krin_settings.json"))
	assert_eq(bolt.position, scene.SLOT_POSITIONS[1] - Vector2(0, krin.get("krinBoltStartRise", NAN)), "the bolt starts over its caster's rig")
	assert_eq(bolt.clip_name, "Krin.Magicbolt", "the move's own bolt clip was threaded through")
	assert_eq(bolt.trail_color, move.visual_effect_color, "the move's own trail color was threaded through")
	assert_true(bolt.did_hit, "a DAMAGE result is a hit, not a miss")

	for i in 200:
		bolt._process(1.0 / 30.0)
		if bolt.is_queued_for_deletion():
			break
	assert_true(bolt.is_queued_for_deletion(), "the bolt reached the target and freed itself")
	assert_gt(_count_impact_effects(scene), impacts_before,
		"_fire_projectile resumed past its await and spawned the impact effect")

	scene.animation_speed = 0.0
	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# On a miss the original's bolt keeps flying past its target instead of freeing
# itself there (frame_42/DoAction_4.as:188-205), which Projectile.did_hit
# decides.
func test_a_missed_bolt_is_told_it_missed():
	GameData.current_save = PlayerSave.new_game("MissileMissTest", 0)
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	scene.animation_speed = 1.0
	# Deliberately not awaited, like the bolt test above, since nothing drives
	# this bolt to its target.
	scene._fire_projectile(1, 2, MoveManagerAuto.get_move(5), _move_result(MoveResult.Kind.MISS, MoveResult.Direction.NONE, 0.0))

	var bolts: Array = scene.battlefield.get_children().filter(func(child): return child is Projectile)
	assert_eq(bolts.size(), 1, "the bolt is out")
	assert_false(bolts[0].did_hit, "and it knows it missed")

	scene.animation_speed = 0.0
	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


func test_shock_cast_sets_colortobe_to_the_moves_own_visual_effect_color():
	var save = PlayerSave.new_game("CastTintTest", 0)
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}

	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})

	var move: Ability = MoveManagerAuto.get_move(4)  # Heal, Shock, "0x33FF00"
	var caster_visual: CharacterVisual = scene._presenters[1].get_node("Doll")
	var event: Dictionary = {
		"type": BattleRunner.EventType.MOVE, "caster_slot": 1, "target_slot": 2,
		"move_id": 4, "move_name": move.display_name,
		"caster_after_dispatch": scene._presenters[1].displayed,
		"result": _move_result(MoveResult.Kind.HEAL, MoveResult.Direction.HEAL, 10.0),
	}
	scene._play_move_event(event)  # not awaited - colortobe is set synchronously before the Shock branch's pause

	assert_eq(caster_visual.colortobe, move.visual_effect_color)
	assert_eq(caster_visual.modulate, Color.WHITE, "the doll itself is not tinted")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The original's Mouse.onMouseDown listener puts MENU[37] in the Combat text
# banner for a left-click anywhere while no Decision is open, a click that a
# button or a unit also answers included (frame_217/DoAction.as:18-27).
func test_a_click_during_the_fight_says_you_cannot_move_yet_and_one_during_a_decision_does_not():
	var scene = _battle_100_in_its_own_viewport("CannotMoveYet")
	var banner: CombatTextBanner = scene.combat_text_banner
	await wait_until(func(): return scene.decision_open, 5)
	_click(scene.get_viewport(), scene.background)
	assert_false(banner.is_up(), "a click during a Decision shows nothing")

	_click(scene.get_viewport(), scene.get_node("BottomBar/PassButton"))
	assert_false(scene.decision_open, "sanity: the pass closed the Decision")
	assert_false(banner.is_up(), "the pass's own click came during the Decision")
	_click(scene.get_viewport(), scene._presenters[2].hit_area)
	assert_true(banner.is_up(), "a click on a unit during the fight puts the banner up")
	assert_eq(
		banner.label.text,
		"You cannot move yet. Please wait until the 'ring' is blue, then click on a target."
	)

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The listener's bare play() leaves a KrinCombatText that is already playing
# alone, so a second click neither restarts the banner nor keeps it up past
# the end of the run the first click started.
func test_a_second_click_while_the_banner_is_up_changes_nothing():
	var scene = _battle_100_in_its_own_viewport("CannotMoveYetTwice")
	var banner: CombatTextBanner = scene.combat_text_banner
	banner.set_process(false)
	await wait_until(func(): return scene.decision_open, 5)
	_click(scene.get_viewport(), scene.get_node("BottomBar/PassButton"))
	_click(scene.get_viewport(), scene.background)
	assert_true(banner.is_up(), "sanity: the first click put the banner up")

	banner.advance(100.5 / 30.0)
	_click(scene.get_viewport(), scene.background)
	banner.advance(35.0 / 30.0)
	assert_false(banner.is_up(), "the banner ends when the first click's run does")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The original's click listener comes with the battle frame
# (frame_217/DoAction.as:18-27), which loads after the Cutscene. So a click while
# the Cutscene plays, such as one on its SKIP button, puts nothing in the Combat
# text banner, and clicks count again once the clip has ended.
func test_a_click_during_the_cutscene_leaves_the_banner_down():
	var scene = _battle_100_in_its_own_viewport("CannotMoveYetInTheCutscene", {"cutscene_before": "CS_INTRO2"})
	var cutscene: CutscenePlayer = scene.get_node_or_null("CutscenePlayer")
	assert_not_null(cutscene, "the Cutscene is playing")
	_click(scene.get_viewport(), scene.background)
	assert_false(scene.combat_text_banner.is_up(), "a click during the Cutscene shows nothing")

	if cutscene != null:
		cutscene.video.finished.emit()
	await wait_until(func(): return scene.decision_open, 5)
	_click(scene.get_viewport(), scene.get_node("BottomBar/PassButton"))
	_click(scene.get_viewport(), scene._presenters[2].hit_area)
	assert_true(scene.combat_text_banner.is_up(), "and a click during the fight after it does")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# SKIP ends a pre-fight Cutscene as the clip's own end does, because the original's
# SKIP releases to the same gotoSceneKrin, so the fight starts. The click that
# presses it comes while the Cutscene plays, so it leaves the banner down too.
func test_skip_on_a_pre_fight_cutscene_starts_the_fight():
	var scene = _battle_100_in_its_own_viewport("SkipPreFight", {"cutscene_before": "CS_INTRO2"})
	var cutscene: CutscenePlayer = scene.get_node_or_null("CutscenePlayer")
	assert_not_null(cutscene, "the Cutscene is playing")
	assert_false(scene.decision_open, "the fight waits for it")
	if cutscene != null:
		_click(scene.get_viewport(), cutscene.skip_button)

	await wait_until(func(): return scene.decision_open, 5)
	assert_true(scene.decision_open, "SKIP goes on to the fight, whose first half-turn opens a Decision")
	assert_false(scene.combat_text_banner.is_up(), "and its click shows nothing")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


func test_a_click_after_the_battle_has_ended_leaves_the_banner_down():
	var scene = _battle_100_in_its_own_viewport("CannotMoveYetAfterTheEnd")
	scene.runner.win_condition = BattleRunner.Outcome.WIN
	await wait_for_signal(scene.battle_finished, 5)
	_click(scene.get_viewport(), scene.background)
	assert_false(scene.combat_text_banner.is_up(), "the banner stays down")

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The original's listener still shows MENU[37] once winCondition is set
# (frame_217/DoAction.as:21), but the port shows nothing from the moment the
# half-turn that decides the battle has run, while its replay is still playing.
# A move against a stunned target always hits, so the player's move kills the
# guard on 1 life and wins. The replay runs at full speed so the click lands
# during it.
func test_a_click_while_the_deciding_half_turn_plays_leaves_the_banner_down():
	var scene = _battle_100_in_its_own_viewport("CannotMoveYetWhileDeciding")
	await wait_until(func(): return scene.decision_open, 5)
	var guard: CombatUnit = scene.units[2]
	guard.stun = 1.0
	guard.life_n = 1.0
	scene.animation_speed = 1.0
	watch_signals(scene)
	_pick_the_first_move_on_the_enemy(scene)
	var decided: bool = await wait_until(func(): return scene.runner.is_over(), 5)
	assert_true(decided, "sanity: the player's move decided the battle")

	_click(scene.get_viewport(), scene.background)
	assert_signal_not_emitted(scene, "battle_finished", "sanity: the click came before the battle finished")
	assert_false(scene.combat_text_banner.is_up(), "the banner stays down")

	scene.animation_speed = 0.0
	await wait_for_signal(scene.battle_finished, 5)
	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# Battle 100 at animation_speed 0, so nothing but the test moves its hall and
# fighters. The player is in slot 1 and the Prison Guard in slot 2.
func _battle_100_for_the_camera(roster: Array = []) -> Control:
	var save: PlayerSave = PlayerSave.new_game("Camera", 0)
	if not roster.is_empty():
		save.party_roster = roster
	GameData.current_save = save
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}
	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	return scene


# Plays the player's move `move_id` on the Prison Guard, then steps the
# BATTLESCREEN clip one SWF frame at a time and returns, for each frame, the
# transform the player sees the fighters through.
func _screen_after_dispatch(scene: Control, move_id: int, frames: int) -> Array[Transform2D]:
	await scene._play_move_event(_move_event(scene, BattleRunner.PLAYER_SLOT, 2, move_id, _move_result(MoveResult.Kind.DAMAGE, MoveResult.Direction.HARM, 10.0)))
	var seen: Array[Transform2D] = []
	for frame in frames:
		scene.battle_screen_clip.advance_frame()
		seen.append(scene.battlefield.get_global_transform())
	return seen


# GridZoomer, DefineSprite 3419, steps on the frame after its KrinZoomPlay label
# with zoomPoint counting down from zoomTime, 9, and each step moves the screen
# zoomPoint / zoomFactor, 70ths, of the way to the point the conductor gave it,
# so it gets 45/70 of the way there. Its scale grows by scaleChange, 30%, times
# the same share. After the last step in it holds for _root.zoomPause frames,
# then steps back out the same way and snaps back to where BATTLESCREEN rests
# (frame_217/PlaceObject2_3419_332 onClipEvent(load), and DefineSprite_3419's
# frames 2, 4 and 6). Its first step comes on the second frame after Dispatch,
# because Dispatch sends it to KrinZoomGo, frame 2, and its step is on frame 4.
const ZOOM_IN_SEVENTIETHS: Array = [9, 17, 24, 30, 35, 39, 42, 44, 45]
const ZOOM_OUT_SEVENTIETHS: Array = [36, 28, 21, 15, 10, 6, 3, 1, 0]


# Each frame's scale for a zoom that holds for `hold` frames, from the frame
# after Dispatch to two frames after the zoom is back at rest.
func _zoom_scales(hold: int) -> Array:
	var seventieths: Array = [0] + ZOOM_IN_SEVENTIETHS
	for frame in hold:
		seventieths.append(45)
	seventieths.append_array(ZOOM_OUT_SEVENTIETHS + [0, 0])
	return seventieths.map(func(share): return 1.0 + 0.3 * share / 70.0)


# The conductor aims the zoom at the target's rig: its x plus half its width and
# its y plus half its height, measured from where BATTLESCREEN rests. Each move
# type's zoom sets zoomPointX to that x times the type's factor, plus its
# center's x, sets zoomPointY the same way, and holds for the type's hold.
# battle_screen_motion.json has those from the conductor, lines 419-428 and
# 455-462, and from krinMelee in frame_42/DoAction_4.as:58-65. GridZoomer grows
# the scale by 30% of the share, so a Shock's factor of -0.3 grows the screen
# around that point, which stays put but for 3.5 px down at the peak, since the
# conductor aims at y 300 and BATTLESCREEN rests at 294.5. A factor of -0.4 also
# pulls it 6.4% of the way toward where BATTLESCREEN rests. A Shock also shakes
# the screen, which puts it 0.8 px lower on the peak's first frame. Flash drops
# a fraction of a twip on each step of either, up to 0.45 px over the zoom's 9
# steps in and 0.15 px over the shake.
func test_each_move_type_zooms_toward_its_target_for_9_frames_its_hold_and_9_more():
	var moves: Dictionary = {
		14: {"type": "Shock", "shaken": SHAKE_OFFSETS[9]},  # Move 14 is Death Sentence.
		5: {"type": "Missile", "shaken": 0.0},  # Move 5 is Nuke.
		1: {"type": "Melee", "shaken": 0.0},  # Move 1 is Leading Strike.
	}
	for move_id in moves:
		var expected: Dictionary = moves[move_id]
		var zoom: Dictionary = BattleScreenClip.motion()["zooms"][expected["type"]]
		assert_eq(MoveManagerAuto.get_move(move_id).attack_animation_type, expected["type"], "sanity: move %d" % move_id)
		var scene: Control = _battle_100_for_the_camera()
		var target: FighterPresenter = scene._presenters[2]
		var anchor: Vector2 = target.rig_position() + target.rig_size() / 2.0
		var scales: Array = _zoom_scales(int(zoom["hold"]))
		var seen: Array[Transform2D] = await _screen_after_dispatch(scene, move_id, scales.size())
		for frame in scales.size():
			assert_almost_eq(seen[frame].get_scale().x, scales[frame], 0.00001, "%s frame %d" % [expected["type"], frame + 1])
		assert_eq(seen[-1], Transform2D.IDENTITY, "a %s's zoom ends back at rest" % expected["type"])
		var at_peak: Vector2 = seen[ZOOM_IN_SEVENTIETHS.size()] * anchor
		var share: float = 45.0 / 70.0
		var rest: Vector2 = scene.battle_screen_clip.rest
		var center := Vector2(float(zoom["center"]["x"]), float(zoom["center"]["y"]))
		var pulled: Vector2 = share * (0.3 + float(zoom["factor"])) * (anchor - rest)
		var aimed: Vector2 = share * (center - rest) + Vector2(0, expected["shaken"])
		assert_almost_eq(at_peak, anchor + aimed + pulled, Vector2(0.6, 0.6),
			"a %s zooms toward the Prison Guard" % expected["type"])
		GameData.current_save = null
		ZoneManager.auto_switch_scenes = true


# GridShaker, DefineSprite 3420, plays from the stop on its frame 1. Its frame 2
# moves _y down by half of shakeValue, 8. Then a frame moves it up by
# shakeValue and the next down by it, each taking shakeMinus, 0.8, off it,
# until shakeValue runs out, and the last adds back the 0.9 px that Flash drops
# along the way (frame_217/PlaceObject2_3420_330 onClipEvent(load), and
# DefineSprite_3420's frames 2, 4 and 5). This is how far that puts the screen
# below where it would be on each frame after Dispatch.
const SHAKE_OFFSETS: Array = [4.0, 4.0, -4.0, 3.2, -3.2, 2.4, -2.4, 1.6, -1.6, 0.8, -0.8, 0.0, 0.0, 0.0, 0.0]
# An id no move in the game has, for a copy of a move that a test changes.
const TEST_MOVE_ID: int = 99999


# The conductor plays GridShaker with a Shock whose speed modifier, mAry1[9],
# is 0 or more (line 464), which is every Shock in the game. A copy of the same
# Shock with a speed modifier below 0 gives the zoom without the shake. Both
# drop fractions of a twip from _y on each step, so they can drift up to three
# twips, 0.15 px, apart over the shake, which a simulation of the two clips at
# 40,000 target heights measured.
func test_a_shock_with_a_speed_modifier_of_0_or_more_shakes_the_screen():
	var shock: Ability = MoveManagerAuto.get_move(14)  # Move 14 is Death Sentence.
	assert_eq(shock.combat_speed_modifier, 1.0, "sanity: Death Sentence's speed modifier")
	var unshaken: Ability = shock.duplicate()
	unshaken.id = TEST_MOVE_ID
	unshaken.combat_speed_modifier = -1.0
	MoveManagerAuto.moves_by_id[unshaken.id] = unshaken
	var shaken: Array[Transform2D] = await _screen_after_dispatch(_battle_100_for_the_camera(), shock.id, SHAKE_OFFSETS.size())
	var still: Array[Transform2D] = await _screen_after_dispatch(_battle_100_for_the_camera(), unshaken.id, SHAKE_OFFSETS.size())
	MoveManagerAuto.moves_by_id.erase(unshaken.id)
	for frame in SHAKE_OFFSETS.size():
		assert_almost_eq(shaken[frame].origin.y - still[frame].origin.y, SHAKE_OFFSETS[frame], 0.16, "frame %d" % (frame + 1))
	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# The conductor zooms toward a Missile's target only when the Missile hits one
# target, mAry2[20] (line 419). No move in the game hits every enemy, so this
# plays a copy of Nuke that does.
func test_a_missile_that_hits_every_enemy_does_not_zoom():
	var every_enemy: Ability = MoveManagerAuto.get_move(5).duplicate()  # Move 5 is Nuke.
	every_enemy.id = TEST_MOVE_ID
	every_enemy.hits_all_enemies = true
	MoveManagerAuto.moves_by_id[every_enemy.id] = every_enemy
	var seen: Array[Transform2D] = await _screen_after_dispatch(_battle_100_for_the_camera(), every_enemy.id, 30)
	MoveManagerAuto.moves_by_id.erase(every_enemy.id)
	assert_eq(seen.filter(func(frame): return frame != Transform2D.IDENTITY), [])
	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# A Melee move's zoom is still stepping out 45 frames after its Dispatch, when
# the next move can start one of its own. GridZoomer's last step puts _x and _y
# back where BATTLESCREEN rests, but the original leaves the scale to come back
# by itself, so the second zoom ends on the scale the first had when it was cut
# off, and the screen stays zoomed (DefineSprite_3419/frame_4). The port puts
# the scale back too, as ADR 0005 lists.
func test_a_zoom_that_starts_before_the_last_one_ends_still_ends_at_rest():
	var scene: Control = _battle_100_for_the_camera()
	await _screen_after_dispatch(scene, 1, 45)  # Move 1 is Leading Strike.
	var seen: Array[Transform2D] = await _screen_after_dispatch(scene, 14, 30)  # Move 14 is Death Sentence.
	assert_eq(seen[-1], Transform2D.IDENTITY)
	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# Plays move `move_id` by the fighter in `caster_slot` on the Prison Guard with
# a result that is, or is not, a crit. It returns what the screen showed on each
# of the shake's frames after the result, and every effect that started.
func _crit_played(caster_slot: int, move_id: int, kind: MoveResult.Kind, critical: bool, shield_blocked: bool = false) -> Dictionary:
	var without_its_own_shake: Ability = MoveManagerAuto.get_move(move_id).duplicate()
	without_its_own_shake.id = TEST_MOVE_ID
	without_its_own_shake.combat_speed_modifier = -1.0
	MoveManagerAuto.moves_by_id[TEST_MOVE_ID] = without_its_own_shake
	var scene: Control = _battle_100_for_the_camera([0, 1, 2, -1, -1, -1])
	var result: MoveResult = _move_result(kind, MoveResult.Direction.HEAL if kind == MoveResult.Kind.HEAL else MoveResult.Direction.HARM, 10.0)
	result.critical = critical
	result.shield_took_all = shield_blocked
	var heard: Array = []
	var listen: Callable = func(cue: String): heard.append(cue)
	AudioManagerAuto.effect_played.connect(listen)
	await scene._play_move_event(_move_event(scene, caster_slot, 2, TEST_MOVE_ID, result))
	AudioManagerAuto.effect_played.disconnect(listen)
	MoveManagerAuto.moves_by_id.erase(TEST_MOVE_ID)
	var seen: Array[float] = []
	for frame in SHAKE_OFFSETS.size():
		scene.battle_screen_clip.advance_frame()
		seen.append(scene.battlefield.get_global_transform().origin.y)
	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true
	return {"heard": heard, "seen": seen}


# executeMove plays GridShaker on a crit of a damage move and of a heal, with
# no check of KrinSettings.SFX (frame_42/DoAction_8.as:30 and 160). Moves 1 and
# 4 are Leading Strike, a Melee damage move, and Heal.
func test_a_damage_crit_and_a_heal_crit_each_shake_the_screen():
	var plays: Dictionary = {1: MoveResult.Kind.DAMAGE, 4: MoveResult.Kind.HEAL}
	for move_id in plays:
		var crit: Dictionary = await _crit_played(BattleRunner.PLAYER_SLOT, move_id, plays[move_id], true)
		var plain: Dictionary = await _crit_played(BattleRunner.PLAYER_SLOT, move_id, plays[move_id], false)
		for frame in SHAKE_OFFSETS.size():
			assert_almost_eq(crit["seen"][frame] - plain["seen"][frame], SHAKE_OFFSETS[frame], 0.16, "move %d frame %d" % [move_id, frame + 1])


# Only a damage crit plays the voice, and only when its caster is Veradux, slot
# 3 in battle 100, or Roald, slot 5 (frame_42/DoAction_8.as:36-43). A heal crit
# plays neither (lines 158-161).
func test_a_damage_crit_by_veradux_or_roald_plays_their_angry_voice():
	var casters: Dictionary = {3: "Angry_Dux", 5: "Angry_Roald"}
	for slot in casters:
		var name: String = {3: "Veradux", 5: "Roald"}[slot]
		var crit: Dictionary = await _crit_played(slot, 1, MoveResult.Kind.DAMAGE, true)
		assert_has(crit["heard"], casters[slot], "a crit by %s" % name)
		for other in casters.values().filter(func(cue): return cue != casters[slot]):
			assert_does_not_have(crit["heard"], other, "a crit by %s plays no other voice" % name)
		var plain: Dictionary = await _crit_played(slot, 1, MoveResult.Kind.DAMAGE, false)
		assert_does_not_have(plain["heard"], casters[slot], "a hit by %s that is no crit" % name)
		var heal: Dictionary = await _crit_played(slot, 4, MoveResult.Kind.HEAL, true)
		assert_does_not_have(heal["heard"], casters[slot], "a heal crit by %s" % name)
	var sonny: Dictionary = await _crit_played(BattleRunner.PLAYER_SLOT, 1, MoveResult.Kind.DAMAGE, true)
	assert_does_not_have(sonny["heard"], "Angry_Dux", "a crit by Sonny")
	assert_does_not_have(sonny["heard"], "Angry_Roald", "a crit by Sonny")


# A crit has already shaken the screen and played the voice when the Shield
# check blocks the hit (frame_42/DoAction_8.as:28-43 before line 70).
func test_a_crit_that_the_shield_blocks_still_shakes_and_plays_the_voice():
	var crit: Dictionary = await _crit_played(3, 1, MoveResult.Kind.DAMAGE, true, true)
	var plain: Dictionary = await _crit_played(3, 1, MoveResult.Kind.DAMAGE, false, true)
	assert_has(crit["heard"], "Angry_Dux")
	for frame in SHAKE_OFFSETS.size():
		assert_almost_eq(crit["seen"][frame] - plain["seen"][frame], SHAKE_OFFSETS[frame], 0.16, "frame %d" % (frame + 1))


# KrinNumberShow attaches every Floating number to BATTLESCREEN
# (frame_42/DoAction_7.as:37), so a number zooms and shakes with the fighters.
# Death Sentence is a Shock, so it both zooms and shakes the screen.
func test_a_floating_number_zooms_and_shakes_with_the_fighters():
	var scene: Control = _battle_100_for_the_camera()
	await scene._play_move_event(_damage_event(scene, BattleRunner.PLAYER_SLOT, 2, MoveManagerAuto.get_move(14), 10.0))  # Move 14 is Death Sentence.
	assert_eq(_floating_texts(scene), ["10"], "sanity: the hit's number shows")
	var screen_moved: bool = false
	var frames_apart: Array = []
	for frame in SHAKE_OFFSETS.size():
		scene.battle_screen_clip.advance_frame()
		var fighters: Transform2D = scene.battlefield.get_global_transform()
		screen_moved = screen_moved or fighters != Transform2D.IDENTITY
		if scene.floating_numbers.get_global_transform() != fighters:
			frames_apart.append(frame + 1)
	assert_true(screen_moved, "sanity: the screen zooms and shakes")
	assert_eq(frames_apart, [], "the number moves with the fighters on every frame")
	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true


# Returns the controls under `point` that take the mouse, in the order Godot draws
# them, so the last one is the one the mouse reaches.
func _mouse_takers_at(node: Node, point: Vector2) -> Array:
	var found: Array = []
	if node is Control and node.visible and node.mouse_filter != Control.MOUSE_FILTER_IGNORE and node.get_global_rect().has_point(point):
		found.append(node)
	for child in node.get_children():
		if child is CanvasItem and not child.visible:
			continue
		found.append_array(_mouse_takers_at(child, point))
	return found


# A buff icon opens its tooltip only when the mouse reaches it, so no control that
# takes the mouse may be drawn over it. A headless run has no mouse, so this finds
# the controls over the icon's center and not the mouse's own pick.
func test_no_control_that_takes_the_mouse_covers_a_buff_icon_on_either_side():
	GameData.current_save = PlayerSave.new_game("BuffHover", 0)
	ZoneManager.auto_switch_scenes = false
	ZoneManager.pending_battle = {}
	var scene = add_child_autofree(BattleSceneRes.instantiate())
	scene.animation_speed = 0.0
	scene.start_battle({"battle_id": 100, "is_story_progress": true, "is_boss": false, "train_cap": 9})
	var buff: Buff = BuffManagerAuto.get_buff_by_name("TIEDYE")
	for slot in [BattleRunner.PLAYER_SLOT, 2]:
		var bar: StatusBar = scene.top_status_bar.bar_for_slot(slot)
		bar.refresh_buffs([{"cd": 3, "buff_id": buff.id, "buff_value": 0.0, "shield_buff_value": 0.0}], {buff.id: buff})
		var icon: Control = bar.buff_row.get_child(0)
		var takers: Array = _mouse_takers_at(scene, icon.get_global_rect().get_center())
		assert_eq(takers.back() if not takers.is_empty() else null, icon, "slot %d's icon is the last control under its center that takes the mouse" % slot)

	GameData.current_save = null
	ZoneManager.auto_switch_scenes = true
