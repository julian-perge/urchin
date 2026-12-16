extends GutTest

const BannerScene: PackedScene = preload("res://scenes/ui/achievement_banner.tscn")
const THE_TAPE: int = 0
const LEGEND: int = 4
const SWF_FRAME_SECONDS: float = 1.0 / 30.0

var _banner: AchievementBanner


func before_each() -> void:
	_banner = add_child_autofree(BannerScene.instantiate())
	_banner.set_process(false)


func _step(frames: int) -> void:
	for i in frames:
		_banner.advance(SWF_FRAME_SECONDS)


func _plate() -> Control:
	return _banner.get_node("Plate")


func _art() -> TextureRect:
	return _banner.get_node("Plate/Art")


func test_it_waits_unseen_until_an_achievement() -> void:
	assert_false(_banner.visible)
	_step(100)
	assert_false(_banner.visible)


func test_it_names_the_achievement_where_the_hub_frame_places_it() -> void:
	_banner.show_achievement(LEGEND)
	assert_true(_banner.visible)
	assert_eq(_banner.position, Vector2(400, 97.5))
	assert_eq((_banner.get_node("Plate/Title") as Label).text, "New Achievement!")
	assert_eq((_banner.get_node("Plate/Name") as Label).text, "Legend")


func test_it_shrinks_blinks_white_three_times_and_slides_up_over_70_frames() -> void:
	_banner.show_achievement(THE_TAPE)
	assert_almost_eq(_plate().scale.x, 1.2951, 0.0001, "frame 2")
	_step(5)
	assert_eq(_plate().scale, Vector2.ONE, "frame 7")
	assert_eq(_plate().position, Vector2(-1.95, -6.1), "frame 7")

	var white_frames: Array[int] = []
	for frame in range(8, 58):
		_step(1)
		if _art().texture == AchievementBanner.WHITE_PLATE:
			white_frames.append(frame)
	assert_eq(white_frames, [9, 11, 13])
	assert_almost_eq(_plate().position.y, -6.1, 0.001, "frame 57 still holds")

	_step(13)
	assert_almost_eq(_plate().position.y, -196.1, 0.001, "frame 70")
	assert_true(_banner.visible)
	_step(1)
	assert_false(_banner.visible, "the clip is back on its first frame")


func test_a_second_achievement_starts_it_over() -> void:
	_banner.show_achievement(THE_TAPE)
	_step(60)
	_banner.show_achievement(LEGEND)
	assert_almost_eq(_plate().scale.x, 1.2951, 0.0001)
	assert_eq((_banner.get_node("Plate/Name") as Label).text, "Legend")
