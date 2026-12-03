extends Node2D
# ConstructionMode: comprar, posicionar, mover, girar, remover e vender móveis.
# Owns the construction UI and spawned furniture nodes; GridPlacement remains
# the single source of truth for positions and GameState persists everything.

signal mode_changed(active: bool)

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
const DEFAULT_IDS := ["quiosque", "cozinha1", "cozinha2", "cozinha3", "cozinha4"]

var main_ref: Node
var grid_view: Node
var active: bool = false

var preview_item: Dictionary = {}
var preview_tile: Vector2i = Vector2i(-1, -1)
var preview_rotation: int = 0
var preview_valid: bool = false
var preview_from_inventory: bool = false

var selected_instance: String = ""
var selected_item: Dictionary = {}

var _nodes: Dictionary = {}
var _preview_sprite: Sprite2D
var _ui_layer: CanvasLayer
var _root: Control
var _coins_label: Label
var _stats_label: Label
var _status_label: Label
var _list_box: GridContainer
var _shop_tab: Button
var _inventory_tab: Button
var _category_picker: OptionButton
var _category: String = "todos"
var _tab: String = "shop"
var _btn_rotate: Button
var _btn_remove: Button
var _btn_sell: Button
var _btn_confirm: Button
var _card_pool: Array = []
var _pending_purchase: Dictionary = {}
var _pending_sell_instance: String = ""

var _touch_count: int = 0
var _multi_touch: bool = false
var _press_tile: Vector2i = Vector2i(-1, -1)
var _press_msec: int = 0
var _dragging: bool = false
var _drag_valid: bool = false
var _ignore_release: bool = false


func _ready() -> void:
	_build_ui()
	set_process_unhandled_input(true)


func setup(main_node: Node, view: Node) -> void:
	main_ref = main_node
	grid_view = view
	_restore_placed_furniture()
	_refresh_ui()


# --- Mode lifecycle ------------------------------------------------------

func enter() -> void:
	if active:
		return
	active = true
	grid_view.input_enabled = false
	_toggle_game_ui(false)
	_ui_layer.visible = true
	_cancel_preview()
	_clear_selection()
	_refresh_ui()
	mode_changed.emit(true)


func exit() -> void:
	if not active:
		return
	active = false
	_cancel_preview()
	_clear_selection()
	grid_view.input_enabled = true
	grid_view.clear_placement_preview()
	_ui_layer.visible = false
	_toggle_game_ui(true)
	mode_changed.emit(false)


func open_with_item(item_id: String) -> void:
	enter()
	arm_inventory(item_id)


# Opens the construction inventory already armed for an owned item. Used by the
# dedicated furniture shop and the Asset Manager.
func open_inventory_item(item_id: String) -> bool:
	enter()
	return arm_inventory(item_id)


func _toggle_game_ui(show_game: bool) -> void:
	if main_ref == null:
		return
	var hud := main_ref.get_node_or_null("UI/HUD")
	var menu := main_ref.get_node_or_null("UI/MenuButtons")
	if hud:
		hud.visible = show_game
	if menu:
		menu.visible = show_game
	# Station controls belong to the gameplay layer; hide them while building so
	# the grid stays tappable and readable.
	for control in get_tree().get_nodes_in_group("station_ui"):
		if is_instance_valid(control):
			control.visible = show_game


# --- Shop / inventory arming --------------------------------------------

func arm_item(item_id: String) -> bool:
	var item := Content.find_furniture(item_id)
	if item.is_empty():
		return false
	preview_item = item
	preview_from_inventory = false
	preview_rotation = 0
	preview_tile = Vector2i(-1, -1)
	preview_valid = false
	_clear_selection()
	grid_view.clear_placement_preview()
	_remove_preview_sprite()
	_status_label.text = "Toque na grade para posicionar %s." % str(item.get("name", item_id))
	_refresh_ui()
	return true


