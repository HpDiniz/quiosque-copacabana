extends SceneTree

func _initialize() -> void:
	await _run()


func _run() -> void:
	var main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	for i in range(20):
		await process_frame
	await create_timer(0.5).timeout
	var cm = main.construction_ref
	cm.enter()
	root.get_node("GameState").add_furniture_item("mesa_bambu", 1)
	cm.arm_inventory("mesa_bambu")
	cm.preview_at(Vector2i(4, 2))
	await create_timer(0.4).timeout
	_save("user://construction_invalid.png")
	cm.rotate_preview()
	cm.preview_at(Vector2i(7, 6))
	await create_timer(0.3).timeout
	_save("user://construction_valid.png")

	# Place a chair, select it and show the edit actions plus the inventory tab.
	root.get_node("GameState").add_furniture_item("cadeira_bambu", 1)
	cm.arm_inventory("cadeira_bambu")
	cm.preview_at(Vector2i(0, 3))
	var id: String = cm.confirm_preview()
	cm.select_at(Vector2i(0, 3))
	cm._refresh_ui()
	await create_timer(0.4).timeout
	_save("user://construction_edit.png")
	root.get_node("GameState").add_furniture_item("mesa_bambu", 2)
	cm._set_tab("inventory")
	await create_timer(0.4).timeout
	_save("user://construction_inventory.png")
	print("PLACED:", id)
	quit()


func _save(name: String) -> void:
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(name)
	print("SAVED:", ProjectSettings.globalize_path(name))
