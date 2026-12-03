extends CanvasLayer
# FurnitureShop — dedicated P3 furniture shop and ownership inventory.
# Buying only adds the item to GameState.furniture_inventory; placing is a
# separate action in ConstructionMode. Validation stays authoritative in
# ServerValidation.purchase_furniture and `duplicate` never grants a second item.

const CATEGORY_TITLES := {
	"cozinha": "Cozinha",
	"mesas": "Mesas",
	"cadeiras": "Cadeiras",
	"balcoes": "Balcões",
	"decoracao": "Decoração",
	"iluminacao": "Iluminação",
	"paredes": "Paredes",
	"portas": "Portas",
	"janelas": "Janelas",
	"pisos": "Pisos",
	"fachadas": "Fachadas",
	"externos": "Externos",
}
const CATEGORY_ORDER := [
	"cozinha", "mesas", "cadeiras", "balcoes", "decoracao", "iluminacao",
	"paredes", "portas", "janelas", "pisos", "fachadas", "externos",
]
const SELL_RATE := 0.6

var construction_ref: Node = null

var _tab: String = "shop"
var _category: String = "todos"
var _selected_id: String = ""
var _pending_purchase: Dictionary = {}
var _pending_sell: String = ""

var _root: Control
var _top_title: Label
var _build_button: Button
var _close_button: Button
var _detail_panel: PanelContainer
var _info_column: VBoxContainer
var _actions_column: VBoxContainer
var _coins_label: Label
var _stats_label: Label
var _shop_tab: Button
var _inventory_tab: Button
var _category_picker: OptionButton
var _list_box: GridContainer
var _empty_label: Label
var _preview: TextureRect
var _detail_title: Label
var _detail_info: Label
var _detail_state: Label
var _status_label: Label
var _primary_button: Button
var _place_button: Button
var _card_pool: Array = []


func _ready() -> void:
	layer = 30
	_build_ui()
	_apply_responsive()
	if not get_viewport().size_changed.is_connected(_apply_responsive):
		get_viewport().size_changed.connect(_apply_responsive)
	visible = false


func open_manager() -> void:
	_pending_purchase = {}
	_pending_sell = ""
	_set_game_ui(false)
	_refresh()
	visible = true


func close() -> void:
	_pending_purchase = {}
	_pending_sell = ""
	_set_game_ui(true)
	visible = false


# Hide the gameplay HUD while the shop covers the screen; the grid keeps
# rendering behind the dimmed backdrop for context.
func _set_game_ui(show_game: bool) -> void:
	var main := get_parent()
	if main == null:
		return
	var hud := main.get_node_or_null("UI/HUD")
	if hud:
		hud.visible = show_game
	var menu := main.get_node_or_null("UI/MenuButtons")
	if menu:
		menu.visible = show_game
	for control in get_tree().get_nodes_in_group("station_ui"):
		if is_instance_valid(control):
			control.visible = show_game


# --- Navigation ----------------------------------------------------------

func select_tab(tab: String) -> void:
	_tab = "inventory" if tab == "inventory" else "shop"
	_selected_id = ""
	_pending_purchase = {}
	_pending_sell = ""
	_refresh()


func select_category(category: String) -> void:
	if category != "todos" and not CATEGORY_TITLES.has(category):
		return
	_category = category
	_selected_id = ""
	_pending_purchase = {}
	_pending_sell = ""
	_refresh()


func select_item(item_id: String) -> void:
	_selected_id = item_id
	_pending_purchase = {}
	_pending_sell = ""
	_refresh()


# --- Purchase / sale -----------------------------------------------------

