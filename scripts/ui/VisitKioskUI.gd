extends PopupPanel

func _ready() -> void:
	var lbl := Label.new()
	lbl.text = "Visitar quiosque (LOCAL, read-only)"
	add_child(lbl)
	var close := Button.new()
	close.text = "Fechar"
	close.pressed.connect(hide)
	add_child(close)
