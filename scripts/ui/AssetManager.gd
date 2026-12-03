extends PopupPanel
# Asset Manager: equipamentos, estoque e melhorias.
# Regras de uso/upgrade ficam no GameState; esta tela apenas apresenta e chama o domínio.

const ProductIcons = preload("res://scripts/ui/ProductIcons.gd")

const CATEGORIES := ["equipment", "stock", "upgrade", "expansion", "furniture"]
const CATEGORY_TITLES := {
	"equipment": "Equipamentos",
	"stock": "Estoque",
	"upgrade": "Melhorias",
	"expansion": "Ampliações",
	"furniture": "Móveis",
}

var _category: String = "equipment"
var _selected_id: String = ""
var _pending_equip: Dictionary = {}
var _pending_expansion: String = ""
var construction_ref: Node = null
var open_furniture_shop: Callable = Callable()

var _list_box: VBoxContainer
var _tab_buttons: Dictionary = {}
var _coins_label: Label
var _xp_label: Label
var _level_label: Label
var _preview: TextureRect
var _preview_panel: PanelContainer
var _upgrade_panel: PanelContainer
var _upgrade_headline: Label
var _upgrade_level_label: Label
var _upgrade_cost_label: Label
var _detail_title: Label
var _detail_info: Label
var _detail_status: Label
var _use_button: Button
var _upgrade_button: Button
var _apply_button: Button
var _close_button: Button
var _cancel_button: Button


func _ready() -> void:
	theme = load("res://resources/theme/Theme.tres")
	var bg := StyleBoxFlat.new()
	# Opaque Copacabana panel so the touch UI stays readable over the kiosk.
	bg.bg_color = Color(0.07, 0.09, 0.12, 0.96)
	bg.set_corner_radius_all(16)
	add_theme_stylebox_override("panel", bg)
	_build_ui()
	visible = false


func open_manager() -> void:
	_refresh()
	popup_centered(Vector2i(1000, 1700))


func select_category(category: String) -> void:
	if not CATEGORIES.has(category):
		return
	_category = category
	_selected_id = ""
	_refresh()


func select_asset(category: String, asset_id: String) -> void:
	if not CATEGORIES.has(category):
		return
	_category = category
	_selected_id = asset_id
	_sync_card_selection()
	_update_detail(_find_item(_items_for(category), asset_id))
	if _detail_status.text == "":
		_detail_status.text = "Selecione um ativo para ver os detalhes."


func pending_equip() -> Dictionary:
	return _pending_equip.duplicate()


func apply_and_close() -> void:
	if not _pending_equip.is_empty():
		GameState.equip_asset(str(_pending_equip.get("category", "")), str(_pending_equip.get("id", "")))
	SaveManager.force_save()
	_pending_equip.clear()
	hide()


func cancel_and_close() -> void:
	_pending_equip.clear()
	hide()


# --- UI construction -----------------------------------------------------

