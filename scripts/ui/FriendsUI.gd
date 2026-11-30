extends PopupPanel
# FriendsUI: busca, lista amigos, solicitacoes

func _ready() -> void:
	theme = load("res://resources/theme/Theme.tres")
	var vbox := VBoxContainer.new()
	add_child(vbox)
	var title := Label.new()
	title.text = "Amigos"
	vbox.add_child(title)
	var search := LineEdit.new()
	search.placeholder_text = "Buscar jogador"
	vbox.add_child(search)
	var btn := Button.new()
	btn.text = "Buscar"
	vbox.add_child(btn)
	var list := Label.new()
	list.text = "Lista de amigos (LOCAL: vazio)"
	vbox.add_child(list)
	var close := Button.new()
	close.text = "Fechar"
	close.pressed.connect(hide)
	vbox.add_child(close)
