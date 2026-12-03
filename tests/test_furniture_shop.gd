extends GutTest
# P3 — Dedicated furniture shop: 12 categories, purchase states, idempotency,
# inventory ownership/em uso and persistence.

var _snapshot: Dictionary
var main
var shop


func before_each() -> void:
	_snapshot = GameState.get_state_dict().duplicate(true)
	GameState.grid.placements.clear()
	GameState.furniture_inventory = {}
	GameState.coins = 2000
	GameState.level = 1
	main = load("res://scenes/Main.tscn").instantiate()
	add_child_autofree(main)
	await get_tree().process_frame
	await get_tree().process_frame
	main._open_dialog("FurnitureShop")
	await get_tree().process_frame
	shop = main.dialog_instances.get("FurnitureShop")
	assert_not_null(shop)
	shop.open_manager()


func after_each() -> void:
	GameState.apply_state(_snapshot)


func _buy(item_id: String) -> Dictionary:
	shop.select_tab("shop")
	shop.select_item(item_id)
	shop.confirm_purchase(item_id)  # arms a valid attempt
	return shop.confirm_purchase(item_id)


func test_shop_opens_with_all_twelve_categories_and_full_catalog() -> void:
	assert_true(shop.visible)
	assert_eq(shop._category_picker.item_count, 13, "todas + 12 categorias")
	assert_gte(Content.furniture.size(), 36)
	shop.select_tab("shop")
	assert_eq(shop._entries_for_tab().size(), 36, "loja lista o catalogo completo")
	for cat in shop.CATEGORY_ORDER:
		shop.select_category(cat)
		assert_gte(shop._entries_for_tab().size(), 3, "categoria %s navegavel" % cat)


func test_valid_purchase_debits_coins_and_adds_to_inventory() -> void:
	var baseline := GameState.grid.get_placement_count()
	var before := GameState.coins
	var res := _buy("cadeira_bambu")
	assert_true(bool(res.get("ok", false)))
	assert_eq(GameState.coins, before - 45, "saldo debitado")
	assert_eq(GameState.furniture_count("cadeira_bambu"), 1, "item no inventario")
	assert_eq(GameState.grid.get_placement_count(), baseline, "compra nao posiciona")
	assert_true(shop._status_label.text.contains("inventário"))


func test_duplicate_through_stable_op_id_is_idempotent() -> void:
	var item := Content.find_furniture("cadeira_bambu")
	var op := "shop_dup_%d" % Time.get_ticks_usec()
	var first: Dictionary = ServerValidation.purchase_furniture({
		"op_id": op, "furniture_id": "cadeira_bambu", "claimed_cost": int(item.get("price", 45)),
	})
	assert_true(bool(first.get("ok", false)))
	GameState.add_furniture_item("cadeira_bambu", 1)
	var coins := GameState.coins
	shop._pending_purchase = {"item_id": "cadeira_bambu", "op_id": op}
	var replay: Dictionary = shop.confirm_purchase("cadeira_bambu")
	assert_true(bool(replay.get("duplicate", false)))
	assert_eq(GameState.furniture_count("cadeira_bambu"), 1, "duplicata nao soma")
	assert_eq(GameState.coins, coins, "duplicata nao cobra")


func test_purchase_without_balance_is_refused() -> void:
	GameState.coins = 10
	var res := _buy("cadeira_bambu")
	assert_false(bool(res.get("ok", false)))
	assert_eq(str(res.get("reason", "")), "insufficient_balance")
	assert_eq(GameState.coins, 10)
	assert_eq(GameState.furniture_count("cadeira_bambu"), 0)


func test_purchase_below_required_level_is_refused() -> void:
	GameState.level = 1
	var res := _buy("geladeira_bambu")
	assert_false(bool(res.get("ok", false)))
	assert_eq(str(res.get("reason", "")), "level_too_low")
	assert_eq(GameState.coins, 2000)
	assert_eq(GameState.furniture_count("geladeira_bambu"), 0)


func test_inventory_shows_quantity_and_items_in_use() -> void:
	GameState.add_furniture_item("mesa_bambu", 2)
	GameState.grid.place(Vector2i(0, 0).x, Vector2i(0, 0).y, Vector2i(2, 1), 0, "mesa_bambu")
	shop.select_tab("inventory")
	shop.select_item("mesa_bambu")
	var entries: Array = shop._entries_for_tab()
	assert_eq(entries.size(), 1)
	assert_eq(int(entries[0].get("count", 0)), 2, "quantidade guardada")
	assert_eq(int(entries[0].get("in_use", 0)), 1, "quantidade em uso")
	assert_true(shop._detail_info.text.contains("Em uso: 1"))
	assert_eq(GameState.furniture_owned_total("mesa_bambu"), 3, "posse total")


func test_placed_only_item_cannot_be_sold_from_inventory() -> void:
	GameState.grid.place(0, 0, Vector2i(1, 1), 0, "cadeira_bambu")
	shop.select_tab("inventory")
	shop.select_item("cadeira_bambu")
	var before := GameState.coins
	assert_false(shop.sell_stored("cadeira_bambu"))
	assert_eq(GameState.coins, before, "item em uso nao vende")
	assert_eq(GameState.furniture_in_use("cadeira_bambu"), 1)


func test_selling_stored_item_requires_confirmation() -> void:
	GameState.add_furniture_item("cadeira_bambu", 1)
	shop.select_tab("inventory")
	shop.select_item("cadeira_bambu")
	var before := GameState.coins
	assert_false(shop.sell_stored("cadeira_bambu"), "primeiro toque arma")
	assert_eq(GameState.furniture_count("cadeira_bambu"), 1)
	assert_true(shop.sell_stored("cadeira_bambu"), "segundo toque vende")
	assert_eq(GameState.coins, before + 27)
	assert_eq(GameState.furniture_count("cadeira_bambu"), 0)


func test_purchase_persists_and_migrates() -> void:
	_buy("mesa_bambu")
	var saved := GameState.get_state_dict().duplicate(true)
	assert_eq(int(saved.get("furniture_inventory", {}).get("mesa_bambu", 0)), 1)
	GameState.apply_state(saved)
	assert_eq(GameState.furniture_count("mesa_bambu"), 1, "round-trip")
	var legacy := saved.duplicate(true)
	legacy.erase("furniture_inventory")
	GameState.apply_state(legacy)
	assert_eq(GameState.furniture_inventory.size(), 0, "save antigo migra sem erro")


func test_shop_can_hand_owned_item_to_construction() -> void:
	GameState.add_furniture_item("cadeira_bambu", 1)
	assert_true(shop.place_item("cadeira_bambu"))
	assert_false(shop.visible, "loja fecha")
	assert_true(main.construction_ref.active)
	assert_true(main.construction_ref.preview_from_inventory)
	assert_eq(str(main.construction_ref.preview_item.get("id", "")), "cadeira_bambu")


func test_empty_inventory_category_shows_empty_state() -> void:
	shop.select_tab("inventory")
	shop._category = "cozinha"
	shop._refresh()
	assert_true(shop._empty_label.visible, "estado vazio visivel")
	assert_eq(shop._entries_for_tab().size(), 0)
