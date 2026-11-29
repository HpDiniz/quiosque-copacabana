extends Node2D

const StationScript = preload("res://scripts/production/Station.gd")
const CustomerScript = preload("res://scripts/customers/Customer.gd")

var stations_nodes: Array = []
var customer_timer: float = 0.0
var spawn_interval: float = 8.0

@onready var hud_coins = $UI/HUD/Coins
@onready var hud_xp = $UI/HUD/XP
@onready var hud_level = $UI/HUD/Level

func _ready() -> void:
	_build_quiosque()
	GameState.coins_changed.connect(_on_coins)
	GameState.xp_changed.connect(_on_xp)
	GameState.level_changed.connect(_on_level)
	_on_coins(GameState.coins)
	_on_xp(GameState.xp)
	_on_level(GameState.level)

func _build_quiosque() -> void:
	# isometric-ish positions
	var balcao := _make_station("balcao", Vector2(540, 960))
	add_child(balcao)
	stations_nodes.append(balcao)
	for i in range(3):
		var sid := "cozinha%d" % (i+1)
		var st = StationScript.new()
		add_child(st)
		stations_nodes.append(st)
	# expansion blocked area
	var area := ColorRect.new()
	area.size = Vector2(200,200)
	area.position = Vector2(800, 1100)
	area.color = Color(0.5,0.5,0.5,0.5)
	add_child(area)

func _make_station(id: String, pos: Vector2) -> Node2D:
	var n := Node2D.new()
	n.position = pos
	var lbl := Label.new()
	lbl.text = id
	n.add_child(lbl)
	var st = StationScript.new()
	st.station_id = id
	st.position = Vector2.ZERO
	n.add_child(st)
	return n

func _process(delta: float) -> void:
	customer_timer += delta
	if customer_timer >= spawn_interval:
		customer_timer = 0.0
		_spawn_customer()

func _spawn_customer() -> void:
	var c = CustomerScript.new()
	var prod: String = GameState.unlocked_products.pick_random()
	var cust_data: Dictionary = Content.customers.pick_random()
	c.setup(prod, cust_data.get("patience",20.0), cust_data.get("pay_multiplier",1.0))
	c.position = Vector2(200, 1200)
	add_child(c)
	c.served.connect(func(_p): pass)
	c.left_angry.connect(func(): pass)

func _on_coins(v): 
	if hud_coins: hud_coins.text = "Moedas: %d" % v
func _on_xp(v):
	if hud_xp: hud_xp.text = "XP: %d" % v
func _on_level(v):
	if hud_level: hud_level.text = "Nível: %d" % v
