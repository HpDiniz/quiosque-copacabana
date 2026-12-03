extends Node2D

const StationScript = preload("res://scripts/production/Station.gd")
const CustomerScript = preload("res://scripts/customers/Customer.gd")
const ProductIcons = preload("res://scripts/ui/ProductIcons.gd")
const GridViewScript = preload("res://scripts/system/GridView.gd")
const ConstructionModeScript = preload("res://scripts/system/ConstructionMode.gd")

const KIOSK_TILE := Vector2i(4, 2)
const KIOSK_FOOTPRINT := Vector2i(2, 2)
const STATION_TILES := [Vector2i(1, 8), Vector2i(5, 8), Vector2i(9, 8)]

var stations_nodes: Array = []
var customers: Array = []
var customer_timer: float = 0.0
var spawn_interval: float = 6.0

var kiosk_ref: Node = null
var camera_ref: Camera2D = null
var grid_view = null
var construction_ref = null
var expansion_area: ColorRect = null
var _extra_station_built: bool = false
# one live instance per dialog: reopened instead of rebuilt (no duplicate signals)
var dialog_instances: Dictionary = {}

@onready var hud_coins_label = $UI/HUD/Coins/CoinPanel/CoinsHBox/CoinsLabel
@onready var hud_xp_label = $UI/HUD/XP/XPPanel/XPHBox/XPLabel
@onready var hud_level_label = $UI/HUD/Level/LevelPanel/LevelHBox/LevelLabel

var lost_customers: int = 0

func _ready() -> void:
	_handle_deep_link()
	_build_grid()
	_build_quiosque()
	_build_construction()
	_setup_camera()
	_setup_menu_buttons()
	GameState.coins_changed.connect(_on_coins)
	GameState.xp_changed.connect(_on_xp)
	GameState.level_changed.connect(_on_level)
	GameState.level_changed.connect(_refresh_selectors)
	GameState.state_changed.connect(_refresh_expansion_effects)
	_on_coins(GameState.coins)
	_on_xp(GameState.xp)
	_on_level(GameState.level)

func _setup_camera() -> void:
	camera_ref = get_node_or_null("Camera")
	if camera_ref and camera_ref.has_method("setup"):
		camera_ref.setup(kiosk_ref)


func _setup_menu_buttons() -> void:
	var btn_shop = $UI/MenuButtons/BtnShop
	var btn_profile = $UI/MenuButtons/BtnProfile
	var btn_friends = $UI/MenuButtons/BtnFriends
	var btn_ranking = $UI/MenuButtons/BtnRanking
	var btn_visit = $UI/MenuButtons/BtnVisit
	
	btn_shop.pressed.connect(func(): _open_dialog("Shop"))
	btn_profile.pressed.connect(func(): _open_dialog("Profile"))
	btn_friends.pressed.connect(func(): _open_dialog("FriendsUI"))
	btn_ranking.pressed.connect(func(): _open_dialog("RankingUI"))
	btn_visit.pressed.connect(func(): _open_dialog("VisitKioskUI"))
	var btn_assets = $UI/MenuButtons/BtnAssets
	if btn_assets:
		btn_assets.pressed.connect(func(): _open_dialog("AssetManager"))
	var btn_furniture = $UI/MenuButtons/BtnFurniture
	if btn_furniture:
		btn_furniture.pressed.connect(func(): _open_dialog("FurnitureShop"))
	var btn_build := Button.new()
	btn_build.name = "BtnBuild"
	btn_build.text = "🔨"
	btn_build.tooltip_text = "Modo construção"
	btn_build.custom_minimum_size = Vector2(70, 80)
	btn_build.theme_type_variation = "Menu"
	btn_build.pressed.connect(func(): construction_ref.enter())
	$UI/MenuButtons.add_child(btn_build)

func _open_dialog(dialog_name: String) -> void:
	AudioManager.play_ui_click()
	var scene_path := "res://scenes/ui/%s.tscn" % dialog_name
	var path := "res://scripts/ui/%s.gd" % dialog_name
	if not ResourceLoader.exists(scene_path) and not ResourceLoader.exists(path):
		push_warning("Dialog not found: %s" % dialog_name)
		return
	var dialog = dialog_instances.get(dialog_name)
	if dialog == null or not is_instance_valid(dialog):
		if ResourceLoader.exists(scene_path):
			dialog = load(scene_path).instantiate()
		else:
			dialog = load(path).new()
		if dialog_name == "Shop":
			dialog.quiosque_ref = kiosk_ref
			dialog.area_ref = expansion_area
		if dialog_name == "AssetManager":
			dialog.construction_ref = construction_ref
			dialog.open_furniture_shop = func(): _open_dialog("FurnitureShop")
		if dialog_name == "FurnitureShop":
			dialog.construction_ref = construction_ref
		# a PopupPanel only opens when it is inside the scene tree
		add_child(dialog)
		dialog_instances[dialog_name] = dialog
	if dialog.has_method("open_manager"):
		dialog.open_manager()
	else:
		dialog.popup_centered(Vector2i(480, 420))

func _build_grid() -> void:
	grid_view = GridViewScript.new()
	grid_view.name = "GridView"
	grid_view.setup(Vector2(540, 500), GameState.grid)
	# Reserved entrance path, kept clear for future walkability.
	grid_view.set_blocked(Vector2i(4, 9))
	grid_view.set_blocked(Vector2i(5, 9))
	add_child(grid_view)
	grid_view.tile_selected.connect(_on_tile_selected)
	grid_view.tile_deselected.connect(_on_tile_deselected)