func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.name = "Root"
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Touch-safe margins for phones with notch/gesture areas.
	margin.add_theme_constant_override("margin_left", 40)
	margin.add_theme_constant_override("margin_right", 40)
	margin.add_theme_constant_override("margin_top", 64)
	margin.add_theme_constant_override("margin_bottom", 96)
	add_child(margin)

	var column := VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)

	var top := HBoxContainer.new()
	top.name = "TopBar"
	top.add_theme_constant_override("separation", 12)
	column.add_child(top)

	_close_button = Button.new()
	_close_button.name = "CloseButton"
	_close_button.text = "✕"
	_close_button.custom_minimum_size = Vector2(72, 72)
	_close_button.pressed.connect(cancel_and_close)
	top.add_child(_close_button)

	var title := Label.new()
	title.name = "Title"
	title.text = "Gerenciar Quiosque"
	title.add_theme_font_size_override("font_size", 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)

	_coins_label = Label.new()
	_coins_label.name = "CoinsLabel"
	_coins_label.add_theme_font_size_override("font_size", 22)
	top.add_child(_coins_label)

	_level_label = Label.new()
	_level_label.name = "LevelLabel"
	_level_label.add_theme_font_size_override("font_size", 22)
	top.add_child(_level_label)

	_xp_label = Label.new()
	_xp_label.name = "XpLabel"
	_xp_label.add_theme_font_size_override("font_size", 22)
	top.add_child(_xp_label)

	var build_button := Button.new()
	build_button.name = "BuildButton"
	build_button.text = "🔨 Construir"
	build_button.custom_minimum_size = Vector2(150, 72)
	build_button.pressed.connect(_open_construction)
	top.add_child(build_button)

	var shop_button := Button.new()
	shop_button.name = "FurnitureShopButton"
	shop_button.text = "🛋️ Loja"
	shop_button.custom_minimum_size = Vector2(150, 72)
	shop_button.pressed.connect(_open_furniture_shop)
	top.add_child(shop_button)

	var tabs := HBoxContainer.new()
	tabs.name = "Tabs"
	tabs.add_theme_constant_override("separation", 8)
	column.add_child(tabs)
	for cat in CATEGORIES:
		var b := Button.new()
		b.name = "Tab%s" % cat.capitalize()
		b.text = CATEGORY_TITLES[cat]
		b.custom_minimum_size = Vector2(0, 72)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): select_category(cat))
		tabs.add_child(b)
		_tab_buttons[cat] = b

	var content := HBoxContainer.new()
	content.name = "Content"
	content.add_theme_constant_override("separation", 16)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(content)

	var left := VBoxContainer.new()
	left.name = "ListColumn"
	left.add_theme_constant_override("separation", 12)
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(left)

	var scroll := ScrollContainer.new()
	scroll.name = "ListScroll"
	scroll.custom_minimum_size = Vector2(480, 0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.name = "AssetList"
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_list_box)

	var detail := VBoxContainer.new()
	detail.name = "Detail"
	detail.custom_minimum_size = Vector2(400, 0)
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_theme_constant_override("separation", 8)
	content.add_child(detail)

	_preview_panel = PanelContainer.new()
	_preview_panel.name = "PreviewPanel"
	_preview_panel.custom_minimum_size = Vector2(400, 400)
	var preview_style := StyleBoxFlat.new()
	preview_style.bg_color = Color(0.31, 0.80, 0.77, 0.35)
	preview_style.border_color = Color(0.31, 0.80, 0.77, 1.0)
	preview_style.set_border_width_all(2)
	preview_style.set_corner_radius_all(12)
	_preview_panel.add_theme_stylebox_override("panel", preview_style)
	detail.add_child(_preview_panel)

	_preview = TextureRect.new()
	_preview.name = "Preview"
	_preview.custom_minimum_size = Vector2(400, 400)
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview_panel.add_child(_preview)

	_detail_title = Label.new()
	_detail_title.name = "DetailTitle"
	_detail_title.add_theme_font_size_override("font_size", 24)
	detail.add_child(_detail_title)

	_detail_info = Label.new()
	_detail_info.name = "DetailInfo"
	_detail_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(_detail_info)

	_detail_status = Label.new()
	_detail_status.name = "DetailStatus"
	_detail_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(_detail_status)

	_use_button = Button.new()
	_use_button.name = "UseButton"
	_use_button.custom_minimum_size = Vector2(0, 72)
	_use_button.pressed.connect(_on_use)
	detail.add_child(_use_button)

	_build_upgrade_panel(left)

	var actions := HBoxContainer.new()
	actions.name = "Actions"
	actions.add_theme_constant_override("separation", 16)
	column.add_child(actions)

	_cancel_button = Button.new()
	_cancel_button.name = "CancelButton"
	_cancel_button.text = "Cancelar"
	_cancel_button.custom_minimum_size = Vector2(0, 80)
	_cancel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cancel_button.pressed.connect(cancel_and_close)
	actions.add_child(_cancel_button)

	_apply_button = Button.new()
	_apply_button.name = "ApplyButton"
	_apply_button.text = "Aplicar"
	_apply_button.custom_minimum_size = Vector2(0, 80)
	_apply_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_button.pressed.connect(apply_and_close)
	actions.add_child(_apply_button)


