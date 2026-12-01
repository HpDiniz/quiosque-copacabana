extends PopupPanel
# Profile with the reusable player avatar (64x64 crisp) and avatar style selection.

const AVATAR_SCENE = preload("res://scenes/player/PlayerAvatar.tscn")
const VARIANT_LABELS := ["Local", "Turista"]
const STATE_LABELS := {"neutral": "Neutro", "happy": "Feliz", "thinking": "Pensativo"}

var _name_edit: LineEdit
var _lvl: Label
var _xp: Label
var _coins: Label
var _avatar: Control
var _variant_select: OptionButton
var _state_label: Label

func _ready() -> void:
	theme = load("res://resources/theme/Theme.tres")
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	vbox.add_child(header)
	_avatar = AVATAR_SCENE.instantiate()
	_avatar.display_size = 64
	header.add_child(_avatar)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(info)
	var title := Label.new()
	title.text = "Perfil"
	title.add_theme_font_size_override("font_size", 26)
	info.add_child(title)
	_name_edit = LineEdit.new()
	_name_edit.text = GameState.display_name
	_name_edit.text_changed.connect(func(t): GameState.set_display_name(t))
	info.add_child(_name_edit)

	var style_row := HBoxContainer.new()
	style_row.add_theme_constant_override("separation", 8)
	vbox.add_child(style_row)
	var style_label := Label.new()
	style_label.text = "Estilo:"
	style_row.add_child(style_label)
	_variant_select = OptionButton.new()
	for label in VARIANT_LABELS:
		_variant_select.add_item(label)
	_variant_select.select(GameState.AVATAR_VARIANTS.find(GameState.avatar_variant))
	_variant_select.custom_minimum_size = Vector2(180, 60)
	_variant_select.item_selected.connect(func(idx):
		GameState.set_avatar_variant(GameState.AVATAR_VARIANTS[idx]))
	style_row.add_child(_variant_select)

	_state_label = Label.new()
	vbox.add_child(_state_label)
	_lvl = Label.new()
	vbox.add_child(_lvl)
	_xp = Label.new()
	vbox.add_child(_xp)
	_coins = Label.new()
	vbox.add_child(_coins)
	var close := Button.new()
	close.text = "Fechar"
	close.custom_minimum_size = Vector2(0, 64)
	close.pressed.connect(hide)
	vbox.add_child(close)

	GameState.avatar_changed.connect(_on_avatar_changed)
	_refresh()

func _refresh() -> void:
	_lvl.text = "Nivel: %d" % GameState.level
	_xp.text = "XP: %d" % GameState.xp
	_coins.text = "Moedas: %d" % GameState.coins
	_update_avatar_labels(GameState.avatar_variant, GameState.avatar_state)

func _on_avatar_changed(variant_id: String, expression_id: String) -> void:
	_update_avatar_labels(variant_id, expression_id)

func _update_avatar_labels(variant_id: String, expression_id: String) -> void:
	var variant_idx := GameState.AVATAR_VARIANTS.find(variant_id)
	if variant_idx >= 0:
		_variant_select.select(variant_idx)
	_state_label.text = "Expressão: %s" % STATE_LABELS.get(expression_id, expression_id)
