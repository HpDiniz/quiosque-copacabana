extends GutTest

func test_profit() -> void:
	assert_eq(Economy.profit("agua_coco"), 6)

func test_production_time() -> void:
	GameState.purchased_upgrades = []
	assert_almost_eq(Economy.production_time("agua_coco", 1), 4.0, 0.01)

func test_xp_level() -> void:
	assert_eq(Progression.level_for_xp(0), 1)
	assert_gt(Progression.level_for_xp(1000), 1)