func _build_upgrade_panel(parent: VBoxContainer) -> void:
	_upgrade_panel = PanelContainer.new()
	_upgrade_panel.name = "UpgradePanel"
	parent.add_child(_upgrade_panel)

	var box := VBoxContainer.new()
	box.name = "UpgradeBox"
	box.add_theme_constant_override("separation", 6)
	_upgrade_panel.add_child(box)

	_upgrade_headline = Label.new()
	_upgrade_headline.text = "Melhorar ativo"
	_upgrade_headline.add_theme_font_size_override("font_size", 22)
	box.add_child(_upgrade_headline)

	_upgrade_level_label = Label.new()
	_upgrade_level_label.name = "UpgradeLevelLabel"
	box.add_child(_upgrade_level_label)

	_upgrade_cost_label = Label.new()
	_upgrade_cost_label.name = "UpgradeCostLabel"
	box.add_child(_upgrade_cost_label)

	_upgrade_button = Button.new()
	_upgrade_button.name = "UpgradeButton"
	_upgrade_button.custom_minimum_size = Vector2(0, 72)
	_upgrade_button.pressed.connect(_on_upgrade)
	box.add_child(_upgrade_button)


# --- data / refresh ------------------------------------------------------

func _refresh() -> void:
	if _list_box == null:
		return
	_coins_label.text = "🪙 %d" % GameState.coins
	_level_label.text = "Nível %d" % GameState.level
	_xp_label.text = "XP %d" % GameState.xp
	for cat in _tab_buttons:
		var b: Button = _tab_buttons[cat]
		b.disabled = cat == _category
	var items := _items_for(_category)
	if _selected_id == "" and not items.is_empty():
		_selected_id = str(items[0].get("id", ""))
	_build_cards(items)
	_update_detail(_find_item(items, _selected_id))
	if _detail_status.text == "":
		_detail_status.text = "Selecione um ativo para ver os detalhes."


func _items_for(category: String) -> Array:
	var out: Array = []
	match category:
		"equipment":
			for s in Content.stations:
				var id := str(s.get("id", ""))
				var unlocked := GameState.is_station_unlocked(id)
				out.append({
					"id": id,
					"name": str(s.get("name", id)),
					"level": GameState.station_level(id),
					"locked": not unlocked,
					"cost": GameState.station_upgrade_cost(id),
					"equipped": GameState.is_asset_equipped("equipment", id),
				})
		"stock":
			for pid in GameState.unlocked_products:
				out.append({
					"id": str(pid),
					"name": str(Content.find_product(str(pid)).get("name", pid)),
					"quantity": int(GameState.inventory.get(pid, 0)),
					"equipped": false,
				})
		"upgrade":
			for u in Content.upgrades:
				var id := str(u.get("id", ""))
				var owned := GameState.has_upgrade(id)
				out.append({
					"id": id,
					"name": str(u.get("name", id)),
					"cost": GameState.upgrade_cost(id),
					"owned": owned,
					"equipped": GameState.is_asset_equipped("upgrade", id),
				})
		"expansion":
			for e in Content.expansions:
				var id := str(e.get("id", ""))
				var owned := GameState.has_expansion(id)
				var missing: Array = []
				for req in e.get("requires", []):
					if not GameState.has_expansion(str(req)):
						var r := Content.find_expansion(str(req))
						missing.append(str(r.get("name", req)))
				var level_ok := GameState.level >= int(e.get("min_level", 1))
				out.append({
					"id": id,
					"name": str(e.get("name", id)),
					"cost": int(e.get("cost", 0)),
					"owned": owned,
					"locked": owned == false and (not missing.is_empty() or not level_ok),
					"requires": missing,
					"min_level": int(e.get("min_level", 1)),
					"description": str(e.get("description", "")),
					"capacity": int(e.get("capacity", 0)),
					"adds_station": str(e.get("adds_station", "")),
				})
		"furniture":
			for f in Content.furniture:
				var fp = f.get("footprint", [1, 1])
				var fid := str(f.get("id", ""))
				out.append({
					"id": fid,
					"name": str(f.get("name", fid)),
					"cost": int(f.get("price", 0)),
					"level": int(f.get("level", 1)),
					"footprint": Vector2i(int(fp[0]), int(fp[1])),
					"furniture_category": str(f.get("category", "")),
					"description": str(f.get("description", "")),
					"stored": GameState.furniture_count(fid),
					"in_use": GameState.furniture_in_use(fid),
					"owned": GameState.furniture_owned_total(fid) > 0,
				})
	return out


