extends Node
# VFXManager: floating text, particles, screen shake.

func spawn_floating_text(pos: Vector2, text: String, color: Color = Color.WHITE) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.position = pos
	lbl.modulate = color
	add_child(lbl)
	var tween := create_tween()
	tween.tween_property(lbl, "position", pos + Vector2(0, -60), 1.0)
	tween.parallel().tween_property(lbl, "modulate:a", 0.0, 1.0)
	tween.tween_callback(lbl.queue_free)

func screen_shake(camera: Camera2D, intensity: float = 5.0, duration: float = 0.2) -> void:
	if camera == null:
		return
	var orig := camera.offset
	var tween := create_tween()
	var steps := 4
	for i in range(steps):
		var off := Vector2(randf_range(-intensity, intensity), randf_range(-intensity, intensity))
		tween.tween_property(camera, "offset", orig + off, duration / steps)
	tween.tween_property(camera, "offset", orig, duration / steps)

func confetti(pos: Vector2) -> void:
	var particles := CPUParticles2D.new()
	particles.position = pos
	particles.amount = 20
	particles.lifetime = 1.0
	particles.emitting = true
	add_child(particles)
	var timer := get_tree().create_timer(1.5)
	timer.timeout.connect(particles.queue_free)
