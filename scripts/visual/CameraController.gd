extends Camera2D
# CameraController: smooth follow + shake.

var target: Node2D
var smooth_speed := 5.0

func _process(delta: float) -> void:
	if target:
		position = position.lerp(target.position, smooth_speed * delta)
