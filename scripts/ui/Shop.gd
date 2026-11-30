extends PopupPanel

var quiosque_ref: Node
var area_ref: ColorRect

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
	# expansion
	var exp := Button.new()
	if GameState.expansion_bought:
		exp.disabled = true
		exp.text = "Expansao - comprada"
	else:
		exp.text = "Expandir cozinha - 300"
	exp.pressed.connect(func(): _expand(exp))
	vbox.add_child(exp)
	if GameState.expansion_bought and area_ref:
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

func _expand(btn: Button) -> void:
	if GameState.expansion_bought:
		return
	if not GameState.spend_coins(300):
		return
	GameState.expansion_bought = true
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
