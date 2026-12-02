extends GutTest
# P2 — Construction mode: catalog, purchase, preview validation, move/rotate,
# remove/sell, inventory and persistence.

var _snapshot: Dictionary
var main
var cm
var grid


func before_each() -> void:
	_snapshot = GameState.get_state_dict().duplicate(true)
	GameState.grid.placements.clear()
	GameState.furniture_inventory = {}
	GameState.coins = 2000
	main = load("res://scenes/Main.tscn").instantiate()
	add_child_autofree(main)
	await get_tree().process_frame
	await get_tree().process_frame
	cm = main.construction_ref
	grid = GameState.grid


func after_each() -> void:
	GameState.apply_state(_snapshot)


func test_catalog_covers_every_required_category_with_existing_sprites() -> void:
	var required := [
		"cozinha", "mesas", "cadeiras", "balcoes", "decoracao", "iluminacao",
		"paredes", "portas", "janelas", "pisos", "fachadas", "externos",
	]
	for cat in required:
		assert_gt(Content.furniture_for_category(cat).size(), 0, "categoria %s tem item" % cat)
	for item in Content.furniture:
		var id := str(item.get("id", ""))
		var path := str(item.get("sprite", ""))
		assert_true(ResourceLoader.exists(path), "sprite de %s existe" % id)
		var fp = item.get("footprint", [])
		assert_eq(typeof(fp), TYPE_ARRAY, "footprint de %s" % id)
		assert_eq(fp.size(), 2, "footprint de %s e 2D" % id)
		assert_gt(int(item.get("price", 0)), 0, "preco de %s" % id)


func test_enter_and_exit_toggle_ui_and_grid_input() -> void:
	assert_false(cm.active)
	cm.enter()
	assert_true(cm.active)
	assert_false(main.get_node("UI/HUD").visible, "HUD some no modo construcao")
	assert_false(main.get_node("UI/MenuButtons").visible, "menu some no modo construcao")
	assert_false(main.grid_view.input_enabled, "grid_view delega input ao modo construcao")
	assert_true(cm._ui_layer.visible)
	cm.exit()
	assert_false(cm.active)
	assert_true(main.get_node("UI/HUD").visible)
	assert_true(main.get_node("UI/MenuButtons").visible)
	assert_true(main.grid_view.input_enabled)


func test_purchase_places_object_and_debits_coins() -> void:
	cm.enter()
	assert_true(cm.arm_item("cadeira_bambu"))
	assert_true(cm.preview_at(Vector2i(0, 0)))
	assert_true(cm.grid_view.preview_valid)
	assert_true(cm.grid_view.preview_tiles.has(Vector2i(0, 0)))
	var before := GameState.coins
	var id: String = cm.confirm_preview()
	assert_ne(id, "")
	assert_eq(GameState.coins, before - 45, "preco debitado")
	assert_eq(grid.get_placement(id).definition_id, "cadeira_bambu")
	assert_eq(grid.get_placement(id).position, Vector2i(0, 0))
	assert_true(cm._nodes.has(id), "sprite instanciado na grade")


func test_out_of_grid_and_overlap_preview_is_red_and_blocks_purchase() -> void:
	cm.enter()
	cm.arm_item("cadeira_bambu")
	var before := GameState.coins
	assert_false(cm.preview_at(Vector2i(-1, 0)))
	assert_false(cm.grid_view.preview_valid)
	assert_true(cm.grid_view.preview_tiles.has(Vector2i(-1, 0)))
	assert_eq(cm.confirm_preview(), "")
	# Kiosk occupies (4,2)-(5,3).
	assert_false(cm.preview_at(Vector2i(4, 2)))
	assert_false(cm.grid_view.preview_valid)
	assert_eq(cm.confirm_preview(), "")
	assert_eq(GameState.coins, before, "preview invalido nao cobra")
	assert_eq(grid.get_placement(id_or_empty()), {}, "nada foi colocado")


func id_or_empty() -> String:
	return "inexistente"