# First call arms the attempt and keeps its op_id; the second call confirms it.
# A duplicate reply is acknowledged without touching the inventory or coins.
func confirm_purchase(item_id: String) -> Dictionary:
	var item := Content.find_furniture(item_id)
	if item.is_empty():
		return _refuse("unknown_furniture", item_id)
	var level := int(item.get("level", 1))
	if GameState.level < level:
		return _refuse("level_too_low", item_id, level)
	var price := int(item.get("price", 0))
	if GameState.coins < price:
		return _refuse("insufficient_balance", item_id)
	if str(_pending_purchase.get("item_id", "")) != item_id:
		_pending_purchase = {
			"item_id": item_id,
			"op_id": "furniture_shop_%s_%s_%d" % [GameState.player_id, item_id, Time.get_ticks_usec()],
		}
		_detail_state.text = "Confirme a compra de %s por 🪙%d." % [str(item.get("name", item_id)), price]
		_refresh_actions()
		return {"ok": false, "reason": "confirmation_required"}

	var req := {
		"op_id": str(_pending_purchase.get("op_id", "")),
		"furniture_id": item_id,
		"claimed_cost": price,
	}
	var res: Dictionary = ServerValidation.purchase_furniture(req)
	_pending_purchase = {}
	if not bool(res.get("ok", false)):
		_refuse(str(res.get("reason", "error")), item_id)
		_refresh()
		return res
	if bool(res.get("duplicate", false)):
		_status_label.text = "Compra já processada."
	else:
		GameState.add_furniture_item(item_id, 1)
		SaveManager.force_save()
		_status_label.text = "Compra confirmada: %s. Já está no inventário." % str(item.get("name", item_id))
	_refresh()
	return res


func sell_stored(item_id: String) -> bool:
	var item := Content.find_furniture(item_id)
	if item.is_empty() or GameState.furniture_count(item_id) <= 0:
		_status_label.text = "Nenhuma unidade guardada. Itens em uso precisam ser removidos no modo construção."
		_refresh_actions()
		return false
	if _pending_sell != item_id:
		_pending_sell = item_id
		_detail_state.text = "Toque em Vender de novo para confirmar."
		_refresh_actions()
		return false
	_pending_sell = ""
	if not GameState.take_furniture_item(item_id, 1):
		return false
	var refund := maxi(int(float(item.get("price", 0)) * SELL_RATE), 0)
	GameState.add_coins(refund)
	SaveManager.force_save()
	_status_label.text = "Vendido por %d moedas." % refund
	_refresh()
	return true


func place_item(item_id: String) -> bool:
	if GameState.furniture_count(item_id) <= 0:
		_status_label.text = "Compre o item antes de posicionar."
		return false
	if construction_ref == null or not construction_ref.has_method("open_inventory_item"):
		_status_label.text = "Modo construção indisponível."
		return false
	close()
	return construction_ref.open_inventory_item(item_id)


func _refuse(reason: String, item_id: String, level: int = 0) -> Dictionary:
	var item := Content.find_furniture(item_id)
	var name := str(item.get("name", item_id))
	match reason:
		"level_too_low":
			_status_label.text = "Compra recusada: nível insuficiente para %s (nível %d necessário)." % [name, level]
		"insufficient_balance":
			_status_label.text = "Compra recusada: saldo insuficiente para %s." % name
		"unknown_furniture":
			_status_label.text = "Compra recusada: item desconhecido."
		"server_validation_required":
			_status_label.text = "Compra recusada: validação do servidor indisponível."
		_:
			_status_label.text = "Compra recusada: %s." % reason
	return {"ok": false, "reason": reason}


func _sell_price(item_id: String) -> int:
	var item := Content.find_furniture(item_id)
	return maxi(int(float(item.get("price", 0)) * SELL_RATE), 0)


# --- UI construction -----------------------------------------------------

