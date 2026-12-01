extends SceneTree
# Evidence generator for P4d: expansion preview + built kiosk screenshots.
# Run with: xvfb-run -a godot --path . -s res://tools/screenshot_expansion.gd

const OUT_DIR := "/home/dev/OpenBot/Shared/expansion_p4d"


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	await process_frame
	var gs = root.get_node_or_null("GameState")
	if gs:
		gs.coins = 2000
		gs.level = 5
		gs.expansions = []
		gs.expansion_bought = false
	var main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	for i in range(4):
		await process_frame
	main._open_dialog("AssetManager")
	for i in range(3):
		await process_frame
	var manager = main.dialog_instances.get("AssetManager")
	if manager:
		manager.select_category("expansion")
		manager.select_asset("expansion", "salao")
		for i in range(3):
			await process_frame
		await manager._on_upgrade()   # first touch: preview/confirmation
		for i in range(3):
			await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(OUT_DIR + "/expansion_preview.png")
	if manager:
		await manager._on_upgrade()   # second touch: build salao
		manager.select_asset("expansion", "cozinha_extra")
		await manager._on_upgrade()   # preview cozinha extra
		await manager._on_upgrade()   # build cozinha extra
		for i in range(3):
			await process_frame
		manager.hide()
	for i in range(4):
		await process_frame
	var img2 := root.get_viewport().get_texture().get_image()
	img2.save_png(OUT_DIR + "/expansion_built.png")
	quit()
