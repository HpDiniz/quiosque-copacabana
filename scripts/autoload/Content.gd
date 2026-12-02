extends Node
# Content loader: reads JSON data files.

var products: Array = []
var recipes: Array = []
var customers: Array = []
var stations: Array = []
var upgrades: Array = []
var expansions: Array = []
var furniture: Array = []
var xp_table: Array = []
var balance: Dictionary = {}

func _ready() -> void:
	_load_all()

func _load_all() -> void:
	products = _load_json("res://resources/data/products.json")
	recipes = _load_json("res://resources/data/recipes.json")
	customers = _load_json("res://resources/data/customers.json")
	stations = _load_json("res://resources/data/stations.json")
	upgrades = _load_json("res://resources/data/upgrades.json")
	expansions = _load_json("res://resources/data/expansions.json")
	furniture = _load_json("res://resources/data/furniture.json")
	xp_table = _load_json("res://resources/data/xp.json")
	var b = _load_json("res://resources/data/balance.json")
	if typeof(b) == TYPE_DICTIONARY:
		balance = b

func _load_json(path: String) -> Array:
	if not FileAccess.file_exists(path): return []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null: return []
	var txt := f.get_as_text(); f.close()
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) == TYPE_ARRAY: return parsed
	if typeof(parsed) == TYPE_DICTIONARY: return [parsed]
	return []

func find_product(id: String) -> Dictionary:
	for p in products:
		if p.get("id","") == id: return p
	return {}

func find_recipe(id: String) -> Dictionary:
	for r in recipes:
		if r.get("id","") == id: return r
	return {}

func find_expansion(id: String) -> Dictionary:
	for e in expansions:
		if e.get("id","") == id: return e
	return {}

func find_station(id: String) -> Dictionary:
	for s in stations:
		if s.get("id","") == id: return s
	return {}

func find_furniture(id: String) -> Dictionary:
	for f in furniture:
		if f.get("id", "") == id: return f
	return {}

func furniture_for_category(category: String) -> Array:
	var out: Array = []
	for f in furniture:
		if str(f.get("category", "")) == category:
			out.append(f)
	return out
