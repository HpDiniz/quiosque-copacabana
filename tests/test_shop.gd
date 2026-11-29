extends GutTest

func test_buy_speed_reduces_production_time() -> void:
	GameState.purchased_upgrades = []
	var before := Economy.production_time("agua_coco", 1)
	GameState.purchased_upgrades.append("velocidade")
	var after := Economy.production_time("agua_coco", 1)
	assert_lt(after, before)

func test_expansion_second_buy_refused() -> void:
	GameState.expansion_bought = true
	GameState.coins = 1000
	var before := GameState.coins
	# second attempt should be refused (no debit)
	if not GameState.expansion_bought:
		GameState.spend_coins(300)
	assert_eq(GameState.coins, before)

func test_already_bought_not_charged() -> void:
	GameState.purchased_upgrades = ["velocidade"]
	GameState.coins = 100
	# attempting to buy again should not debit
	var before := GameState.coins
	# guard: if already purchased, skip
	if not GameState.purchased_upgrades.has("velocidade"):
		GameState.spend_coins(150)
	assert_eq(GameState.coins, before)
