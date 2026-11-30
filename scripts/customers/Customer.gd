extends Area2D

signal served(product_id: String)
signal left_angry

enum CustomerType { TOURIST, LOCAL, SURFER, FAMILY }

var customer_type: int = 0
var wanted: String = ""
var patience: float = 30.0
var pay_mult: float = 1.0
var max_patience: float = 30.0

var body_sprite: Sprite2D
var accessory_sprite: Sprite2D
var label: Label
var patience_bar: ProgressBar
var anim_player: AnimationPlayer

func setup(product_id: String, patience_base: float, pay_mult_base: float, cust_type: int = 0) -> void:
	customer_type = cust_type
	wanted = product_id
	patience = patience_base
	max_patience = patience_base
	pay_mult = pay_mult_base
	
	if label:
		label.text = _get_emoji_for_product(product_id)
	
	_setup_appearance()

func _ready() -> void:
	body_sprite = $Body
	accessory_sprite = $Accessory
	anim_player = $AnimationPlayer
	label = $Label
	patience_bar = $PatienceBar
	
	var col := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = 40.0
	col.shape = shape
	add_child(col)
	input_event.connect(_on_input_event)
	
	_setup_appearance()

func _setup_appearance() -> void:
	var food_sheet = load("res://assets/sprites/products/food_tropical_32x32.png")
	if body_sprite and food_sheet:
		body_sprite.texture = food_sheet
		body_sprite.region_enabled = true
		body_sprite.region_rect = _get_body_region()
	
	if accessory_sprite:
		accessory_sprite.texture = load("res://assets/sprites/props/umbrella_striped_beach.png")
		accessory_sprite.region_enabled = true
		accessory_sprite.region_rect = Rect2(0, 0, 48, 48)
	
	if label:
		label.text = _get_emoji_for_product(wanted)

func _get_body_region() -> Rect2:
	match customer_type:
		0: # TOURIST
			return Rect2(32, 0, 32, 32)
		1: # LOCAL
			return Rect2(64, 0, 32, 32)
		2: # SURFER
			return Rect2(96, 0, 32, 32)
		3: # FAMILY
			return Rect2(128, 0, 32, 32)
		_:
			return Rect2(0, 0, 32, 32)

func _get_emoji_for_product(product_id: String) -> String:
	match product_id:
		"agua_coco": return "🥥"
		"acai": return "🍲"
		"pastel": return "🥟"
		"mate": return "🧉"
		"suco": return "🧃"
		_: return "🍽️"

func _process(delta: float) -> void:
	patience -= delta * Content.balance.get("patience_decay",1.0)
	if patience_bar:
		patience_bar.value = clamp(patience / max_patience * 100, 0.0, 100.0)
	if patience <= 0:
		left_angry.emit()
		queue_free()

func _on_input_event(_viewport, event, _shape_idx) -> void:
	if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		try_serve()

func try_serve() -> bool:
	if GameState.inventory.get(wanted,0) > 0:
		GameState.inventory[wanted] -= 1
		var price := int(Economy.sell_price(wanted) * pay_mult)
		GameState.add_coins(price)
		GameState.add_xp(Economy.xp_reward(wanted))
		served.emit(wanted)
		if get_tree():
			await get_tree().create_timer(0.5).timeout
		queue_free()
		return true
	return false