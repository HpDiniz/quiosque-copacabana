extends Node

signal state_changed
signal coins_changed(value: int)
signal xp_changed(value: int)
signal level_changed(value: int)

const SAVE_PATH := "user://save.json"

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
var expansion_bought: bool = false
var theme_color_node: Node = null
var last_save_ts: int = 0

func _ready() -> void:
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
		"expansion_bought": expansion_bought,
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
	expansion_bought = d.get("expansion_bought", expansion_bought)
	last_save_ts = d.get("last_save_ts", last_save_ts)
	state_changed.emit()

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
