extends Node

signal state_changed
signal coins_changed(value: int)
signal xp_changed(value: int)
signal level_changed(value: int)
signal avatar_changed(variant_id: String, expression_id: String)

const SAVE_PATH := "user://save.json"
const AVATAR_VARIANTS := ["local", "tourist"]
const AVATAR_STATES := ["neutral", "happy", "thinking"]

var player_id: String = ""
var display_name: String = "Jogador"
var coins: int = 100
var xp: int = 0
var level: int = 1
var theme: String = "amarelo"

# inventory: product_id -> count
var inventory: Dictionary = {}
# kitchen stations: station_id -> {level:int, queue:Array}
var stations: Dictionary = {}
# unlocked ids
var unlocked_products: Array = ["agua_coco"]
var unlocked_stations: Array = ["balcao"]
var purchased_upgrades: Array = []
var equipped_assets: Dictionary = {}
var expansion_bought: bool = false
# Purchased expansion ids (persisted). `expansion_bought` stays as a legacy
# alias so older saves and screens keep working.
var expansions: Array = []
# Isometric grid model. `placements` shares the model dictionary so callers can
# keep using GameState.placements while the model stays the single source of truth.
const GridPlacementScript = preload("res://scripts/system/GridPlacement.gd")
var grid = GridPlacementScript.new()
var placements: Dictionary = grid.placements
# Stored construction furniture: furniture_id -> count.
var furniture_inventory: Dictionary = {}
const BASE_CUSTOMER_CAPACITY := 4
var avatar_variant: String = "local"
var avatar_state: String = "neutral"
var theme_color_node: Node = null
var last_save_ts: int = 0
var _avatar_timer: Timer

func _ready() -> void:
	_avatar_timer = Timer.new()
	_avatar_timer.one_shot = true
	_avatar_timer.timeout.connect(_on_avatar_timeout)
	add_child(_avatar_timer)
	load_local()

func add_coins(n: int) -> void:
	coins += n
	coins_changed.emit(coins)
	_mark_dirty()

func spend_coins(n: int) -> bool:
	if coins < n: return false
	coins -= n
	coins_changed.emit(coins)
	_mark_dirty()
	return true

func set_display_name(n: String) -> void:
	display_name = n
	_mark_dirty()

func add_inventory(product_id: String, amount: int = 1) -> void:
	inventory[product_id] = int(inventory.get(product_id, 0)) + amount
	_mark_dirty()

func remove_inventory(product_id: String, amount: int = 1) -> bool:
	if int(inventory.get(product_id, 0)) < amount:
		return false
	inventory[product_id] = int(inventory.get(product_id, 0)) - amount
	_mark_dirty()
	return true

# --- construction furniture inventory ----------------------------------

func add_furniture_item(furniture_id: String, amount: int = 1) -> void:
	if furniture_id == "" or amount <= 0:
		return
	furniture_inventory[furniture_id] = int(furniture_inventory.get(furniture_id, 0)) + amount
	_mark_dirty()

func take_furniture_item(furniture_id: String, amount: int = 1) -> bool:
	if int(furniture_inventory.get(furniture_id, 0)) < amount:
		return false
	var left := int(furniture_inventory.get(furniture_id, 0)) - amount
	if left > 0:
		furniture_inventory[furniture_id] = left
	else:
		furniture_inventory.erase(furniture_id)
	_mark_dirty()
	return true

func furniture_count(furniture_id: String) -> int:
	return int(furniture_inventory.get(furniture_id, 0))

# Number of instances of a definition currently placed on the grid ("em uso").
func furniture_in_use(furniture_id: String) -> int:
	var total := 0
	for data in grid.placements.values():
		if typeof(data) == TYPE_DICTIONARY and str(data.get("definition_id", "")) == furniture_id:
			total += 1
	return total

# Total ownership: stored units plus units already placed on the grid.
func furniture_owned_total(furniture_id: String) -> int:
	return furniture_count(furniture_id) + furniture_in_use(furniture_id)

func add_xp(n: int) -> void:
	xp += n
	xp_changed.emit(xp)
	_check_levelup()

func _check_levelup() -> void:
	var needed := Progression.xp_for_level(level + 1)
	while xp >= needed and level < Progression.MAX_LEVEL:
		level += 1
		level_changed.emit(level)
		_unlock_for_level(level)
		needed = Progression.xp_for_level(level + 1)
	_mark_dirty()

func _unlock_for_level(l: int) -> void:
	for p in Content.products:
		if p.get("unlock_level", 1) <= l and not unlocked_products.has(p.id):
			unlocked_products.append(p.id)
	for s in Content.stations:
		if s.get("unlock_level", 1) <= l and not unlocked_stations.has(s.id):
			unlocked_stations.append(s.id)
			if stations.has(s.id):
				stations[s.id]["level"] = 1
			else:
				stations[s.id] = {"level": 1, "queue": []}

