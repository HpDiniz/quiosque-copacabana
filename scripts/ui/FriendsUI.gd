extends Control

func _ready() -> void:
	var vbox := VBoxContainer.new()
	add_child(vbox)
	var title := Label.new()
	title.text = "Amigos"
	vbox.add_child(title)
	var search := LineEdit.new()
	search.placeholder_text = "Buscar jogador"
	vbox.add_child(search)
	var search_btn := Button.new()
	search_btn.text = "Buscar"
	search_btn.pressed.connect(func():
		var results := SupabaseClient.search_players(search.text)
		print("search results: ", results)
	)
	vbox.add_child(search_btn)
	var req_btn := Button.new()
	req_btn.text = "Enviar solicitacao (primeiro resultado)"
	req_btn.pressed.connect(func():
		var results := SupabaseClient.search_players(search.text)
		if results.size() > 0:
			SupabaseClient.send_friend_request(results[0].get("id",""))
	)
	vbox.add_child(req_btn)
	var accept_btn := Button.new()
	accept_btn.text = "Aceitar primeira pendente"
	accept_btn.pressed.connect(func():
		var pend := SupabaseClient.list_pending_requests(true)
		if pend.size() > 0:
			SupabaseClient.accept_friend_request(pend[0].get("id",""))
	)
	vbox.add_child(accept_btn)
	var remove_btn := Button.new()
	remove_btn.text = "Remover amigo (primeiro)"
	remove_btn.pressed.connect(func():
		var fr := SupabaseClient.list_friends()
		if fr.size() > 0:
			SupabaseClient.remove_friend(fr[0].get("id",""))
	)
	vbox.add_child(remove_btn)
	var close := Button.new()
	close.text = "Fechar"
	close.pressed.connect(queue_free)
	vbox.add_child(close)
