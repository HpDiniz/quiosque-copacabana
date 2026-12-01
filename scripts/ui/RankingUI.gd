extends PopupPanel

const AVATAR_SCENE = preload("res://scenes/player/PlayerAvatar.tscn")

func _ready() -> void:
	theme = load("res://resources/theme/Theme.tres")
	var vbox := VBoxContainer.new()
	add_child(vbox)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	vbox.add_child(header)
	var avatar = AVATAR_SCENE.instantiate()
	avatar.display_size = 48
	header.add_child(avatar)
	var lbl := Label.new()
	lbl.text = "Ranking (LOCAL)"
	lbl.add_theme_font_size_override("font_size", 24)
	header.add_child(lbl)
	var close := Button.new()
	close.text = "Fechar"
	close.custom_minimum_size = Vector2(0, 64)
	close.pressed.connect(hide)
	vbox.add_child(close)