func _on_tile_selected(tile: Vector2i) -> void:
	pass


func _on_tile_deselected() -> void:
	pass


func _build_construction() -> void:
	construction_ref = ConstructionModeScript.new()
	construction_ref.name = "ConstructionMode"
	add_child(construction_ref)
	construction_ref.setup(self, grid_view)


func _build_quiosque() -> void:
	var kiosk = load("res://scenes/kiosk/KioskBase.tscn").instantiate()
	add_child(kiosk)
	kiosk_ref = kiosk
	grid_view.place_node(kiosk, "quiosque", KIOSK_TILE, KIOSK_FOOTPRINT, 0, "quiosque")
	for i in range(3):
		var sid := "cozinha%d" % (i+1)
		var st_scene = load("res://scenes/kiosk/StationCozinha.tscn")
		var st_node = st_scene.instantiate()
		add_child(st_node)
		grid_view.place_node(st_node, sid, STATION_TILES[i], Vector2i(1, 1), 0, "fogao")
		stations_nodes.append(st_node)
		_add_station_controls(st_node, sid)
	# expansion area
	var area := ColorRect.new()
	area.size = Vector2(200,200)
	area.position = Vector2(800, 1100)
	area.color = Color(0.5,0.5,0.5,0.5)
	if GameState.expansion_bought:
		area.visible = false
	add_child(area)
	expansion_area = area
	_refresh_expansion_effects()

func _refresh_expansion_effects() -> void:
	if expansion_area and GameState.has_expansion("salao"):
		expansion_area.visible = false
	if GameState.has_expansion("cozinha_extra") and not _extra_station_built:
		_extra_station_built = true
		var st_scene = load("res://scenes/kiosk/StationCozinha.tscn")
		var st_node = st_scene.instantiate()
		add_child(st_node)
		grid_view.place_node(st_node, "cozinha4", Vector2i(9, 7), Vector2i(1, 1), 0, "fogao")
		stations_nodes.append(st_node)
		_add_station_controls(st_node, "cozinha4")


func _add_station_controls(st_node: Node2D, station_id: String) -> void:
	var logic = StationScript.new()
	logic.name = "StationLogic"
	logic.station_id = station_id
	var data = GameState.stations.get(station_id, {})
	logic.level = int(data.get("level", 1))
	st_node.add_child(logic)
	var opt := OptionButton.new()
	opt.position = Vector2(-70, 90)
	opt.custom_minimum_size = Vector2(140, 60)
	opt.theme_type_variation = "Menu"
	for p in GameState.unlocked_products:
		opt.add_item(p)
		opt.set_item_icon(opt.item_count - 1, ProductIcons.atlas_for(p))
	opt.item_selected.connect(func(idx): _set_station_product(st_node, opt.get_item_text(idx)))
	st_node.add_child(opt)
	var btn := Button.new()
	btn.text = "Produzir"
	btn.position = Vector2(-70, 160)
	btn.custom_minimum_size = Vector2(140, 60)
	btn.theme_type_variation = "Menu"
	btn.pressed.connect(func(): _enqueue_product(st_node, station_id))
	st_node.add_child(btn)
	opt.add_to_group("station_ui")
	btn.add_to_group("station_ui")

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
	var logic = st.get_node_or_null("StationLogic")
	if logic:
		logic.enqueue(prod)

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
	if customers.size() >= GameState.max_customers():
		return
	var c = load("res://scenes/customer/Customer.tscn").instantiate()
	var prod: String = GameState.unlocked_products.pick_random()
	var cust_data: Dictionary = Content.customers.pick_random() if Content.customers.size() > 0 else {"patience":20.0,"pay_multiplier":1.0}
	# Pick random customer type (0=Tourist, 1=Local, 2=Surfer, 3=Family)
	var cust_type = randi() % 4
	c.setup(prod, cust_data.get("patience", 20.0), cust_data.get("pay_multiplier", 1.0), cust_type)
	c.position = Vector2(200 + randi() % 600, 1200)
	c.left_angry.connect(func(): _on_customer_left())
	c.served.connect(func(_pid): _on_customer_served())
	GameState.set_avatar_state("thinking")
	add_child(c)
	customers.append(c)

func _on_coins(v):
	if hud_coins_label: hud_coins_label.text = "%d" % v
func _on_xp(v):
	if hud_xp_label: hud_xp_label.text = "%d" % v
func _on_level(v):
	if hud_level_label: hud_level_label.text = "%d" % v
func _on_customer_left() -> void:
	lost_customers += 1
	GameState.set_avatar_state("neutral")
	if camera_ref:
		camera_ref.shake(2.0, 0.15)


func _on_customer_served() -> void:
	GameState.celebrate_avatar(1.5)
	if camera_ref:
		camera_ref.shake(4.0, 0.18)

func _refresh_selectors() -> void:
	for n in stations_nodes:
		for ch in n.get_children():
			if ch is OptionButton:
				ch.clear()
				for pp in GameState.unlocked_products:
					ch.add_item(pp)
					ch.set_item_icon(ch.item_count - 1, ProductIcons.atlas_for(pp))

func _handle_deep_link() -> void:
	if OS.has_feature("android"):
		pass