func _build_ui() -> void:
	_root = Control.new()
	_root.name = "ShopRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.theme = load("res://resources/theme/Theme.tres")
	add_child(_root)

	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.03, 0.05, 0.62)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(backdrop)

	var top := PanelContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 16
	top.offset_top = 16
	top.offset_right = -16
	top.offset_bottom = 112
	_style_panel(top)
	_root.add_child(top)
	var top_margin := _margin(top, 12)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	top_margin.add_child(top_row)
	_top_title = Label.new()
	_top_title.text = "🛋️ Loja de Móveis"
	_top_title.add_theme_font_size_override("font_size", 28)
	top_row.add_child(_top_title)
	_stats_label = Label.new()
	_stats_label.add_theme_font_size_override("font_size", 20)
	_stats_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top_row.add_child(_stats_label)
	_coins_label = Label.new()
	_coins_label.add_theme_font_size_override("font_size", 22)
	top_row.add_child(_coins_label)
	_build_button = Button.new()
	_build_button.name = "BuildButton"
	_build_button.text = "🔨 Construir"
	_build_button.custom_minimum_size = Vector2(150, 64)
	_build_button.pressed.connect(_open_construction)
	top_row.add_child(_build_button)
	_close_button = Button.new()
	_close_button.name = "CloseButton"
	_close_button.text = "✕"
	_close_button.custom_minimum_size = Vector2(64, 64)
	_close_button.pressed.connect(close)
	top_row.add_child(_close_button)

	var tabs_panel := PanelContainer.new()
	tabs_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	tabs_panel.offset_left = 16
	tabs_panel.offset_top = 120
	tabs_panel.offset_right = -16
	tabs_panel.offset_bottom = 200
	_style_panel(tabs_panel)
	_root.add_child(tabs_panel)
	var tabs_margin := _margin(tabs_panel, 10)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	tabs_margin.add_child(tabs)
	_shop_tab = Button.new()
	_shop_tab.name = "ShopTab"
	_shop_tab.text = "Loja"
	_shop_tab.custom_minimum_size = Vector2(150, 60)
	_shop_tab.pressed.connect(func(): select_tab("shop"))
	tabs.add_child(_shop_tab)
	_inventory_tab = Button.new()
	_inventory_tab.name = "InventoryTab"
	_inventory_tab.text = "Inventário"
	_inventory_tab.custom_minimum_size = Vector2(190, 60)
	_inventory_tab.pressed.connect(func(): select_tab("inventory"))
	tabs.add_child(_inventory_tab)
	_category_picker = OptionButton.new()
	_category_picker.name = "CategoryPicker"
	_category_picker.custom_minimum_size = Vector2(280, 60)
	_category_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_category_picker.add_item("Todas as categorias")
	for cat in CATEGORY_ORDER:
		_category_picker.add_item(str(CATEGORY_TITLES[cat]))
	_category_picker.item_selected.connect(func(index: int):
		select_category("todos" if index == 0 else CATEGORY_ORDER[index - 1]))
	tabs.add_child(_category_picker)

	var list_panel := PanelContainer.new()
	list_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	list_panel.offset_left = 16
	list_panel.offset_top = 208
	list_panel.offset_right = -16
	list_panel.offset_bottom = -360
	_style_panel(list_panel)
	_root.add_child(list_panel)
	var list_margin := _margin(list_panel, 12)
	var list_column := VBoxContainer.new()
	list_column.add_theme_constant_override("separation", 8)
	list_margin.add_child(list_column)
	_empty_label = Label.new()
	_empty_label.name = "EmptyLabel"
	_empty_label.text = "Sua mochila está vazia nesta categoria. Visite a Loja."
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_label.add_theme_font_size_override("font_size", 20)
	_empty_label.add_theme_color_override("font_color", Color(0.72, 0.72, 0.72))
	_empty_label.visible = false
	list_column.add_child(_empty_label)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_column.add_child(scroll)
	_list_box = GridContainer.new()
	_list_box.name = "FurnitureCards"
	_list_box.columns = 2
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("h_separation", 8)
	_list_box.add_theme_constant_override("v_separation", 8)
	scroll.add_child(_list_box)

	_detail_panel = PanelContainer.new()
	var detail := _detail_panel
	detail.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	detail.offset_left = 16
	detail.offset_top = -344
	detail.offset_right = -16
	detail.offset_bottom = -16
	_style_panel(detail)
	_root.add_child(detail)
	var detail_margin := _margin(detail, 12)
	var detail_row := HBoxContainer.new()
	detail_row.add_theme_constant_override("separation", 16)
	detail_margin.add_child(detail_row)
	_preview = TextureRect.new()
	_preview.name = "Preview"
	_preview.custom_minimum_size = Vector2(220, 220)
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	detail_row.add_child(_preview)
	var info_column := VBoxContainer.new()
	_info_column = info_column
	info_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_column.add_theme_constant_override("separation", 4)
	detail_row.add_child(info_column)
	_detail_title = Label.new()
	_detail_title.name = "DetailTitle"
	_detail_title.add_theme_font_size_override("font_size", 24)
	info_column.add_child(_detail_title)
	_detail_info = Label.new()
	_detail_info.name = "DetailInfo"
	_detail_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_column.add_child(_detail_info)
	_detail_state = Label.new()
	_detail_state.name = "DetailState"
	_detail_state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_column.add_child(_detail_state)
	_status_label = Label.new()
	_status_label.name = "StatusLabel"
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 16)
	info_column.add_child(_status_label)
	var actions := VBoxContainer.new()
	_actions_column = actions
	actions.custom_minimum_size = Vector2(280, 0)
	actions.add_theme_constant_override("separation", 8)
	detail_row.add_child(actions)
	_primary_button = Button.new()
	_primary_button.name = "PrimaryButton"
	_primary_button.custom_minimum_size = Vector2(0, 72)
	_primary_button.pressed.connect(_on_primary)
	actions.add_child(_primary_button)
	_place_button = Button.new()
	_place_button.name = "PlaceButton"
	_place_button.text = "Colocar na grade"
	_place_button.custom_minimum_size = Vector2(0, 72)
	_place_button.pressed.connect(func():
		if _selected_id != "":
			place_item(_selected_id))
	actions.add_child(_place_button)