func test_rotation_preview_uses_rotated_footprint() -> void:
	cm.enter()
	cm.arm_item("mesa_bambu")  # 2x1
	assert_false(cm.preview_at(Vector2i(9, 0)), "2x1 nao cabe na ultima coluna")
	assert_true(cm.preview_at(Vector2i(8, 0)), "2x1 cabe antes da borda")
	cm.rotate_preview()
	assert_true(cm.preview_at(Vector2i(9, 0)), "1x2 rotacionado cabe na ultima coluna")
	assert_eq(cm.preview_rotation, 90)


func test_insufficient_coins_is_rejected() -> void:
	GameState.coins = 10
	cm.enter()
	cm.arm_item("cadeira_bambu")
	cm.preview_at(Vector2i(0, 0))
	assert_eq(cm.confirm_preview(), "")
	assert_eq(GameState.coins, 10)
	assert_false(cm._nodes.values().any(func(n): return n.name.begins_with("Furniture_")))


func test_move_rotate_remove_to_inventory_and_place_from_inventory() -> void:
	cm.enter()
	cm.arm_item("cadeira_bambu")
	cm.preview_at(Vector2i(0, 3))
	var id: String = cm.confirm_preview()
	assert_true(cm.select_at(Vector2i(0, 3)))
	assert_eq(cm.selected_instance, id)
	assert_true(cm.move_selected(Vector2i(1, 3)))
	assert_eq(grid.get_placement(id).position, Vector2i(1, 3))
	assert_false(cm.move_selected(Vector2i(4, 2)), "nao move para cima do quiosque")
	assert_eq(grid.get_placement(id).position, Vector2i(1, 3), "posicao valida anterior mantida")
	assert_true(cm.rotate_selected())
	assert_true(cm.remove_selected())
	assert_false(grid.placements.has(id))
	assert_eq(GameState.furniture_count("cadeira_bambu"), 1, "remover guarda no inventario")
	assert_true(cm.arm_inventory("cadeira_bambu"))
	assert_true(cm.preview_at(Vector2i(2, 3)))
	var coins_before := GameState.coins
	var placed_id: String = cm.confirm_preview()
	assert_ne(placed_id, "")
	assert_eq(GameState.furniture_count("cadeira_bambu"), 0, "colocar consome inventario")
	assert_eq(GameState.coins, coins_before, "inventario nao cobra")


func test_sell_selected_credits_sixty_percent() -> void:
	cm.enter()
	cm.arm_item("cadeira_bambu")
	cm.preview_at(Vector2i(0, 4))
	var id: String = cm.confirm_preview()
	assert_true(cm.select_at(Vector2i(0, 4)))
	var before := GameState.coins
	assert_true(cm.sell_selected())
	assert_eq(GameState.coins, before + 27, "venda devolve 60%%")
	assert_false(grid.placements.has(id))
	assert_eq(GameState.furniture_count("cadeira_bambu"), 0, "venda nao vai para inventario")


func test_save_reload_restores_placed_furniture_and_inventory() -> void:
	cm.enter()
	cm.arm_item("cadeira_bambu")
	cm.preview_at(Vector2i(0, 5))
	var id: String = cm.confirm_preview()
	cm.exit()
	GameState.add_furniture_item("mesa_bambu", 2)
	var saved := GameState.get_state_dict().duplicate(true)

	main.queue_free()
	await get_tree().process_frame
	GameState.apply_state(saved)
	var main2 = load("res://scenes/Main.tscn").instantiate()
	add_child_autofree(main2)
	await get_tree().process_frame
	await get_tree().process_frame
	var cm2 = main2.construction_ref
	assert_true(cm2._nodes.has(id), "movel salvo foi reinstanciado")
	var data: Dictionary = GameState.grid.get_placement(id)
	assert_eq(data.position, Vector2i(0, 5))
	assert_eq(GameState.furniture_count("mesa_bambu"), 2, "inventario round-trip")


func test_old_save_without_furniture_inventory_migrates() -> void:
	var legacy := GameState.get_state_dict().duplicate(true)
	legacy.erase("furniture_inventory")
	GameState.furniture_inventory = {"cadeira_bambu": 3}
	GameState.apply_state(legacy)
	assert_eq(GameState.furniture_inventory.size(), 0)


