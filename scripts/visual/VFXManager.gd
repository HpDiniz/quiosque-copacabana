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

func screen_shake(intensity: float = 5.0, duration: float = 0.2) -> void:
	# placeholder: requires Camera2D reference
	pass

func confetti(pos: Vector2) -> void:
	var particles := CPUParticles2D.new()
	particles.position = pos
	particles.amount = 20
	particles.lifetime = 1.0
	particles.emitting = true
	add_child(particles)
	var timer := get_tree().create_timer(1.5)
	timer.timeout.connect(particles.queue_free)