func _apply_responsive() -> void:
	var width: float = get_viewport().get_visible_rect().size.x
	var compact := width < 900.0
	if _list_box:
		_list_box.columns = 1 if compact else 2
	for card in _card_pool:
		card.custom_minimum_size.x = 0 if compact else 460
	if _top_title:
		_top_title.add_theme_font_size_override("font_size", 20 if compact else 28)
	if _coins_label:
		_coins_label.add_theme_font_size_override("font_size", 18 if compact else 22)
	if _stats_label:
		_stats_label.add_theme_font_size_override("font_size", 15 if compact else 20)
	if _build_button:
		_build_button.text = "🔨" if compact else "🔨 Construir"
		_build_button.custom_minimum_size = Vector2(64 if compact else 150, 56 if compact else 64)
	if _close_button:
		_close_button.custom_minimum_size = Vector2(56 if compact else 64, 56 if compact else 64)
	if _preview:
		_preview.custom_minimum_size = Vector2(140 if compact else 220, 140 if compact else 220)
	if _actions_column:
		_actions_column.custom_minimum_size = Vector2(190 if compact else 280, 0)
	if _detail_panel:
		_detail_panel.offset_top = -300 if compact else -344
		_detail_panel.offset_bottom = -12 if compact else -16
	if _detail_title:
		_detail_title.add_theme_font_size_override("font_size", 20 if compact else 24)
	for label in [_detail_info, _detail_state]:
		label.add_theme_font_size_override("font_size", 15 if compact else 16)
	if _status_label:
		_status_label.add_theme_font_size_override("font_size", 13 if compact else 16)


func _style_panel(panel: PanelContainer) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.09, 0.12, 0.96)
	style.set_corner_radius_all(14)
	panel.add_theme_stylebox_override("panel", style)


func _margin(parent: Control, amount: int) -> MarginContainer:
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, amount)
	parent.add_child(margin)
	return margin


# --- Refresh -------------------------------------------------------------

func _refresh() -> void:
	if _list_box == null:
		return
	_coins_label.text = "🪙 %d" % GameState.coins
	var compact := get_viewport().get_visible_rect().size.x < 900.0
	_stats_label.text = ("Nível %d · XP %d" if compact else "Nível %d   XP %d") % [GameState.level, GameState.xp]
	_shop_tab.disabled = _tab == "shop"
	_inventory_tab.disabled = _tab == "inventory"
	var entries := _entries_for_tab()
	if _selected_id == "" and not entries.is_empty():
		_selected_id = str(entries[0]["item"].get("id", ""))
	if not entries.is_empty() and not _entries_have(entries, _selected_id):
		_selected_id = str(entries[0]["item"].get("id", ""))
	_render_cards(entries)
	_empty_label.visible = entries.is_empty()
	_update_detail(_find_entry(entries, _selected_id))


