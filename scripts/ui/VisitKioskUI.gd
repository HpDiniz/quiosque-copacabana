extends Control

var host_id: String = "host1"

func _ready() -> void:
	var vbox := VBoxContainer.new()
	add_child(vbox)
	var title := Label.new()
	title.text = "Visitar quiosque"
	vbox.add_child(title)
	for action in ["prep", "accelerate", "serve", "bonus"]:
		var btn := Button.new()
		btn.text = "Ajuda: " + action
		btn.pressed.connect(func():
			var r := SocialManager.help_friend(host_id, action)
			print("help result: ", r)
		)
		vbox.add_child(btn)
	var close := Button.new()
	close.text = "Fechar"
	close.pressed.connect(queue_free)
	vbox.add_child(close)
