extends GutTest


func test_the_title_bar_is_grey() -> void:
	assert_eq(TooltipTheme.BG_HEADER, Color8(170, 170, 170, 217))


func test_the_cost_bar_is_the_title_grey_with_less_red_and_green() -> void:
	assert_eq(TooltipTheme.BG_COST, Color8(139, 164, 170, 217))


func test_the_body_is_black() -> void:
	assert_eq(TooltipTheme.BG_BODY, Color8(0, 0, 0, 230))


func test_the_next_rank_bar_is_dark_purple() -> void:
	assert_eq(TooltipTheme.BG_NEXT_RANK, Color8(50, 40, 53, 230))


func test_a_rare_items_gloss_is_the_gradient_clamped_after_its_add_terms() -> void:
	var stops: Array = TooltipTheme.gloss_stops([86, 0, -164])
	assert_eq(stops.map(func(stop): return stop[1]), [
		Color8(255, 255, 91, 255), Color8(255, 170, 6, 217), Color8(255, 255, 91, 217), Color8(255, 255, 91, 255),
	])