func _entries_for_tab() -> Array:
	var out: Array = []
	if _tab == "shop":
		for item in Content.furniture:
			if _category != "todos" and str(item.get("category", "")) != _category:
				continue
			out.append({"item": item, "count": GameState.furniture_count(str(item.get("id", "")))})
	else:
		for item in Content.furniture:
			var item_id := str(item.get("id", ""))
			if _category != "todos" and str(item.get("category", "")) != _category:
				continue
			var stored := GameState.furniture_count(item_id)
			var in_use := GameState.furniture_in_use(item_id)
			if stored <= 0 and in_use <= 0:
				continue
			out.append({"item": item, "count": stored, "in_use": in_use})
	return out


func _entries_have(entries: Array, item_id: String) -> bool:
	for entry in entries:
		if str(entry["item"].get("id", "")) == item_id:
			return true
	return false


func _find_entry(entries: Array, item_id: String) -> Dictionary:
	for entry in entries:
		if str(entry["item"].get("id", "")) == item_id:
			return entry
	return {}


func _render_cards(entries: Array) -> void:
	while _card_pool.size() < entries.size():
		var card := Button.new()
		card.custom_minimum_size = Vector2(0 if get_viewport().get_visible_rect().size.x < 900.0 else 460, 84)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.clip_text = true
		card.expand_icon = true
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.add_theme_constant_override("icon_max_width", 48)
		card.add_theme_color_override("font_color", Color(0.95, 0.93, 0.86))
		card.add_theme_color_override("font_hover_color", Color(1, 0.98, 0.9))
		card.add_theme_color_override("font_pressed_color", Color(0.14, 0.11, 0.08))
		card.add_theme_color_override("font_disabled_color", Color(0.62, 0.62, 0.62))
		card.pressed.connect(_on_card_pressed.bind(card))
		_list_box.add_child(card)
		_card_pool.append(card)
	for i in range(_card_pool.size()):
		var card: Button = _card_pool[i]
		if i >= entries.size():
			card.visible = false
			continue
		card.visible = true
		_configure_card(card, entries[i])


