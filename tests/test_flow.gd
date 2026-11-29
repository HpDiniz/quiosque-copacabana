extends GutTest

func test_production_to_sale_flow() -> void:
	GameState.inventory = {}
	GameState.coins = 0
	GameState.xp = 0
	# simulate production result
	GameState.inventory["agua_coco"] = 1
	var price := Economy.sell_price("agua_coco")
	GameState.add_coins(price)
	GameState.add_xp(Economy.xp_reward("agua_coco"))
	assert_eq(GameState.coins, price)
	assert_eq(GameState.xp, Economy.xp_reward("agua_coco"))

func test_save_restore() -> void:
	GameState.coins = 42
	GameState.xp = 7
	var d := GameState.get_state_dict()
	GameState.coins = 0
	GameState.apply_state(d)
	assert_eq(GameState.coins, 42)
	assert_eq(GameState.xp, 7)