func arm_inventory(item_id: String) -> bool:
	if GameState.furniture_count(item_id) <= 0:
		return false
	if not arm_item(item_id):
		return false
	preview_from_inventory = true
	_status_label.text = "Toque na grade para colocar %s do inventário." % str(preview_item.get("name", item_id))
	_refresh_ui()
	return true


func rotate_preview() -> void:
	if preview_item.is_empty():
		return
	preview_rotation = (preview_rotation + 90) % 360
	if preview_tile.x >= 0:
		preview_at(preview_tile)
	_update_preview_sprite()
	_refresh_ui()


func preview_at(tile: Vector2i) -> bool:
	if preview_item.is_empty():
		return false
	var footprint := _footprint_of(preview_item)
	preview_tile = tile
	preview_valid = _can_place(tile, footprint, preview_rotation)
	grid_view.show_placement_preview(tile, footprint, preview_rotation, preview_valid)
	_update_preview_sprite()
	_status_label.text = "Válido: confirme com outro toque." if preview_valid else "Inválido: sobreposição ou fora da grade."
	_refresh_ui()
	return preview_valid


func confirm_preview() -> String:
	if preview_item.is_empty() or not preview_valid or preview_tile.x < 0:
		return ""
	var item_id := str(preview_item.get("id", ""))
	var footprint := _footprint_of(preview_item)
	# Re-check immediately before mutating the model or spending coins.
	if not _can_place(preview_tile, footprint, preview_rotation):
		preview_valid = false
		return ""
	if preview_from_inventory:
		if not GameState.take_furniture_item(item_id, 1):
			_status_label.text = "Item não está mais no inventário."
			return ""
	else:
		# P3: purchasing and placing are separate actions. Only owned items can
		# be positioned; the dedicated shop is the single purchase entry point.
		_status_label.text = "Compre na loja antes de posicionar."
		return ""
	var instance_id := _place_item(preview_item, preview_tile, preview_rotation)
	if instance_id == "":
		# Atomic rollback: never keep coins/inventory spent without a placement.
		if preview_from_inventory:
			GameState.add_furniture_item(item_id, 1)
		else:
			GameState.add_coins(int(preview_item.get("price", 0)))
		return ""
	var placed_name := str(preview_item.get("name", item_id))
	_cancel_preview()
	_clear_selection()
	SaveManager.force_save()
	_status_label.text = "Colocado: %s." % placed_name
	_refresh_ui()
	return instance_id


# --- Placed object editing ----------------------------------------------

func select_at(tile: Vector2i) -> bool:
	var id := _instance_at(tile)
	if id == "":
		_clear_selection()
		_refresh_ui()
		return false
	var data: Dictionary = GameState.grid.get_placement(id)
	var item := Content.find_furniture(str(data.get("definition_id", "")))
	if item.is_empty():
		_clear_selection()
		return false
	selected_instance = id
	selected_item = item
	_cancel_preview()
	grid_view.show_placement_preview(data["position"], data["footprint"], int(data["rotation"]), true)
	_status_label.text = "%s selecionado: arraste, gire, remova ou venda." % str(item.get("name", id))
	_refresh_ui()
	return true


func move_selected(tile: Vector2i) -> bool:
	if selected_instance == "":
		return false
	var data: Dictionary = GameState.grid.get_placement(selected_instance)
	if data.is_empty():
		return false
	var footprint: Vector2i = data["footprint"]
	var rotation := int(data["rotation"])
	if not _can_place(tile, footprint, rotation, selected_instance):
		grid_view.show_placement_preview(tile, footprint, rotation, false)
		_drag_valid = false
		return false
	GameState.grid.placements[selected_instance]["position"] = tile
	_position_node(selected_instance)
	grid_view.show_placement_preview(tile, footprint, rotation, true)
	_drag_valid = true
	return true