func _mark_dirty() -> void:
	SaveManager.schedule_save()


# --- player avatar -------------------------------------------------------

func set_avatar_variant(new_variant: String) -> bool:
	if not AVATAR_VARIANTS.has(new_variant):
		return false
	if avatar_variant == new_variant:
		return true
	avatar_variant = new_variant
	avatar_changed.emit(avatar_variant, avatar_state)
	_mark_dirty()
	return true


func set_avatar_state(new_state: String) -> bool:
	if not AVATAR_STATES.has(new_state):
		return false
	if avatar_state == new_state:
		return true
	avatar_state = new_state
	avatar_changed.emit(avatar_variant, avatar_state)
	_mark_dirty()
	return true


func celebrate_avatar(duration: float = 1.5) -> void:
	set_avatar_state("happy")
	if _avatar_timer:
		_avatar_timer.start(duration)


func _on_avatar_timeout() -> void:
	if avatar_state == "happy":
		set_avatar_state("thinking" if not get_tree().get_nodes_in_group("customers").is_empty() else "neutral")


# --- asset manager domain (single source of truth) ----------------------

func is_station_unlocked(station_id: String) -> bool:
	return unlocked_stations.has(station_id)


func station_level(station_id: String) -> int:
	if not is_station_unlocked(station_id):
		return 0
	return int(stations.get(station_id, {}).get("level", 1))


func station_upgrade_cost(station_id: String) -> int:
	var s := Content.find_station(station_id)
	if s.is_empty():
		return 0
	var base := int(s.get("base_cost", 0))
	if base <= 0:
		base = 100
	return base * maxi(station_level(station_id), 1)


func can_upgrade_station(station_id: String) -> bool:
	var cost := station_upgrade_cost(station_id)
	return cost > 0 and coins >= cost


func upgrade_station(station_id: String) -> bool:
	if Content.find_station(station_id).is_empty():
		return false
	var cost := station_upgrade_cost(station_id)
	if not spend_coins(cost):
		return false
	if not is_station_unlocked(station_id):
		unlocked_stations.append(station_id)
		stations[station_id] = {"level": 1, "queue": []}
	else:
		stations[station_id]["level"] = station_level(station_id) + 1
	state_changed.emit()
	_mark_dirty()
	return true


func has_upgrade(upgrade_id: String) -> bool:
	return purchased_upgrades.has(upgrade_id)


func upgrade_cost(upgrade_id: String) -> int:
	for u in Content.upgrades:
		if u.get("id", "") == upgrade_id:
			return int(u.get("cost", 0))
	return 0


func purchase_upgrade(upgrade_id: String) -> bool:
	if has_upgrade(upgrade_id):
		return false
	if upgrade_cost(upgrade_id) <= 0:
		return false
	if not spend_coins(upgrade_cost(upgrade_id)):
		return false
	purchased_upgrades.append(upgrade_id)
	state_changed.emit()
	_mark_dirty()
	return true


func equip_asset(category: String, asset_id: String) -> bool:
	match category:
		"equipment":
			if not is_station_unlocked(asset_id):
				return false
		"upgrade":
			if not has_upgrade(asset_id):
				return false
		"stock":
			return false
		_:
			return false
	equipped_assets[category] = asset_id
	state_changed.emit()
	_mark_dirty()
	return true


func is_asset_equipped(category: String, asset_id: String) -> bool:
	return str(equipped_assets.get(category, "")) == asset_id


func use_inventory_item(product_id: String) -> bool:
	if not remove_inventory(product_id, 1):
		return false
	var p := Content.find_product(product_id)
	if not p.is_empty():
		add_xp(int(p.get("xp_reward", 0)))
	return true

func get_state_dict() -> Dictionary:
	return {
		"player_id": player_id,
		"display_name": display_name,
		"coins": coins,
		"xp": xp,
		"level": level,
		"theme": theme,
		"inventory": inventory,
		"stations": stations,
		"unlocked_products": unlocked_products,
		"unlocked_stations": unlocked_stations,
		"purchased_upgrades": purchased_upgrades,
		"equipped_assets": equipped_assets,
		"expansion_bought": expansion_bought,
		"expansions": expansions,
		"avatar_variant": avatar_variant,
		"avatar_state": avatar_state,
		"placements": grid.save_state(),
		"furniture_inventory": furniture_inventory,
		"last_save_ts": Time.get_unix_time_from_system(),
	}

