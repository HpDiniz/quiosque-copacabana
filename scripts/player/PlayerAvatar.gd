extends Control
# Reusable player avatar: 32x32 pixel art displayed crisp at 64x64 (or smaller).
# Frames: local/tourist x neutral/happy/thinking.

const SHEET := preload("res://assets/sprites/player/player_avatar_32x32.png")
const FRAME_SIZE := 32
const VARIANTS := ["local", "tourist"]
const EXPRESSIONS := ["neutral", "happy", "thinking"]

@export_enum("local", "tourist") var variant: String = "local"
@export_enum("neutral", "happy", "thinking") var expression: String = "neutral"
@export var display_size: int = 64

var _sprite: TextureRect


func _ready() -> void:
	_sprite = $Sprite
	custom_minimum_size = Vector2(display_size, display_size)
	# Start from the persisted state so every instance reflects the player.
	if VARIANTS.has(GameState.avatar_variant):
		variant = GameState.avatar_variant
	if EXPRESSIONS.has(GameState.avatar_state):
		expression = GameState.avatar_state
	if not GameState.avatar_changed.is_connected(_on_avatar_changed):
		GameState.avatar_changed.connect(_on_avatar_changed)
	_apply()


func set_variant(new_variant: String) -> void:
	if not VARIANTS.has(new_variant):
		return
	variant = new_variant
	_apply()


func set_expression(new_expression: String) -> void:
	if not EXPRESSIONS.has(new_expression):
		return
	expression = new_expression
	_apply()


func frame_index() -> int:
	return VARIANTS.find(variant) * EXPRESSIONS.size() + EXPRESSIONS.find(expression)


func frame_rect() -> Rect2:
	return Rect2(frame_index() * FRAME_SIZE, 0, FRAME_SIZE, FRAME_SIZE)


func texture_filter_mode() -> int:
	return _sprite.texture_filter


func _apply() -> void:
	if _sprite == null:
		_sprite = $Sprite
	var atlas := AtlasTexture.new()
	atlas.atlas = SHEET
	atlas.region = frame_rect()
	_sprite.texture = atlas
	_sprite.custom_minimum_size = Vector2(display_size, display_size)


func _on_avatar_changed(new_variant: String, new_expression: String) -> void:
	if VARIANTS.has(new_variant):
		variant = new_variant
	if EXPRESSIONS.has(new_expression):
		expression = new_expression
	_apply()