func rotate_selected() -> bool:
	if selected_instance == "":
		return false
	var data: Dictionary = GameState.grid.get_placement(selected_instance)
	if data.is_empty():
		return false
	var new_rot := (int(data["rotation"]) + 90) % 360
	var pos: Vector2i = data["position"]
	var footprint: Vector2i = data["footprint"]
	if not _can_place(pos, footprint, new_rot, selected_instance):
		_status_label.text = "Rotação inválida nesta posição."
		return false
	GameState.grid.placements[selected_instance]["rotation"] = new_rot
	_position_node(selected_instance)
	grid_view.show_placement_preview(pos, footprint, new_rot, true)
	SaveManager.force_save()
	_refresh_ui()
	return true


func remove_selected() -> bool:
	if not _take_selected():
		return false
	GameState.add_furniture_item(str(selected_item.get("id", "")), 1)
	SaveManager.force_save()
	_status_label.text = "Movido para o inventário."
	selected_instance = ""
	selected_item = {}
	grid_view.clear_placement_preview()
	_refresh_ui()
	return true


func sell_selected() -> bool:
	if not _take_selected():
		return false
	var refund := sell_price(selected_item)
	GameState.add_coins(refund)
	SaveManager.force_save()
	_status_label.text = "Vendido por %d moedas." % refund
	selected_instance = ""
	selected_item = {}
	grid_view.clear_placement_preview()
	_refresh_ui()
	return true


# The UI requires a second tap before selling a placed item, so a long-press or
# accidental touch cannot discard a piece the player is still using.
func _sell_with_confirmation() -> void:
	if selected_instance == "":
		return
	if _pending_sell_instance != selected_instance:
		_pending_sell_instance = selected_instance
		_status_label.text = "Toque em Vender de novo para confirmar a venda de %s." % str(
			selected_item.get("name", selected_instance))
		return
	_pending_sell_instance = ""
	sell_selected()


func sell_price(item: Dictionary) -> int:
	return maxi(int(float(item.get("price", 0)) * 0.6), 0)


func _take_selected() -> bool:
	if selected_instance == "":
		return false
	if not GameState.grid.release(selected_instance):
		return false
	_free_node(selected_instance)
	return true


# --- Internal placement -------------------------------------------------

func _place_item(item: Dictionary, tile: Vector2i, rotation: int, forced_id: String = "") -> String:
	var id: String = GameState.grid.place(
		tile.x, tile.y, _footprint_of(item), rotation, str(item.get("id", "")), forced_id)
	if id == "":
		return ""
	_spawn_object(id, item)
	return id


func _spawn_object(instance_id: String, item: Dictionary) -> void:
	if _nodes.has(instance_id):
		return
	var data: Dictionary = GameState.grid.get_placement(instance_id)
	if data.is_empty():
		return
	var node := Node2D.new()
	node.name = "Furniture_%s" % instance_id
	var sprite := Sprite2D.new()
	var texture = load(str(item.get("sprite", "")))
	if texture != null:
		sprite.texture = texture
		var flat := bool(item.get("functional", {}).get("flat", false))
		if not flat:
			sprite.offset = Vector2(0, -texture.get_height() / 2.0 + 12.0)
	node.add_child(sprite)
	node.set_meta("flat", bool(item.get("functional", {}).get("flat", false)))
	add_child(node)
	_nodes[instance_id] = node
	_position_node(instance_id)


func _position_node(instance_id: String) -> void:
	if not _nodes.has(instance_id):
		return
	var data: Dictionary = GameState.grid.get_placement(instance_id)
	if data.is_empty():
		return
	var node: Node2D = _nodes[instance_id]
	node.position = grid_view.footprint_world_center(data["position"], data["footprint"], int(data["rotation"]))
	if bool(node.get_meta("flat", false)):
		node.z_index = 2
	else:
		node.z_index = 12 + int(data["position"].x) + int(data["position"].y)


func _restore_placed_furniture() -> void:
	for instance_id in GameState.grid.placements.keys():
		if DEFAULT_IDS.has(instance_id):
			continue
		var data: Dictionary = GameState.grid.get_placement(instance_id)
		var item := Content.find_furniture(str(data.get("definition_id", "")))
		if item.is_empty():
			continue
		_spawn_object(instance_id, item)


