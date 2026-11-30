extends Node
# VFXManager: floating text, particles, screen shake.

func spawn_floating_text(pos: Vector2, text: String, color: Color = Color.WHITE) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.position = pos
	lbl.modulate = color
	add_child(lbl)

func screen_shake(intensity: float = 5.0, duration: float = 0.2) -> void:
	pass
