extends PopupPanel

func _ready() -> void:
	var lbl := Label.new()
	lbl.text = "Visitar quiosque (LOCAL, read-only)"
	add_child(lbl)
	var close := Button.new()
	close.text = "Fechar"
	close.pressed.connect(queue_free)
	add_child(close)