func _instance_at(tile: Vector2i) -> String:
	if not GameState.grid.is_tile_occupied(tile.x, tile.y):
		return ""
	for instance_id in GameState.grid.placements.keys():
		if DEFAULT_IDS.has(instance_id):
			continue
		var data: Dictionary = GameState.grid.get_placement(instance_id)
		var size: Vector2i = GameState.grid.rotated_size(data["footprint"], int(data["rotation"]))
		var pos: Vector2i = data["position"]
		if tile.x >= pos.x and tile.x < pos.x + size.x and tile.y >= pos.y and tile.y < pos.y + size.y:
			return instance_id
	return ""


func _footprint_of(item: Dictionary) -> Vector2i:
	var fp = item.get("footprint", [1, 1])
	if typeof(fp) == TYPE_ARRAY and fp.size() >= 2:
		return Vector2i(maxi(int(fp[0]), 1), maxi(int(fp[1]), 1))
	return Vector2i(1, 1)


# Grid rules plus reserved (non-walkable) tiles such as the entrance path.
func _can_place(tile: Vector2i, footprint: Vector2i, rotation: int, ignore_id: String = "") -> bool:
	if not GameState.grid.can_place(tile.x, tile.y, footprint, rotation, ignore_id):
		return false
	var size: Vector2i = GameState.grid.rotated_size(footprint, rotation)
	for dx in range(size.x):
		for dy in range(size.y):
			if grid_view.blocked_tiles.has(Vector2i(tile.x + dx, tile.y + dy)):
				return false
	return true


func _free_node(instance_id: String) -> void:
	if _nodes.has(instance_id):
		var node: Node = _nodes[instance_id]
		_nodes.erase(instance_id)
		if is_instance_valid(node):
			node.queue_free()


# --- Input ---------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_count += 1
			if _touch_count > 1:
				# Two-finger gesture: let zoom/pan pass through to the camera.
				_multi_touch = true
				return
			_on_press(_event_world(event.position))
			get_viewport().set_input_as_handled()
		else:
			_touch_count = maxi(_touch_count - 1, 0)
			if _touch_count == 0:
				if _multi_touch:
					_multi_touch = false
					_dragging = false
					return
				_on_release(_event_world(event.position))
				get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if _touch_count > 1:
			return
		_on_drag(_event_world(event.position))
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_touch_count = 1
			_on_press(_event_world(event.position))
		else:
			_touch_count = 0
			_on_release(_event_world(event.position))
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _touch_count == 1:
		_on_drag(_event_world(event.position))