func _sync_card_selection() -> void:
	for child in _list_box.get_children():
		if child is Button and child.has_meta("asset_id"):
			child.set_pressed_no_signal(str(child.get_meta("asset_id")) == _selected_id)


func _find_item(items: Array, asset_id: String) -> Dictionary:
	for it in items:
		if str(it.get("id", "")) == asset_id:
			return it
	return {}


func _build_cards(items: Array) -> void:
	for child in _list_box.get_children():
		child.queue_free()
	for it in items:
		var id := str(it.get("id", ""))
		var card := Button.new()
		card.name = "Card_%s_%s" % [_category, id]
		card.set_meta("asset_id", id)
		card.custom_minimum_size = Vector2(0, 88)
		card.toggle_mode = true
		card.button_pressed = id == _selected_id
		card.pressed.connect(func(): select_asset(_category, id))
		_list_box.add_child(card)

		var row := HBoxContainer.new()
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 8
		row.offset_right = -8
		row.add_theme_constant_override("separation", 10)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(row)

		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(64, 64)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = _texture_for(_category, id)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)

		var labels := VBoxContainer.new()
		labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(labels)
		var name_label := Label.new()
		name_label.text = str(it.get("name", id))
		name_label.add_theme_font_size_override("font_size", 18)
		labels.add_child(name_label)
		var state_label := Label.new()
		state_label.text = _state_text(it)
		state_label.add_theme_font_size_override("font_size", 15)
		labels.add_child(state_label)


func _state_text(item: Dictionary) -> String:
	match _category:
		"equipment":
			if bool(item.get("locked", false)):
				return "Bloqueado"
			var s := "Nível %d" % int(item.get("level", 1))
			if bool(item.get("equipped", false)):
				s += " · Equipado"
			return s
		"stock":
			return "x%d" % int(item.get("quantity", 0))
		"upgrade":
			if bool(item.get("equipped", false)):
				return "Equipado"
			return "Adquirido" if bool(item.get("owned", false)) else "Não adquirido"
		"expansion":
			if bool(item.get("owned", false)):
				return "Construído"
			if bool(item.get("locked", false)):
				return "Bloqueado"
			return "Disponível"
		"furniture":
			var fp: Vector2i = item.get("footprint", Vector2i.ONE)
			var text := "%s · %dx%d" % [str(item.get("furniture_category", "")), fp.x, fp.y]
			if int(item.get("stored", 0)) > 0 or int(item.get("in_use", 0)) > 0:
				text += " · x%d guardado · %d em uso" % [int(item.get("stored", 0)), int(item.get("in_use", 0))]
			else:
				text += " · não possuído"
			return text
	return ""


