extends RefCounted
# ServerRules: authoritative rules shared by the local mock and the SQL functions.
# Values mirror resources/data/*.json. Never trust a value sent by the client.

const PRODUCTS := {
	"agua_coco": {"sell_price": 8, "input_cost": 2, "xp_reward": 2, "unlock_level": 1},
	"acai": {"sell_price": 12, "input_cost": 4, "xp_reward": 3, "unlock_level": 2},
	"pastel": {"sell_price": 15, "input_cost": 5, "xp_reward": 4, "unlock_level": 3},
	"mate": {"sell_price": 6, "input_cost": 1, "xp_reward": 1, "unlock_level": 1},
}

const RECIPES := {
	"agua_coco": 4.0,
	"acai": 6.0,
	"pastel": 8.0,
	"mate": 3.0,
}

const STATIONS := {
	"balcao": {"base_cost": 0, "unlock_level": 1},
	"cozinha1": {"base_cost": 200, "unlock_level": 1},
	"cozinha2": {"base_cost": 500, "unlock_level": 3},
	"cozinha3": {"base_cost": 1200, "unlock_level": 5},
	"cozinha4": {"base_cost": 1500, "unlock_level": 3},
}

const EXPANSIONS := {
	"salao": {"cost": 300, "requires": [], "min_level": 1, "capacity": 2, "adds_station": ""},
	"cozinha_extra": {"cost": 800, "requires": ["salao"], "min_level": 3,
		"capacity": 1, "adds_station": "cozinha4"},
	"varanda": {"cost": 600, "requires": ["salao"], "min_level": 2,
		"capacity": 2, "adds_station": ""},
}

const ALLOWED_CUSTOMER_MULTS := [1.0, 1.2]
const HELP_ACTIONS := ["prep", "accelerate", "serve", "bonus"]
const HELP_COOLDOWN_MS := 60000
const MAX_LEVEL := 50
const PRODUCTION_TOLERANCE_SEC := 0.05


static func expansion(expansion_id: String) -> Dictionary:
	return EXPANSIONS.get(expansion_id, {})


# Returns "" when the purchase is allowed, otherwise the rejection reason.
static func expansion_allowed(expansion_id: String, owned: Array, level: int,
		claimed_cost: int, balance: int) -> String:
	var e := expansion(expansion_id)
	if e.is_empty():
		return "unknown_expansion"
	if owned.has(expansion_id):
		return "already_owned"
	if level < int(e.get("min_level", 1)):
		return "level_too_low"
	for req in e.get("requires", []):
		if not owned.has(str(req)):
			return "prerequisite_missing"
	if claimed_cost != int(e["cost"]):
		return "cost_mismatch"
	if balance < int(e["cost"]):
		return "insufficient_balance"
	return ""


static func product(product_id: String) -> Dictionary:
	return PRODUCTS.get(product_id, {})


static func station(station_id: String) -> Dictionary:
	return STATIONS.get(station_id, {})


static func canonical_multiplier(value: float) -> float:
	for m in ALLOWED_CUSTOMER_MULTS:
		if is_equal_approx(float(m), value):
			return float(m)
	return -1.0


static func sale_quote(product_id: String, customer_mult: float) -> Dictionary:
	var p := product(product_id)
	if p.is_empty():
		return {}
	var mult := canonical_multiplier(customer_mult)
	if mult < 0.0:
		return {}
	return {
		"product_id": product_id,
		"price": int(floor(float(p["sell_price"]) * mult)),
		"xp": int(p["xp_reward"]),
		"multiplier": mult,
	}


static func production_time(product_id: String, station_level: int, upgrades: Array) -> float:
	if not RECIPES.has(product_id):
		return -1.0
	var level := maxi(station_level, 1)
	var mult := 1.0 + (level - 1) * 0.2
	if upgrades.has("velocidade"):
		mult *= 1.2
	return float(RECIPES[product_id]) / mult


static func station_upgrade_cost(station_id: String, current_level: int) -> int:
	var s := station(station_id)
	if s.is_empty():
		return 0
	var base := int(s.get("base_cost", 0))
	if base <= 0:
		base = 100
	return base * maxi(current_level, 1)


static func station_upgrade_allowed(station_id: String, claimed_cost: int, balance: int, current_level: int) -> String:
	var expected := station_upgrade_cost(station_id, current_level)
	if expected <= 0:
		return "unknown_station"
	if claimed_cost != expected:
		return "cost_mismatch"
	if balance < expected:
		return "insufficient_balance"
	return ""


static func max_score(level: int, play_seconds: float) -> int:
	# Generous ceiling: a level can add 120 points and play time 2 points/second.
	return maxi(level, 1) * 120 + int(maxf(play_seconds, 0.0) * 2.0)


static func score_allowed(score: int, level: int, play_seconds: float) -> String:
	if score < 0:
		return "negative_score"
	if score > max_score(level, play_seconds):
		return "score_above_ceiling"
	return ""


static func help_allowed(action_type: String) -> bool:
	return HELP_ACTIONS.has(action_type)