func _card_style(selected: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.15, 0.20, 0.98) if not selected else Color(0.18, 0.24, 0.28, 1.0)
	style.border_color = Color(0.31, 0.80, 0.77, 1.0) if selected else Color(0.25, 0.30, 0.36, 1.0)
	style.set_border_width_all(3 if selected else 1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	return style


func _configure_card(card: Button, entry: Dictionary) -> void:
	var item: Dictionary = entry["item"]
	var item_id := str(item.get("id", ""))
	var count := int(entry.get("count", 0))
	var in_use := int(entry.get("in_use", 0))
	card.set_meta("item_id", item_id)
	card.set_meta("selected", item_id == _selected_id)
	card.icon = load(str(item.get("sprite", "")))
	card.modulate = Color.WHITE
	card.disabled = false
	card.add_theme_stylebox_override("normal", _card_style(item_id == _selected_id))
	card.add_theme_stylebox_override("hover", _card_style(item_id == _selected_id))
	card.add_theme_stylebox_override("pressed", _card_style(true))
	card.add_theme_stylebox_override("focus", _card_style(item_id == _selected_id))
	card.add_theme_color_override("font_color", Color(0.95, 0.93, 0.86))
	card.add_theme_color_override("font_pressed_color", Color(0.14, 0.11, 0.08))
	card.add_theme_color_override("font_disabled_color", Color(0.62, 0.62, 0.62))
	var fp = item.get("footprint", [1, 1])
	if _tab == "shop":
		var price := int(item.get("price", 0))
		card.text = "%s — 🪙%d — %dx%d — %s" % [
			str(item.get("name", item_id)), price, int(fp[0]), int(fp[1]),
			str(CATEGORY_TITLES.get(str(item.get("category", "")), ""))]
		if count > 0:
			card.text += " · x%d guardado" % count
		if GameState.level < int(item.get("level", 1)):
			card.modulate = Color(0.55, 0.55, 0.55, 1.0)
			card.tooltip_text = "%s\nRequer nível %d." % [str(item.get("description", "")), int(item.get("level", 1))]
		elif GameState.coins < price:
			card.add_theme_color_override("font_color", Color(1.0, 0.42, 0.25))
			card.tooltip_text = "%s\nSaldo insuficiente." % str(item.get("description", ""))
		else:
			card.tooltip_text = str(item.get("description", ""))
	else:
		card.text = "%s — x%d guardado" % [str(item.get("name", item_id)), count]
		if in_use > 0:
			card.text += " · %d em uso" % in_use
		card.disabled = count <= 0
		card.tooltip_text = "Coloque este item no modo construção." if count > 0 else "Nenhuma unidade guardada."
		if item_id == _selected_id:
			card.modulate = Color(1.0, 0.95, 0.75)


func _on_card_pressed(card: Button) -> void:
	select_item(str(card.get_meta("item_id", "")))


func _update_detail(entry: Dictionary) -> void:
	if entry.is_empty():
		_preview.texture = null
		_detail_title.text = "Nenhum item"
		_detail_info.text = "Selecione um móvel para ver os detalhes."
		_detail_state.text = ""
		_primary_button.visible = false
		_place_button.visible = false
		return
	var item: Dictionary = entry["item"]
	var item_id := str(item.get("id", ""))
	var count := int(entry.get("count", 0))
	var in_use := int(entry.get("in_use", 0))
	_preview.texture = load(str(item.get("sprite", "")))
	_detail_title.text = str(item.get("name", item_id))
	var fp = item.get("footprint", [1, 1])
	var price := int(item.get("price", 0))
	_detail_info.text = "%s\nOcupa %dx%d · Nível %d · 🪙%d" % [
		str(item.get("description", "")), int(fp[0]), int(fp[1]),
		int(item.get("level", 1)), price]
	if _tab == "shop":
		_detail_info.text += "\nGuardado: %d · Em uso: %d" % [count, GameState.furniture_in_use(item_id)]
		_place_button.visible = false
		_primary_button.visible = true
		if GameState.level < int(item.get("level", 1)):
			_detail_state.text = "🔒 Nível %d necessário." % int(item.get("level", 1))
			_primary_button.disabled = true
		elif GameState.coins < price:
			_detail_state.text = "Saldo insuficiente."
			_primary_button.disabled = true
		else:
			_detail_state.text = "Disponível para compra."
			_primary_button.disabled = false
	else:
		_detail_info.text += "\nGuardado: %d · Em uso: %d" % [count, in_use]
		_place_button.visible = true
		_place_button.disabled = count <= 0
		_primary_button.visible = true
		_primary_button.disabled = count <= 0
		if count <= 0:
			_detail_state.text = "Em uso no quiosque. Remova no modo construção para vender."
		else:
			_detail_state.text = "Pronto para posicionar ou vender."
	_refresh_actions()


func _refresh_actions() -> void:
	var item := Content.find_furniture(_selected_id)
	if item.is_empty():
		return
	if _tab == "shop":
		var price := int(item.get("price", 0))
		if str(_pending_purchase.get("item_id", "")) == _selected_id:
			_primary_button.text = "Confirmar compra 🪙%d" % price
		else:
			_primary_button.text = "Comprar 🪙%d" % price
	else:
		var count := GameState.furniture_count(_selected_id)
		if str(_pending_sell) == _selected_id:
			_primary_button.text = "Confirmar venda 🪙%d" % _sell_price(_selected_id)
		else:
			_primary_button.text = "Vender 1 🪙%d" % _sell_price(_selected_id)
		_primary_button.disabled = count <= 0
		_place_button.disabled = count <= 0


func _on_primary() -> void:
	if _selected_id == "":
		return
	if _tab == "shop":
		confirm_purchase(_selected_id)
	else:
		sell_stored(_selected_id)


func _open_construction() -> void:
	if construction_ref == null:
		return
	close()
	construction_ref.enter()
