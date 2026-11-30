extends Control

var _name_edit: LineEdit
var _lvl: Label
var _xp: Label
var _coins: Label

func _ready() -> void:
	var vbox := VBoxContainer.new()
	add_child(vbox)
	var title := Label.new()
	title.text = "Perfil"
	vbox.add_child(title)
	_name_edit = LineEdit.new()
	_name_edit.text = GameState.display_name
	_name_edit.text_changed.connect(func(t): GameState.set_display_name(t))
	vbox.add_child(_name_edit)
	_lvl = Label.new()
	vbox.add_child(_lvl)
	_xp = Label.new()
	vbox.add_child(_xp)
	_coins = Label.new()
	vbox.add_child(_coins)
	# Login Google (only in local mode)
	if SupabaseClient.mode == SupabaseClient.Mode.LOCAL:
		var login_btn := Button.new()
		login_btn.text = "Login Google"
		login_btn.pressed.connect(func(): SupabaseClient.sign_in_google())
		vbox.add_child(login_btn)
	var close := Button.new()
	close.text = "Fechar"
	close.pressed.connect(queue_free)
	vbox.add_child(close)
	_refresh()
	GameState.state_changed.connect(_refresh)

func _refresh() -> void:
	_lvl.text = "Nivel: %d" % GameState.level
	_xp.text = "XP: %d" % GameState.xp
	_coins.text = "Moedas: %d" % GameState.coins
