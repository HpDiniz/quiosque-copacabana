extends Control

func _ready() -> void:
	_build()

func _build() -> void:
	for ch in get_children():
		ch.queue_free()
	var vbox := VBoxContainer.new()
	add_child(vbox)
	var title := Label.new()
	title.text = "Perfil"
	vbox.add_child(title)
	var name_edit := LineEdit.new()
	name_edit.text = GameState.display_name
	name_edit.text_changed.connect(func(t): GameState.display_name = t)
	vbox.add_child(name_edit)
	var lvl := Label.new()
	lvl.text = "Nivel: %d" % GameState.level
	vbox.add_child(lvl)
	var xp := Label.new()
	xp.text = "XP: %d" % GameState.xp
	vbox.add_child(xp)
	var coins := Label.new()
	coins.text = "Moedas: %d" % GameState.coins
	vbox.add_child(coins)
	var close := Button.new()
	close.text = "Fechar"
	close.pressed.connect(queue_free)
	vbox.add_child(close)
	GameState.state_changed.connect(func(): _build(), CONNECT_ONE_SHOT)