func _event_world(pos: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * pos


func _on_press(world: Vector2) -> void:
	var tile: Vector2i = grid_view.world_to_tile(world)
	_press_tile = tile
	_press_msec = Time.get_ticks_msec()
	_dragging = false
	_drag_valid = false
	# First tap positions the preview; tapping the same tile again confirms.
	if not preview_item.is_empty():
		if preview_tile == tile and preview_valid:
			_ignore_release = true
			confirm_preview()
		else:
			preview_at(tile)
		return
	if selected_instance != "":
		return


func _on_drag(world: Vector2) -> void:
	var tile: Vector2i = grid_view.world_to_tile(world)
	if not preview_item.is_empty():
		preview_at(tile)
		return
	if selected_instance != "":
		_dragging = true
		move_selected(tile)


func _on_release(world: Vector2) -> void:
	if _ignore_release:
		_ignore_release = false
		return
	var tile: Vector2i = grid_view.world_to_tile(world)
	if not preview_item.is_empty():
		return
	if selected_instance != "" and _dragging:
		# Invalid drops snap back to the last valid stored position.
		if not _drag_valid:
			_position_node(selected_instance)
			var data: Dictionary = GameState.grid.get_placement(selected_instance)
			grid_view.show_placement_preview(data["position"], data["footprint"], int(data["rotation"]), true)
		_dragging = false
		return
	# Tap or long press on a placed object opens editing.
	if tile == _press_tile:
		select_at(tile)


# --- UI ------------------------------------------------------------------

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "ConstructionUI"
	_ui_layer.layer = 25
	add_child(_ui_layer)
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = load("res://resources/theme/Theme.tres")
	_ui_layer.add_child(_root)

	var top := PanelContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 16
	top.offset_top = 16
	top.offset_right = -16
	top.offset_bottom = 108
	_style_panel(top)
	_root.add_child(top)
	var top_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		top_margin.add_theme_constant_override(side, 14)
	top.add_child(top_margin)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	top_margin.add_child(top_row)
	var title := Label.new()
	title.text = "🔨 Construção"
	title.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	title.add_theme_font_size_override("font_size", 26)
	top_row.add_child(title)
	var stats := Label.new()
	stats.name = "ProgressLabel"
	stats.add_theme_font_size_override("font_size", 20)
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top_row.add_child(stats)
	_stats_label = stats
	_coins_label = Label.new()
	_coins_label.add_theme_font_size_override("font_size", 22)
	_coins_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_coins_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top_row.add_child(_coins_label)
	var close := Button.new()
	close.text = "Sair"
	close.custom_minimum_size = Vector2(110, 64)
	close.pressed.connect(exit)
	top_row.add_child(close)

	var bottom := PanelContainer.new()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 16
	bottom.offset_top = -560
	bottom.offset_right = -16
	bottom.offset_bottom = -16
	_style_panel(bottom)
	_root.add_child(bottom)
	var bottom_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		bottom_margin.add_theme_constant_override(side, 14)
	bottom.add_child(bottom_margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	bottom_margin.add_child(column)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	column.add_child(tabs)
	_shop_tab = Button.new()
	_shop_tab.text = "Loja"
	_shop_tab.custom_minimum_size = Vector2(140, 56)
	_shop_tab.pressed.connect(func(): _set_tab("shop"))
	tabs.add_child(_shop_tab)
	_inventory_tab = Button.new()
	_inventory_tab.text = "Inventário"
	_inventory_tab.custom_minimum_size = Vector2(170, 56)
	_inventory_tab.pressed.connect(func(): _set_tab("inventory"))
	tabs.add_child(_inventory_tab)
	_category_picker = OptionButton.new()
	_category_picker.custom_minimum_size = Vector2(220, 56)
	_category_picker.add_item("Todas as categorias")
	for cat in CATEGORY_ORDER:
		_category_picker.add_item(str(CATEGORY_TITLES[cat]))
	_category_picker.item_selected.connect(_on_category_selected)
	tabs.add_child(_category_picker)

	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 18)
	column.add_child(_status_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 260)
	column.add_child(scroll)
	_list_box = GridContainer.new()
	_list_box.columns = 2
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("h_separation", 8)
	_list_box.add_theme_constant_override("v_separation", 8)
	scroll.add_child(_list_box)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	column.add_child(actions)
	_btn_rotate = _action_button(actions, "Girar", rotate_preview)
	_btn_confirm = _action_button(actions, "Confirmar", func(): confirm_preview())
	_btn_remove = _action_button(actions, "Remover", remove_selected)
	_btn_sell = _action_button(actions, "Vender", _sell_with_confirmation)
	var cancel := _action_button(actions, "Cancelar", _cancel_all)
	cancel.name = "CancelButton"
	_ui_layer.visible = false


func _style_panel(panel: PanelContainer) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.09, 0.12, 0.95)
	style.set_corner_radius_all(14)
	panel.add_theme_stylebox_override("panel", style)


func _action_button(parent: Node, text: String, handler: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 64)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(handler)
	parent.add_child(b)
	return b


func _set_tab(tab: String) -> void:
	_tab = tab
	_pending_purchase = {}
	_cancel_preview()
	_clear_selection()
	grid_view.clear_placement_preview()
	_status_label.text = "Toque em um móvel para posicionar." if tab == "shop" else "Toque em um item guardado para recolocá-lo."
	_refresh_ui()


func _on_category_selected(index: int) -> void:
	_category = "todos" if index == 0 else CATEGORY_ORDER[index - 1]
	_refresh_ui()


