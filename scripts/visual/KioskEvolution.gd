extends Node
# KioskEvolution: troca visual do quiosque por nivel.

func _ready() -> void:
	GameState.level_changed.connect(_on_level)

func _on_level(_l: int) -> void:
	# placeholder: tier based on level
	pass

static func tier_for_level(l: int) -> int:
	if l >= 16: return 3
	if l >= 11: return 2
	if l >= 6: return 1
	return 0
