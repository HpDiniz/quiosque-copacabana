extends Camera2D
# Fixed framing camera for 1080x1920 portrait.
# The target stays on the kiosk; it does not follow the player continuously.
# Shake is only triggered by explicit gameplay events (sale/error).

@export var smooth_speed := 5.0
@export var world_size := Vector2(1080, 1920)

var target: Node2D
var _shake_tween: Tween


func _ready() -> void:
	zoom = Vector2.ONE
	limit_left = 0
	limit_top = 0
	limit_right = int(world_size.x)
	limit_bottom = int(world_size.y)
	limit_smoothed = false
	position_smoothing_enabled = false
	enabled = true
	make_current()


func setup(new_target: Node2D) -> void:
	target = new_target
	if target:
		position = target.position


func _process(delta: float) -> void:
	if target:
		position = position.lerp(target.position, clampf(smooth_speed * delta, 0.0, 1.0))


func view_rect() -> Rect2:
	var size := world_size / zoom
	return Rect2(position - size * 0.5, size)


func shake(intensity: float = 5.0, duration: float = 0.2) -> void:
	if _shake_tween and _shake_tween.is_valid():
		_shake_tween.kill()
	offset = Vector2.ZERO
	_shake_tween = create_tween()
	var steps := 4
	for i in range(steps):
		var off := Vector2(randf_range(-intensity, intensity), randf_range(-intensity, intensity))
		_shake_tween.tween_property(self, "offset", off, duration / steps)
	_shake_tween.tween_property(self, "offset", Vector2.ZERO, duration / steps)