func apply_state(d: Dictionary) -> void:
	player_id = d.get("player_id", player_id)
	display_name = d.get("display_name", display_name)
	coins = d.get("coins", coins)
	xp = d.get("xp", xp)
	level = d.get("level", level)
	theme = d.get("theme", theme)
	inventory = d.get("inventory", inventory)
	stations = d.get("stations", stations)
	unlocked_products = d.get("unlocked_products", unlocked_products)
	unlocked_stations = d.get("unlocked_stations", unlocked_stations)
	purchased_upgrades = d.get("purchased_upgrades", purchased_upgrades)
	equipped_assets = d.get("equipped_assets", equipped_assets)
	expansions = d.get("expansions", expansions)
	if typeof(expansions) != TYPE_ARRAY:
		expansions = []
	expansion_bought = bool(d.get("expansion_bought", not expansions.is_empty()))
	if expansion_bought and expansions.is_empty():
		expansions = ["salao"]
	expansion_bought = not expansions.is_empty() or expansion_bought
	avatar_variant = d.get("avatar_variant", avatar_variant)
	avatar_state = d.get("avatar_state", avatar_state)
	if not AVATAR_VARIANTS.has(avatar_variant):
		avatar_variant = "local"
	if not AVATAR_STATES.has(avatar_state):
		avatar_state = "neutral"
	var placements_data = d.get("placements", {})
	if typeof(placements_data) != TYPE_DICTIONARY:
		placements_data = {}
	grid.load_state(placements_data)
	var inv_data = d.get("furniture_inventory", {})
	if typeof(inv_data) != TYPE_DICTIONARY:
		inv_data = {}
	furniture_inventory = {}
	for item_id in inv_data:
		var count := int(inv_data[item_id])
		if count > 0:
			furniture_inventory[String(item_id)] = count
	last_save_ts = d.get("last_save_ts", last_save_ts)
	state_changed.emit()
	avatar_changed.emit(avatar_variant, avatar_state)

func reconcile_server_economy(new_coins: int, new_xp: int) -> void:
	# Apply an absolute authoritative result after a remote RPC. Never additive.
	coins = maxi(new_coins, 0)
	xp = maxi(new_xp, 0)
	coins_changed.emit(coins)
	xp_changed.emit(xp)
	_check_levelup()
	state_changed.emit()


func has_expansion(expansion_id: String) -> bool:
	return expansions.has(expansion_id)


func expansion_capacity_bonus() -> int:
	var bonus := 0
	for id in expansions:
		var e := Content.find_expansion(str(id))
		bonus += int(e.get("capacity", 0))
	return bonus


func max_customers() -> int:
	return BASE_CUSTOMER_CAPACITY + expansion_capacity_bonus()


func apply_expansion(expansion: Dictionary) -> bool:
	var id := str(expansion.get("id", ""))
	if id == "" or has_expansion(id):
		return false
	expansions.append(id)
	expansion_bought = true
	var station_id := str(expansion.get("adds_station", ""))
	if station_id != "":
		if not unlocked_stations.has(station_id):
			unlocked_stations.append(station_id)
		if not stations.has(station_id):
			stations[station_id] = {"level": 1, "queue": []}
	state_changed.emit()
	_mark_dirty()
	return true


func reconcile_expansion(expansion_id: String, new_coins: int) -> void:
	coins = maxi(new_coins, 0)
	var e := Content.find_expansion(expansion_id)
	if not e.is_empty() and not has_expansion(expansion_id):
		apply_expansion(e)
	coins_changed.emit(coins)
	state_changed.emit()
	_mark_dirty()


func reconcile_inventory_absolute(new_inventory: Dictionary) -> void:
	# Apply the authoritative inventory after a remote reconciliation.
	inventory.clear()
	for k in new_inventory.keys():
		inventory[str(k)] = int(new_inventory[k])
	state_changed.emit()
	_mark_dirty()


func reconcile_station_upgrade(station_id: String, new_level: int, new_coins: int) -> void:
	coins = maxi(new_coins, 0)
	if not unlocked_stations.has(station_id):
		unlocked_stations.append(station_id)
	var queue: Array = stations.get(station_id, {}).get("queue", [])
	stations[station_id] = {"level": maxi(new_level, 1), "queue": queue}
	coins_changed.emit(coins)
	state_changed.emit()
	_mark_dirty()


func load_local() -> void:
	if not FileAccess.file_exists(SAVE_PATH): 
		_init_default()
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null: 
		_init_default()
		return
	var txt := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		_init_default()
		return
	apply_state(parsed)

func _init_default() -> void:
	stations = {}
	for s in Content.stations:
		stations[s.id] = {"level": 1 if s.get("unlock_level",1) <= 1 else 0, "queue": []}
	apply_state(get_state_dict())
	_unlock_for_level(1)
