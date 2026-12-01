extends Area2D

signal served(product_id: String)
signal left_angry

enum CustomerType { TOURIST, LOCAL, SURFER, FAMILY }

var customer_type: int = 0
var wanted: String = ""
var patience: float = 30.0
var pay_mult: float = 1.0
var max_patience: float = 30.0

var body_sprite: AnimatedSprite2D
var accessory_sprite: Sprite2D
var product_icon: Sprite2D
var patience_bar: ProgressBar
var anim_player: AnimationPlayer
var current_anim: String = "idle"
var is_served: bool = false
var _impatient_warned: bool = false
var _greeted: bool = false

func setup(product_id: String, patience_base: float, pay_mult_base: float, cust_type: int = 0) -> void:
	customer_type = cust_type
	wanted = product_id
	patience = patience_base
	max_patience = patience_base
	pay_mult = pay_mult_base
	greet()
	
	_update_product_icon()
	
	_setup_appearance()

func greet() -> void:
	if _greeted:
		return
	_greeted = true
	AudioManager.play_customer_greeting()

func _ready() -> void:
	add_to_group("customers")
	body_sprite = $Body
	accessory_sprite = $Accessory
	anim_player = $AnimationPlayer
	product_icon = $ProductIcon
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
		body_sprite.sprite_frames = _create_sprite_frames(food_sheet)
		_play_anim("idle")
	
	if accessory_sprite:
		accessory_sprite.texture = load("res://assets/sprites/props/umbrella_striped_beach.png")
		accessory_sprite.region_enabled = true
		accessory_sprite.region_rect = Rect2(0, 0, 48, 48)
	
	_update_product_icon()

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

const ProductIcons = preload("res://scripts/ui/ProductIcons.gd")

func _update_product_icon() -> void:
	if product_icon == null:
		return
	product_icon.texture = ProductIcons.atlas_for(wanted)
	product_icon.visible = product_icon.texture != null

func _process(delta: float) -> void:
	if is_served:
		return
	patience -= delta * Content.balance.get("patience_decay", 1.0)
	if patience_bar:
		patience_bar.value = clamp(patience / max_patience * 100, 0.0, 100.0)
	# Update animation based on patience
	if patience < max_patience * 0.3 and current_anim != "angry":
		_play_anim("angry")
		if not _impatient_warned:
			_impatient_warned = true
			AudioManager.play_customer_impatient()
	elif patience >= max_patience * 0.3 and current_anim == "angry":
		_play_anim("idle")
	if patience <= 0:
		left_angry.emit()
		queue_free()

func _on_input_event(_viewport, event, _shape_idx) -> void:
	if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		try_serve()

func try_serve() -> bool:
	if is_served:
		return false
	var price := int(Economy.sell_price(wanted) * pay_mult)
	var req := {
		"op_id": "sale_%s_%s_%d" % [GameState.player_id, wanted, Time.get_ticks_usec()],
		"product_id": wanted,
		"customer_mult": pay_mult,
		"claimed_price": price,
		"claimed_xp": Economy.xp_reward(wanted),
		"wallet_before": GameState.coins,
	}
	var res: Dictionary
	if ServerValidation.is_remote():
		res = await ServerValidation.submit_sale_remote(req)
	else:
		res = ServerValidation.submit_sale(req)
	if not bool(res.get("ok", false)):
		return false
	is_served = true
	AudioManager.play_sale()
	AudioManager.play_customer_happy()
	_play_anim("happy")
	served.emit(wanted)
	if get_tree():
		await get_tree().create_timer(0.5).timeout
	queue_free()
	return true

func _play_anim(anim_name: String) -> void:
	if anim_player and anim_player.has_animation(anim_name):
		anim_player.play(anim_name)
		current_anim = anim_name
	elif body_sprite and anim_name in ["walk", "idle", "happy", "angry"]:
		body_sprite.play(anim_name)
		current_anim = anim_name

func _create_sprite_frames(texture: Texture2D) -> SpriteFrames:
	var frames = SpriteFrames.new()
	var w = 32
	var h = 32
	
	# idle frame (0,0)
	frames.add_animation("idle")
	frames.set_animation_loop("idle", true)
	var at_idle = AtlasTexture.new()
	at_idle.set("texture", texture)
	at_idle.region = Rect2(0, 0, w, h)
	frames.add_frame("idle", at_idle, 1.0)
	
	# walk frames (32,0), (64,0) - two step frames
	frames.add_animation("walk")
	frames.set_animation_loop("walk", true)
	var at_walk1 = AtlasTexture.new()
	at_walk1.set("texture", texture)
	at_walk1.region = Rect2(32, 0, w, h)
	frames.add_frame("walk", at_walk1, 0.3)
	var at_walk2 = AtlasTexture.new()
	at_walk2.set("texture", texture)
	at_walk2.region = Rect2(64, 0, w, h)
	frames.add_frame("walk", at_walk2, 0.3)
	
	# happy frame (96,0)
	frames.add_animation("happy")
	frames.set_animation_loop("happy", false)
	var at_happy = AtlasTexture.new()
	at_happy.set("texture", texture)
	at_happy.region = Rect2(96, 0, w, h)
	frames.add_frame("happy", at_happy, 0.5)
	
	# angry frame (128,0)
	frames.add_animation("angry")
	frames.set_animation_loop("angry", true)
	var at_angry = AtlasTexture.new()
	at_angry.set("texture", texture)
	at_angry.region = Rect2(128, 0, w, h)
	frames.add_frame("angry", at_angry, 0.5)
	
	return frames