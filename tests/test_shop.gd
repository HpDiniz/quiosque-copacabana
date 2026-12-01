extends GutTest

func test_buy_speed() -> void:
	var shop = load("res://scripts/ui/Shop.gd").new()
	add_child_autofree(shop)
	var btn := Button.new()
	add_child_autofree(btn)
	GameState.purchased_upgrades = []
	GameState.coins = 500
	shop._buy({"id":"velocidade","cost":150,"effect":"speed","value":0.2}, btn)
	assert_eq(GameState.coins, 350)
	assert_true(GameState.purchased_upgrades.has("velocidade"))
	assert_lt(Economy.production_time("agua_coco", 1), 4.0)
	# second buy should not charge
	shop._buy({"id":"velocidade","cost":150,"effect":"speed","value":0.2}, btn)
	assert_eq(GameState.coins, 350)

func test_expand() -> void:
	var shop = load("res://scripts/ui/Shop.gd").new()
	add_child_autofree(shop)
	var btn := Button.new()
	add_child_autofree(btn)
	GameState.expansion_bought = false
	GameState.expansions = []
	GameState.coins = 1000
	shop._expand(btn)
	assert_true(GameState.expansion_bought)
	assert_eq(GameState.coins, 700)
	# second attempt
	shop._expand(btn)
	assert_eq(GameState.coins, 700)
	assert_true(GameState.expansion_bought)
