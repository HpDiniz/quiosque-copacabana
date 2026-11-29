extends Control

func _ready() -> void:
	var lbl := Label.new()
	lbl.text = "Perfil: %s - Nivel %d" % [GameState.display_name, GameState.level]
	add_child(lbl)
