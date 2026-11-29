extends Node
# Economy: pure functions for coins/xp calculations. Testable.

static func sell_price(product_id: String) -> int:
	var p := Content.find_product(product_id)
	return int(p.get("sell_price", 0))

static func input_cost(product_id: String) -> int:
	var p := Content.find_product(product_id)
	return int(p.get("input_cost", 0))

static func profit(product_id: String) -> int:
	return sell_price(product_id) - input_cost(product_id)

static func xp_reward(product_id: String) -> int:
	var p := Content.find_product(product_id)
	return int(p.get("xp_reward", 1))

static func station_speed_multiplier(level: int) -> float:
	return 1.0 + (level - 1) * 0.2

static func production_time(product_id: String, station_level: int) -> float:
	var r := Content.find_recipe(product_id)
	var base := float(r.get("base_time", 5.0))
	var mult := station_speed_multiplier(station_level)
	if GameState.purchased_upgrades.has("velocidade"):
		mult *= 1.2
	return base / mult