func _update_detail(item: Dictionary) -> void:
	if item.is_empty():
		_preview.texture = null
		_detail_title.text = "Nenhum ativo"
		_detail_info.text = ""
		_detail_status.text = ""
		_use_button.visible = false
		_upgrade_panel.visible = false
		return
	var id := str(item.get("id", ""))
	_preview.texture = _texture_for(_category, id)
	_detail_title.text = str(item.get("name", id))
	_detail_status.text = ""
	_use_button.visible = true
	_upgrade_panel.visible = true
	_upgrade_headline.text = "Ampliação" if _category == "expansion" else "Melhorar ativo"
	# Expansions are confirmed by the Construct button; no extra "Aplicar" step.
	_apply_button.visible = _category != "expansion"
	match _category:
		"equipment":
			var cost := int(item.get("cost", 0))
			_detail_info.text = "Nível %d · Saldo: %d moedas" % [
				int(item.get("level", 1)), GameState.coins]
			_upgrade_level_label.text = "Nível atual: %d" % int(item.get("level", 1))
			_upgrade_cost_label.text = "Custo: %d moedas · Saldo: %d" % [cost, GameState.coins]
			_use_button.text = "Equipar"
			_use_button.disabled = bool(item.get("locked", false))
			if bool(item.get("locked", false)):
				_detail_status.text = "Equipamento bloqueado."
			elif GameState.is_asset_equipped("equipment", id):
				_detail_status.text = "Já equipado no quiosque."
			_upgrade_button.text = "Melhorar (%d)" % cost
			_upgrade_button.disabled = GameState.coins < cost
			if GameState.coins < cost:
				_detail_status.text = "Moedas insuficientes para melhorar."
		"stock":
			var qty := int(item.get("quantity", 0))
			_detail_info.text = "Quantidade: %d\nUsar consome 1 unidade e dá XP." % qty
			_use_button.text = "Usar"
			_use_button.disabled = qty <= 0
			_upgrade_panel.visible = false
			if qty <= 0:
				_detail_status.text = "Sem unidades no estoque."
		"upgrade":
			var owned := bool(item.get("owned", false))
			var ucost := int(item.get("cost", 0))
			_detail_info.text = "Melhoria permanente\nSaldo: %d moedas" % GameState.coins
			_upgrade_level_label.text = "Nível atual: %s" % ("adquirido" if owned else "não adquirido")
			_upgrade_cost_label.text = "Custo: %d moedas · Saldo: %d" % [ucost, GameState.coins]
			_use_button.text = "Equipar"
			_use_button.disabled = not owned
			_upgrade_button.text = "Comprar (%d)" % ucost
			_upgrade_button.disabled = owned or GameState.coins < ucost
			if not owned and GameState.coins < ucost:
				_detail_status.text = "Moedas insuficientes para comprar."
			elif owned and GameState.is_asset_equipped("upgrade", id):
				_detail_status.text = "Já equipado."
		"expansion":
			var xowned := bool(item.get("owned", false))
			var xcost := int(item.get("cost", 0))
			var desc := str(item.get("description", ""))
			var cap := int(item.get("capacity", 0))
			var lines: Array = [desc]
			lines.append("Capacidade +%d · Lugares agora: %d" % [cap, GameState.max_customers()])
			if int(item.get("min_level", 1)) > 1:
				lines.append("Requer nível %d" % int(item.get("min_level", 1)))
			var missing: Array = item.get("requires", [])
			if not missing.is_empty():
				lines.append("Requer: %s" % ", ".join(missing))
			_detail_info.text = "\n".join(lines)
			_use_button.visible = false
			_upgrade_level_label.text = "Estado: %s" % ("construído" if xowned else "não construído")
			_upgrade_cost_label.text = "Custo: %d moedas · Saldo: %d" % [xcost, GameState.coins]
			_upgrade_button.visible = true
			_upgrade_button.text = "Construir (%d)" % xcost
			_upgrade_button.disabled = xowned or bool(item.get("locked", false)) or GameState.coins < xcost
			if xowned:
				_detail_status.text = "Ampliação já construída."
			elif bool(item.get("locked", false)):
				_detail_status.text = "Complete os pré-requisitos para liberar."
			elif GameState.coins < xcost:
				_detail_status.text = "Moedas insuficientes para construir."
			elif _pending_expansion == id:
				_detail_status.text = "Pré-visualização pronta. Toque em Construir de novo para confirmar."
		"furniture":
			var ffp: Vector2i = item.get("footprint", Vector2i.ONE)
			var stored := GameState.furniture_count(str(item.get("id", "")))
			_detail_info.text = "%s\nOcupa %dx%d · Nível %d · 🪙 %d\nGuardado: %d · Em uso: %d" % [
				str(item.get("description", "")), ffp.x, ffp.y,
				int(item.get("level", 1)), int(item.get("cost", 0)),
				stored, GameState.furniture_in_use(str(item.get("id", "")))]
			_use_button.text = "Colocar na grade" if stored > 0 else "Abrir loja de móveis"
			_use_button.disabled = false
			_upgrade_panel.visible = false
			_apply_button.visible = false
			if stored <= 0:
				_detail_status.text = "Sem unidades guardadas. Compre na loja de móveis."
	if not _pending_equip.is_empty() and str(_pending_equip.get("id", "")) == id:
		_detail_status.text = "Pronto para aplicar. Use Aplicar para confirmar."


# --- actions -------------------------------------------------------------

func _open_construction() -> void:
	if construction_ref == null:
		_detail_status.text = "Modo construção indisponível."
		return
	cancel_and_close()
	construction_ref.enter()