func _cancel_preview() -> void:
	preview_item = {}
	preview_tile = Vector2i(-1, -1)
	preview_valid = false
	preview_rotation = 0
	preview_from_inventory = false
	_remove_preview_sprite()
	if grid_view:
		grid_view.clear_placement_preview()


func _cancel_all() -> void:
	_cancel_preview()
	_clear_selection()
	_refresh_ui()


func _clear_selection() -> void:
	selected_instance = ""
	selected_item = {}
	_pending_sell_instance = ""


func _remove_preview_sprite() -> void:
	if _preview_sprite and is_instance_valid(_preview_sprite):
		_preview_sprite.queue_free()
	_preview_sprite = null


func _update_preview_sprite() -> void:
	if preview_item.is_empty() or preview_tile.x < 0:
		_remove_preview_sprite()
		return
	if _preview_sprite == null or not is_instance_valid(_preview_sprite):
		_preview_sprite = Sprite2D.new()
		_preview_sprite.z_index = 500
		add_child(_preview_sprite)
	var texture = load(str(preview_item.get("sprite", "")))
	_preview_sprite.texture = texture
	_preview_sprite.modulate = Color(0.6, 1, 0.6, 0.65) if preview_valid else Color(1, 0.35, 0.35, 0.65)
	if texture != null:
		_preview_sprite.offset = Vector2.ZERO
		if not bool(preview_item.get("functional", {}).get("flat", false)):
			_preview_sprite.offset = Vector2(0, -texture.get_height() / 2.0 + 12.0)
	_preview_sprite.position = grid_view.footprint_world_center(
		preview_tile, _footprint_of(preview_item), preview_rotation)


func _refresh_ui() -> void:
	if _coins_label == null:
		return
	_coins_label.text = "🪙 %d" % GameState.coins
	if _stats_label:
		_stats_label.text = "Nível %d   XP %d" % [GameState.level, GameState.xp]
	_shop_tab.disabled = _tab == "shop"
	_inventory_tab.disabled = _tab == "inventory"
	_category_picker.visible = _tab == "shop"
	var entries: Array = []
	if _tab == "shop":
		for item in _shop_items():
			entries.append({"item": item, "count": 0})
	else:
		for item in Content.furniture:
			var item_id := str(item.get("id", ""))
			var stored := GameState.furniture_count(item_id)
			var in_use := GameState.furniture_in_use(item_id)
			if stored <= 0 and in_use <= 0:
				continue
			entries.append({"item": item, "count": stored})
	_render_cards(entries)
	if _tab == "inventory" and entries.is_empty():
		_status_label.text = "Sua mochila está vazia nesta categoria. Visite a Loja."
	_btn_rotate.visible = not preview_item.is_empty() or selected_instance != ""
	_btn_confirm.visible = not preview_item.is_empty()
	_btn_remove.visible = selected_instance != ""
	_btn_sell.visible = selected_instance != ""
	_btn_confirm.disabled = not preview_valid


func _shop_items() -> Array:
	var out: Array = []
	for item in Content.furniture:
		if _category != "todos" and str(item.get("category", "")) != _category:
			continue
		out.append(item)
	return out


func _render_cards(entries: Array) -> void:
	while _card_pool.size() < entries.size():
		var card := Button.new()
		card.custom_minimum_size = Vector2(470, 84)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.clip_text = true
		card.expand_icon = true
		card.add_theme_constant_override("icon_max_width", 48)
		card.pressed.connect(_on_card_pressed.bind(card))
		_list_box.add_child(card)
		_card_pool.append(card)
	for i in range(_card_pool.size()):
		var card: Button = _card_pool[i]
		if i >= entries.size():
			card.visible = false
			continue
		card.visible = true
		if _tab == "shop":
			_configure_shop_card(card, entries[i]["item"])
		else:
			_configure_inventory_card(card, entries[i]["item"], int(entries[i]["count"]))


func _on_card_pressed(card: Button) -> void:
	var item_id := str(card.get_meta("item_id", ""))
	if item_id == "":
		return
	if str(card.get_meta("source", "shop")) == "inventory":
		arm_inventory(item_id)
	else:
		purchase_card(item_id)


