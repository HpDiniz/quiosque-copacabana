extends SceneTree
# P3 capture helper: renders the dedicated furniture shop and inventory at the
# current window size. Run with xvfb-run for a device-free screenshot.
#   xvfb-run -a godot --path . --resolution 1080x1920 -s tools/capture_furniture_shop.gd


func _initialize() -> void:
	await _run()


func _run() -> void:
	var forced_w := int(OS.get_environment("CAPTURE_W"))
	var forced_h := int(OS.get_environment("CAPTURE_H"))
	if forced_w > 0 and forced_h > 0:
		root.content_scale_size = Vector2i(forced_w, forced_h)
		root.size = Vector2i(forced_w, forced_h)
	var main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	for i in range(20):
		await process_frame
	await create_timer(0.5).timeout
	var gs = root.get_node("GameState")
	gs.coins = 2000
	gs.level = 4
	gs.furniture_inventory = {}
	gs.grid.placements.clear()
	main._open_dialog("FurnitureShop")
	for i in range(3):
		await process_frame
	var shop = main.dialog_instances.get("FurnitureShop")
	shop.name = "FurnitureShop"
	shop.open_manager()
	shop.select_tab("shop")
	shop.select_category("todos")
	await create_timer(0.4).timeout
	_save("p3_shop_all")

	shop.select_category("mesas")
	await create_timer(0.3).timeout
	_save("p3_shop_mesas")

	# Locked by level.
	gs.level = 1
	shop.select_category("cozinha")
	shop.select_item("geladeira_bambu")
	await create_timer(0.3).timeout
	_save("p3_shop_locked")

	# Insufficient balance.
	gs.coins = 10
	shop.select_category("cadeiras")
	shop.select_item("cadeira_bambu")
	await create_timer(0.3).timeout
	_save("p3_shop_no_balance")

	# Inventory ownership + "em uso".
	gs.coins = 2000
	gs.level = 4
	gs.add_furniture_item("mesa_bambu", 2)
	gs.add_furniture_item("cadeira_bambu", 3)
	gs.add_furniture_item("vaso_praia", 1)
	gs.grid.place(0, 3, Vector2i(2, 1), 0, "mesa_bambu")
	gs.grid.place(0, 5, Vector2i(1, 1), 0, "cadeira_bambu")
	shop.select_category("todos")
	shop.select_tab("inventory")
	await create_timer(0.4).timeout
	_save("p3_inventory")

	await pretty_name(shop)
	quit()


func _save(base: String) -> void:
	var size: Vector2i = root.get_viewport().get_visible_rect().size
	var path := "res://docs/screenshots/%s_%dx%d.png" % [base, size.x, size.y]
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(path)
	print("SAVED:", ProjectSettings.globalize_path(path))


func pretty_name(shop) -> void:
	shop.select_tab("shop")
	shop.select_category("todos")
	shop.select_item("mesa_redonda")
	await create_timer(0.3).timeout
	_save("p3_shop_detail")
