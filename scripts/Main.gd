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
	_handle_deep_link()
	var ShopScript = load("res://scripts/ui/Shop.gd")
	shop = ShopScript.new()
	add_child(shop)
	_build_quiosque()
	shop.area_ref = area_node
	var menu := Button.new()
	menu.text = "Loja"
	menu.position = Vector2(980, 10)
	menu.pressed.connect(func(): shop.visible = not shop.visible)
	var profile := Button.new()
	profile.text = "Perfil"
	profile.position = Vector2(880, 10)
	profile.pressed.connect(func():
		var p = load("res://scripts/ui/Profile.gd").new()
		p.position = Vector2(400, 200)
		add_child(p)
	)
	$UI.add_child(profile)
	# social buttons
	var friends_btn := Button.new()
	friends_btn.text = "Amigos"
	friends_btn.position = Vector2(780, 10)
	friends_btn.pressed.connect(func():
		var f = load("res://scripts/ui/FriendsUI.gd").new()
		f.position = Vector2(300, 200)
		add_child(f)
	)
	$UI.add_child(friends_btn)
	var rank_btn := Button.new()
	rank_btn.text = "Ranking"
	rank_btn.position = Vector2(680, 10)
	rank_btn.pressed.connect(func():
		var r = load("res://scripts/ui/RankingUI.gd").new()
		r.position = Vector2(400, 200)
		add_child(r)
	)
	$UI.add_child(rank_btn)
	GameState.coins_changed.connect(_on_coins)
	GameState.xp_changed.connect(_on_xp)
	GameState.level_changed.connect(_on_level)
	GameState.level_changed.connect(_refresh_selectors)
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
	var q := ColorRect.new()
	q.size = Vector2(120,80)
	q.position = Vector2(500, 920)
	q.color = Color(0.9,0.8,0.2)
	add_child(q)
	shop.quiosque_ref = q
	# expansion area
	var area := ColorRect.new()
	area.size = Vector2(200,200)
	area.position = Vector2(800, 1100)
	area.color = Color(0.5,0.5,0.5,0.5)
	if GameState.expansion_bought:
		area.visible = false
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
	var st_data = Content.find_station(id)
	var unlock_lvl = st_data.get("unlock_level", 1)
	st.level = GameState.stations.get(id, {"level":1}).get("level", 1) if GameState.stations.has(id) else 1
	n.add_child(st)
	var btn := Button.new()
	btn.position = Vector2(0, 40)
	if not GameState.unlocked_stations.has(id):
		var lbl2 := Label.new()
		lbl2.text = "Bloqueado - nivel %d" % unlock_lvl
		lbl2.position = Vector2(0, 60)
		n.add_child(lbl2)
		btn.text = "Bloqueado"
		btn.disabled = true
	else:
		btn.text = "Produzir"
		btn.pressed.connect(func(): _enqueue_product(st, id))
	n.add_child(btn)
	# product selector
	if GameState.unlocked_stations.has(id):
		var opt := OptionButton.new()
		opt.position = Vector2(0, 80)
		for p in GameState.unlocked_products:
			opt.add_item(p)
		opt.item_selected.connect(func(idx): _set_station_product(st, opt.get_item_text(idx)))
		n.add_child(opt)
	return n

var station_product: Dictionary = {}

func _set_station_product(st, product_id: String) -> void:
	station_product[st] = product_id

func _enqueue_product(st, station_id: String) -> void:
	if not GameState.unlocked_stations.has(station_id):
		return
	var prod: String = station_product.get(st, GameState.unlocked_products[0])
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

func _refresh_selectors() -> void:
	for n in stations_nodes:
		for ch in n.get_children():
			if ch is OptionButton:
				ch.clear()
				for pp in GameState.unlocked_products:
					ch.add_item(pp)

func _handle_deep_link() -> void:
	# Android deep-link callback: extract tokens from intent data
	if not OS.has_feature("android"):
		return
	var intent = null
	# Godot 4 Android: get_intent via Engine singleton
	if Engine.has_singleton("GodotAndroid"):
		var ga = Engine.get_singleton("GodotAndroid")
		if ga and ga.has_method("get_intent"):
			intent = ga.get_intent()
	if intent == null:
		return
	var data: String = ""
	if intent.has_method("get_data_string"):
		data = intent.get_data_string()
	if data == "" or not data.begins_with("com.openbot.quiosque://auth-callback"):
		return
	var uri := data.replace("com.openbot.quiosque://auth-callback#", "")
	var params := uri.split("&")
	var at := ""
	var rt := ""
	for p in params:
		var kv := p.split("=")
		if kv.size() == 2:
			match kv[0]:
				"access_token":
					at = kv[1]
				"refresh_token":
					rt = kv[1]
	if at != "":
		SupabaseClient.set_session(at, rt)
		print("OAuth session set via deep-link")