# Shop cards buy into the persistent inventory. The first tap arms the attempt
# and the second confirms it with the same stable op_id, so a duplicate reply
# can never add the item twice.
func purchase_card(item_id: String) -> Dictionary:
	var item := Content.find_furniture(item_id)
	if item.is_empty():
		return {"ok": false, "reason": "unknown_furniture"}
	var level := int(item.get("level", 1))
	if GameState.level < level:
		_pending_purchase = {}
		_status_label.text = "Nível insuficiente para %s (nível %d necessário)." % [
			str(item.get("name", item_id)), level]
		return {"ok": false, "reason": "level_too_low"}
	var price := int(item.get("price", 0))
	if GameState.coins < price:
		_pending_purchase = {}
		_status_label.text = "Saldo insuficiente para comprar %s." % str(item.get("name", item_id))
		return {"ok": false, "reason": "insufficient_balance"}
	if str(_pending_purchase.get("item_id", "")) != item_id:
		_pending_purchase = {
			"item_id": item_id,
			"op_id": "furniture_%s_%s_%d" % [GameState.player_id, item_id, Time.get_ticks_usec()],
		}
		_status_label.text = "Toque de novo em %s para confirmar a compra (🪙%d)." % [
			str(item.get("name", item_id)), price]
		_refresh_ui()
		return {"ok": false, "reason": "confirmation_required"}
	var req := {
		"op_id": str(_pending_purchase.get("op_id", "")),
		"furniture_id": item_id,
		"claimed_cost": price,
	}
	var res: Dictionary = ServerValidation.purchase_furniture(req)
	_pending_purchase = {}
	if not bool(res.get("ok", false)):
		_status_label.text = "Compra recusada: %s" % str(res.get("reason", "erro"))
		_refresh_ui()
		return res
	if not bool(res.get("duplicate", false)):
		GameState.add_furniture_item(item_id, 1)
		SaveManager.force_save()
		_status_label.text = "Comprado: %s. Use o Inventário para posicionar." % str(item.get("name", item_id))
	else:
		_status_label.text = "Compra já processada."
	_refresh_ui()
	return res


func _configure_shop_card(card: Button, item: Dictionary) -> void:
	card.set_meta("source", "shop")
	card.set_meta("item_id", str(item.get("id", "")))
	var item_id := str(item.get("id", ""))
	var level := int(item.get("level", 1))
	var price := int(item.get("price", 0))
	card.text = "%s — 🪙%d — %dx%d — %s" % [
		str(item.get("name", item_id)), price,
		_footprint_of(item).x, _footprint_of(item).y,
		str(CATEGORY_TITLES.get(str(item.get("category", "")), ""))]
	card.tooltip_text = str(item.get("description", ""))
	card.icon = load(str(item.get("sprite", "")))
	card.modulate = Color.WHITE
	card.disabled = false
	card.remove_theme_color_override("font_color")
	var owned := GameState.furniture_count(item_id)
	if owned > 0:
		card.text += " · x%d" % owned
	if GameState.level < level:
		card.modulate = Color(0.55, 0.55, 0.55, 1.0)
		card.tooltip_text += "\nRequer nível %d." % level
	elif GameState.coins < price:
		card.add_theme_color_override("font_color", Color(1.0, 0.42, 0.25))


func _configure_inventory_card(card: Button, item: Dictionary, count: int) -> void:
	card.set_meta("source", "inventory")
	card.set_meta("item_id", str(item.get("id", "")))
	var item_id := str(item.get("id", ""))
	var in_use := GameState.furniture_in_use(item_id)
	card.text = "%s — x%d guardado" % [str(item.get("name", item_id)), count]
	if in_use > 0:
		card.text += " · %d em uso" % in_use
	card.icon = load(str(item.get("sprite", "")))
	card.tooltip_text = "Toque para posicionar no modo construção."
	card.modulate = Color.WHITE
	card.disabled = count <= 0