func _open_furniture_shop() -> void:
	if not open_furniture_shop.is_valid():
		_detail_status.text = "Loja de móveis indisponível."
		return
	cancel_and_close()
	open_furniture_shop.call()


func _on_use() -> void:
	if _selected_id == "":
		return
	match _category:
		"equipment":
			if GameState.is_station_unlocked(_selected_id):
				_pending_equip = {"category": "equipment", "id": _selected_id}
		"stock":
			GameState.use_inventory_item(_selected_id)
		"upgrade":
			if GameState.has_upgrade(_selected_id):
				_pending_equip = {"category": "upgrade", "id": _selected_id}
		"furniture":
			if construction_ref == null:
				_detail_status.text = "Modo construção indisponível."
			elif GameState.furniture_count(_selected_id) > 0:
				var item_id := _selected_id
				cancel_and_close()
				construction_ref.open_inventory_item(item_id)
			else:
				_open_furniture_shop()
	_refresh()


func _on_upgrade() -> void:
	if _selected_id == "":
		return
	match _category:
		"equipment":
			var cost := GameState.station_upgrade_cost(_selected_id)
			var req := {
				"op_id": "upgrade_%s_%s_%d" % [GameState.player_id, _selected_id, Time.get_ticks_usec()],
				"station_id": _selected_id,
				"claimed_cost": cost,
			}
			var res: Dictionary
			if ServerValidation.is_remote():
				res = await ServerValidation.upgrade_station_remote(req)
			else:
				res = ServerValidation.upgrade_station(req)
			if not bool(res.get("ok", false)):
				_detail_status.text = "Melhoria recusada: %s" % str(res.get("reason", "erro"))
		"upgrade":
			GameState.purchase_upgrade(_selected_id)
		"expansion":
			await _purchase_expansion(_selected_id)
	_refresh()


func _purchase_expansion(expansion_id: String) -> void:
	var expansion := Content.find_expansion(expansion_id)
	if expansion.is_empty() or GameState.has_expansion(expansion_id):
		return
	var cost := int(expansion.get("cost", 0))
	if ServerValidation.is_remote() and _pending_expansion != expansion_id:
		# First touch is the preview/confirmation step, even on remote.
		_pending_expansion = expansion_id
		return
	if _pending_expansion != expansion_id:
		_pending_expansion = expansion_id
		return
	var req := {
		"op_id": "expansion_%s_%s_%d" % [GameState.player_id, expansion_id, Time.get_ticks_usec()],
		"expansion_id": expansion_id,
		"claimed_cost": cost,
	}
	var res: Dictionary
	if ServerValidation.is_remote():
		res = await ServerValidation.purchase_expansion_remote(req)
	else:
		res = ServerValidation.purchase_expansion(req)
	_pending_expansion = ""
	if bool(res.get("ok", false)):
		_detail_status.text = "Ampliação construída: %s" % str(expansion.get("name", expansion_id))
		SaveManager.force_save()
	else:
		_detail_status.text = "Compra recusada: %s" % str(res.get("reason", "erro"))


# --- assets --------------------------------------------------------------

func _texture_for(category: String, asset_id: String) -> Texture2D:
	match category:
		"stock":
			return ProductIcons.atlas_for(asset_id)
		"equipment":
			match asset_id:
				"balcao":
					return load("res://assets/sprites/counter.png")
				"cozinha2":
					return load("res://assets/sprites/station_fridge.png")
				"cozinha3":
					return load("res://assets/sprites/station_cooking_kenney.png")
				_:
					return load("res://assets/sprites/station_cooking.png")
		"upgrade":
			match asset_id:
				"velocidade":
					return load("res://assets/sprites/kiosk_awning.png")
				_:
					return load("res://assets/sprites/counter.png")
		"expansion":
			match asset_id:
				"cozinha_extra":
					return load("res://assets/sprites/station_fridge.png")
				"varanda":
					return load("res://assets/sprites/kiosk_awning.png")
				_:
					return load("res://assets/sprites/kiosk_awning.png")
		"furniture":
			var f := Content.find_furniture(asset_id)
			if not f.is_empty():
				var tex = load(str(f.get("sprite", "")))
				if tex != null:
					return tex
	return null
