extends PopupPanel

var quiosque_ref: Node
var area_ref: ColorRect
var _armed_expansion: String = ""
var _desc_label: Label

func _ready() -> void:
	theme = load("res://resources/theme/Theme.tres")
	visible = false
	var vbox := VBoxContainer.new()
	add_child(vbox)
	var title := Label.new()
	title.text = "Loja"
	vbox.add_child(title)
	for u in Content.upgrades:
		var btn := Button.new()
		var id: String = u.get("id","")
		btn.text = "%s - %d moedas" % [u.get("name",""), u.get("cost",0)]
		if GameState.purchased_upgrades.has(id):
			btn.disabled = true
			btn.text = "%s - comprado" % u.get("name","")
		btn.pressed.connect(func(): _buy(u, btn))
		vbox.add_child(btn)
	# expansions: preview + two-touch confirmation
	var exp_title := Label.new()
	exp_title.text = "Ampliações"
	exp_title.add_theme_font_size_override("font_size", 22)
	vbox.add_child(exp_title)
	_desc_label = Label.new()
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_label.text = "Toque em uma ampliação para ver a pré-visualização."
	vbox.add_child(_desc_label)
	for e in Content.expansions:
		var exp := Button.new()
		var eid := str(e.get("id", ""))
		exp.custom_minimum_size = Vector2(0, 72)
		if GameState.has_expansion(eid):
			exp.disabled = true
			exp.text = "%s - construída" % str(e.get("name", eid))
		else:
			exp.text = "%s - %d moedas" % [str(e.get("name", eid)), int(e.get("cost", 0))]
		exp.pressed.connect(func(): _buy_expansion(e, exp))
		vbox.add_child(exp)
	if GameState.has_expansion("salao") and area_ref:
		area_ref.visible = false
	# customization
	var theme_btn := Button.new()
	theme_btn.text = "Mudar tema (cor)"
	theme_btn.pressed.connect(_change_theme)
	vbox.add_child(theme_btn)
	var close := Button.new()
	close.text = "Fechar"
	close.pressed.connect(func(): visible = false)
	vbox.add_child(close)

func _buy(u: Dictionary, btn: Button) -> void:
	var id: String = u.get("id","")
	if GameState.purchased_upgrades.has(id):
		return
	var cost := int(u.get("cost",0))
	if not GameState.spend_coins(cost):
		return
	GameState.purchased_upgrades.append(id)
	btn.disabled = true
	btn.text = "%s - comprado" % u.get("name","")

func _buy_expansion(e: Dictionary, btn: Button) -> void:
	var eid := str(e.get("id", ""))
	if GameState.has_expansion(eid):
		return
	if _armed_expansion != eid:
		_armed_expansion = eid
		btn.text = "Confirmar: %s (%d)" % [str(e.get("name", eid)), int(e.get("cost", 0))]
		if _desc_label:
			var capacity := int(e.get("capacity", 0))
			_desc_label.text = "%s\nCapacidade +%d · Lugares agora: %d\nToque de novo para confirmar." % [
				str(e.get("description", "")), capacity, GameState.max_customers()]
		return
	var cost := int(e.get("cost", 0))
	var req := {
		"op_id": "expansion_%s_%s_%d" % [GameState.player_id, eid, Time.get_ticks_usec()],
		"expansion_id": eid,
		"claimed_cost": cost,
	}
	var res: Dictionary
	if ServerValidation.is_remote():
		res = await ServerValidation.purchase_expansion_remote(req)
	else:
		res = ServerValidation.purchase_expansion(req)
	_armed_expansion = ""
	if bool(res.get("ok", false)):
		btn.disabled = true
		btn.text = "%s - construída" % str(e.get("name", eid))
		if _desc_label:
			_desc_label.text = "Construída: %s" % str(e.get("name", eid))
		if area_ref and GameState.has_expansion("salao"):
			area_ref.visible = false
		SaveManager.force_save()
	else:
		btn.text = "%s - %d moedas" % [str(e.get("name", eid)), cost]
		if _desc_label:
			_desc_label.text = "Recusado: %s" % str(res.get("reason", "erro"))


func _expand(btn: Button) -> void:
	# Legacy entry point kept for the existing flow/tests: builds the salão.
	if GameState.has_expansion("salao"):
		return
	var req := {
		"op_id": "expansion_%s_salao_%d" % [GameState.player_id, Time.get_ticks_usec()],
		"expansion_id": "salao",
		"claimed_cost": 300,
	}
	var res: Dictionary
	if ServerValidation.is_remote():
		res = await ServerValidation.purchase_expansion_remote(req)
	else:
		res = ServerValidation.purchase_expansion(req)
	if not bool(res.get("ok", false)):
		return
	btn.disabled = true
	btn.text = "Expansao - comprada"
	if area_ref:
		area_ref.visible = false

func _change_theme() -> void:
	var themes := ["amarelo","azul","verde"]
	var idx := themes.find(GameState.theme)
	GameState.theme = themes[(idx+1) % themes.size()]
	if quiosque_ref:
		for ch in quiosque_ref.get_children():
			if ch is ColorRect:
				ch.color = _theme_color(GameState.theme)

func _theme_color(t: String) -> Color:
	match t:
		"azul": return Color(0.2,0.4,0.9)
		"verde": return Color(0.2,0.8,0.3)
		_: return Color(0.9,0.8,0.2)
