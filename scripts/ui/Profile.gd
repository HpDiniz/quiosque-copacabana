extends PopupPanel

var _name_edit: LineEdit
var _lvl: Label
var _xp: Label
var _coins: Label

func _ready() -> void:
	theme = load("res://resources/theme/Theme.tres")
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
	var close := Button.new()
	close.text = "Fechar"
	close.pressed.connect(hide)
	vbox.add_child(close)
	_refresh()
	GameState.state_changed.connect(_refresh)

func _refresh() -> void:
	_lvl.text = "Nivel: %d" % GameState.level
	_xp.text = "XP: %d" % GameState.xp
	_coins.text = "Moedas: %d" % GameState.coins