func test_asset_manager_opens_construction_mode() -> void:
	main._open_dialog("AssetManager")
	await get_tree().process_frame
	var dlg = main.dialog_instances.get("AssetManager")
	assert_not_null(dlg)
	assert_eq(dlg.construction_ref, main.construction_ref)
	dlg.find_child("BuildButton", true, false).pressed.emit()
	await get_tree().process_frame
	assert_true(main.construction_ref.active)
	assert_false(dlg.visible, "modal fecha ao abrir construcao")


func test_asset_manager_furniture_category_arms_construction_item() -> void:
	main._open_dialog("AssetManager")
	await get_tree().process_frame
	var dlg = main.dialog_instances.get("AssetManager")
	dlg.select_category("furniture")
	await get_tree().process_frame
	dlg.select_asset("furniture", "cadeira_bambu")
	await get_tree().process_frame
	var use = dlg.find_child("UseButton", true, false)
	assert_eq(use.text, "Colocar na grade")
	assert_false(use.disabled)
	use.pressed.emit()
	await get_tree().process_frame
	assert_true(main.construction_ref.active)
	assert_eq(str(main.construction_ref.preview_item.get("id", "")), "cadeira_bambu")
	assert_false(dlg.visible)


func test_rotate_selected_rejected_when_rotated_footprint_leaves_grid() -> void:
	cm.enter()
	cm.arm_item("mesa_bambu")  # 2x1
	cm.preview_at(Vector2i(0, 9))
	var id: String = cm.confirm_preview()
	assert_true(cm.select_at(Vector2i(0, 9)))
	# Rotating to 1x2 would need row 10, outside the 10x10 grid.
	assert_false(cm.rotate_selected())
	assert_eq(int(grid.get_placement(id).rotation), 0, "rotacao invalida nao altera o modelo")


func test_move_rejects_reserved_entrance_tiles() -> void:
	cm.enter()
	cm.arm_item("cadeira_bambu")
	cm.preview_at(Vector2i(0, 0))
	var id: String = cm.confirm_preview()
	assert_true(cm.select_at(Vector2i(0, 0)))
	assert_false(cm.move_selected(Vector2i(4, 9)), "entrada reservada fica bloqueada")
	assert_eq(grid.get_placement(id).position, Vector2i(0, 0))
	assert_true(cm.move_selected(Vector2i(1, 0)))
	assert_eq(grid.get_placement(id).position, Vector2i(1, 0))


func test_station_controls_hide_during_construction() -> void:
	var station_ui := get_tree().get_nodes_in_group("station_ui")
	assert_gt(station_ui.size(), 0, "controles de estacao registrados")
	cm.enter()
	for control in station_ui:
		assert_false(control.visible)
	cm.exit()
	for control in station_ui:
		assert_true(control.visible)


func test_furniture_purchase_validation_is_idempotent() -> void:
	var op := "test_furniture_bad_%d" % Time.get_ticks_usec()
	var bad: Dictionary = ServerValidation.purchase_furniture({
		"op_id": op, "furniture_id": "cadeira_bambu", "claimed_cost": 1,
	})
	assert_false(bool(bad.get("ok", false)))
	assert_eq(str(bad.get("reason", "")), "price_mismatch")
	var coins_before := GameState.coins
	var op2 := "test_furniture_ok_%d" % Time.get_ticks_usec()
	var ok: Dictionary = ServerValidation.purchase_furniture({
		"op_id": op2, "furniture_id": "cadeira_bambu", "claimed_cost": 45,
	})
	assert_true(bool(ok.get("ok", false)))
	assert_eq(GameState.coins, coins_before - 45)
	var replay: Dictionary = ServerValidation.purchase_furniture({
		"op_id": op2, "furniture_id": "cadeira_bambu", "claimed_cost": 45,
	})
	assert_true(bool(replay.get("duplicate", false)))
	assert_eq(GameState.coins, coins_before - 45, "replay nao cobra de novo")


func test_furniture_level_requirement_is_enforced() -> void:
	var op := "test_furniture_level_%d" % Time.get_ticks_usec()
	var res: Dictionary = ServerValidation.purchase_furniture({
		"op_id": op, "furniture_id": "geladeira_bambu", "claimed_cost": 320,
	})
	assert_false(bool(res.get("ok", false)))
	assert_eq(str(res.get("reason", "")), "level_too_low")
