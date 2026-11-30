extends Area2D

signal served(product_id: String)
signal left_angry

var wanted: String = ""
var patience: float = 30.0
var pay_mult: float = 1.0
var max_patience: float = 30.0

var label: Label
var bar: ColorRect

func setup(product_id: String, patience_base: float, pay_mult_base: float) -> void:
	wanted = product_id
	patience = patience_base
	max_patience = patience_base
	pay_mult = pay_mult_base
	if label:
		label.text = product_id
	if has_node("Sprite"):
		var spr = $Sprite
		# randomize sprite frames
		var frames = load("res://assets/sprites/customer_tourist_frames.tres")
		if randf() > 0.5:
			frames = load("res://assets/sprites/customer_local_frames.tres")
		if spr is AnimatedSprite2D:
			spr.sprite_frames = frames
			spr.play("walk")

func _ready() -> void:
	label = Label.new()
	add_child(label)
	label.text = wanted
	var barbg := ColorRect.new()
	barbg.color = Color(0.3,0.3,0.3)
	barbg.size = Vector2(60,8)
	barbg.position = Vector2(-30, -50)
	add_child(barbg)
	bar = ColorRect.new()
	bar.color = Color(0.2,0.9,0.2)
	bar.size = Vector2(60,8)
	bar.position = Vector2(-30, -50)
	add_child(bar)
	var col := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = 40.0
	col.shape = shape
	add_child(col)
	input_event.connect(_on_input_event)

func _on_input_event(_viewport, event, _shape_idx) -> void:
	if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		try_serve()

func _process(delta: float) -> void:
	patience -= delta * Content.balance.get("patience_decay",1.0)
	if bar:
		bar.size.x = 60.0 * clamp(patience / max_patience, 0.0, 1.0)
	if has_node("Sprite"):
		var spr = $Sprite
		if spr is AnimatedSprite2D:
			if patience < max_patience * 0.3 and spr.animation != "angry":
				spr.play("angry")
	if patience <= 0:
		left_angry.emit()
		queue_free()

func try_serve() -> bool:
	if GameState.inventory.get(wanted,0) > 0:
		GameState.inventory[wanted] -= 1
		var price := int(Economy.sell_price(wanted) * pay_mult)
		GameState.add_coins(price)
		GameState.add_xp(Economy.xp_reward(wanted))
		if has_node("Sprite"):
			var spr = $Sprite
			if spr is AnimatedSprite2D:
				spr.play("happy")
		served.emit(wanted)
		queue_free()
		return true
	return false
