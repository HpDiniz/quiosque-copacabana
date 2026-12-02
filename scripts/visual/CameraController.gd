extends Camera2D
# Mobile framing camera: follows the kiosk, supports pinch/wheel zoom and
# bounded two-finger pan. Single touch stays free for grid selection.

@export var smooth_speed := 5.0
@export var world_size := Vector2(1080, 1920)
@export var min_zoom := 1.0
@export var max_zoom := 2.2
@export var zoom_step := 1.12
@export var pan_margin := 80.0

var target: Node2D
var _shake_tween: Tween
var _touches: Dictionary = {}
var _last_pinch_distance := 0.0
var _last_pinch_mid := Vector2.ZERO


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
		_clamp_position()


func _process(delta: float) -> void:
	if target:
		var desired: Vector2 = target.position
		position = position.lerp(desired, clampf(smooth_speed * delta, 0.0, 1.0))
		_clamp_position()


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


# --- Zoom / pan ---

func set_zoom_level(value: float) -> void:
	var z := clampf(value, min_zoom, max_zoom)
	zoom = Vector2(z, z)
	_clamp_position()


func zoom_by(factor: float) -> void:
	set_zoom_level(zoom.x * factor)


func pan_by(delta: Vector2) -> void:
	position += delta
	_clamp_position()


func _clamp_position() -> void:
	var half := world_size / (2.0 * zoom)
	var min_x := half.x - pan_margin
	var max_x := world_size.x - half.x + pan_margin
	var min_y := half.y - pan_margin
	var max_y := world_size.y - half.y + pan_margin
	# When the zoomed view is wider than the world, center that axis.
	if min_x > max_x:
		position.x = world_size.x / 2.0
	else:
		position.x = clampf(position.x, min_x, max_x)
	if min_y > max_y:
		position.y = world_size.y / 2.0
	else:
		position.y = clampf(position.y, min_y, max_y)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_by(zoom_step)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by(1.0 / zoom_step)
			get_viewport().set_input_as_handled()
	elif event is InputEventMagnifyGesture:
		zoom_by(event.factor)
		get_viewport().set_input_as_handled()
	elif event is InputEventPanGesture:
		pan_by(-event.delta * 12.0)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
		else:
			_touches.erase(event.index)
		if _touches.size() < 2:
			_last_pinch_distance = 0.0
	elif event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if _touches.size() == 2:
			_handle_pinch()
			get_viewport().set_input_as_handled()


func _handle_pinch() -> void:
	var points: Array = _touches.values()
	var a: Vector2 = points[0]
	var b: Vector2 = points[1]
	var mid := (a + b) * 0.5
	var distance := a.distance_to(b)
	if _last_pinch_distance > 0.0 and distance > 0.0:
		zoom_by(distance / _last_pinch_distance)
		if _last_pinch_mid != Vector2.ZERO:
			pan_by((_last_pinch_mid - mid) / zoom.x)
	_last_pinch_distance = distance
	_last_pinch_mid = mid
