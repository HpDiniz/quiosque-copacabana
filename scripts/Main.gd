extends Node2D

const StationScript = preload("res://scripts/production/Station.gd")
const CustomerScript = preload("res://scripts/customers/Customer.gd")

var stations_nodes: Array = []
var customers: Array = []
var customer_timer: float = 0.0
var spawn_interval: float = 6.0

@onready var hud_coins = $UI/HUD/Coins
@onready var hud_xp = $UI/HUD/XP
@onready var hud_level = $UI/HUD/Level
@onready var hud_lost = $UI/HUD/Lost

var lost_customers: int = 0

var shop: Control
var area_node: ColorRect

func _ready() -> void:
	var ShopScript = load("res://scripts/ui/Shop.gd")
	shop = ShopScript.new()
	add_child(shop)
	_build_quiosque()
	shop.area_ref = area_node
	var menu := Button.new()
	menu.text = "Loja"
	menu.position = Vector2(980, 10)
	menu.pressed.connect(func(): shop.visible = not shop.visible)
	$UI.add_child(menu)
	GameState.coins_changed.connect(_on_coins)
	GameState.xp_changed.connect(_on_xp)
	GameState.level_changed.connect(_on_level)
	_on_coins(GameState.coins)
	_on_xp(GameState.xp)
	_on_level(GameState.level)

func _build_quiosque() -> void:
	var balcao := _make_station("balcao", Vector2(540, 960))
	add_child(balcao)
	stations_nodes.append(balcao)
	for i in range(3):
		var sid := "cozinha%d" % (i+1)
		var st := _make_station(sid, Vector2(300 + i*240, 700))
		add_child(st)
		stations_nodes.append(st)
	var area := ColorRect.new()
	area.size = Vector2(200,200)
	area.position = Vector2(800, 1100)
	area.color = Color(0.5,0.5,0.5,0.5)
	add_child(area)
	area_node = area
	shop.area_ref = area

func _make_station(id: String, pos: Vector2) -> Node2D:
	var n := Node2D.new()
	n.position = pos
	var lbl := Label.new()
	lbl.text = id
	n.add_child(lbl)
	var st = StationScript.new()
	st.station_id = id
	st.level = GameState.stations.get(id, {"level":1}).get("level", 1) if GameState.stations.has(id) else 1
	n.add_child(st)
	# tap to enqueue first unlocked product
	var btn := Button.new()
	btn.text = "Produzir"
	btn.position = Vector2(0, 40)
	btn.pressed.connect(func(): _enqueue_product(st, id))
	n.add_child(btn)
	return n

func _enqueue_product(st, station_id: String) -> void:
	if not GameState.unlocked_stations.has(station_id):
		return
	var prod: String = GameState.unlocked_products[0]
	st.enqueue(prod)

func _process(delta: float) -> void:
	customer_timer += delta
	if customer_timer >= spawn_interval:
		customer_timer = 0.0
		_spawn_customer()
	# remove served customers
	for c in customers.duplicate():
		if not is_instance_valid(c):
			customers.erase(c)

func _spawn_customer() -> void:
	var c = CustomerScript.new()
	var prod: String = GameState.unlocked_products.pick_random()
	var cust_data: Dictionary = Content.customers.pick_random() if Content.customers.size() > 0 else {"patience":20.0,"pay_multiplier":1.0}
	c.setup(prod, cust_data.get("patience", 20.0), cust_data.get("pay_multiplier", 1.0))
	c.position = Vector2(200, 1200)
	c.left_angry.connect(func(): _on_customer_left())
	add_child(c)
	customers.append(c)

func _on_coins(v):
	if hud_coins: hud_coins.text = "Moedas: %d" % v
func _on_xp(v):
	if hud_xp: hud_xp.text = "XP: %d" % v
func _on_level(v):
	if hud_level: hud_level.text = "Nivel: %d" % v
func _on_customer_left() -> void:
	lost_customers += 1
	if hud_lost:
		hud_lost.text = "Perdidos: %d" % lost_customers
