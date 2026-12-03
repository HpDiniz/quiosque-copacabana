extends GutTest

const DIALOGS := ["Shop", "Profile", "FriendsUI", "RankingUI", "VisitKioskUI"]
const ProductIcons = preload("res://scripts/ui/ProductIcons.gd")

func after_each() -> void:
	AudioManager.shutdown()

func after_all() -> void:
	AudioManager.shutdown()
	for child in AudioManager.get_children():
		if child is AudioStreamPlayer:
			child.free()
	await get_tree().process_frame
	await get_tree().process_frame

func _spawn_main() -> Node:
	var inst = load("res://scenes/Main.tscn").instantiate()
	add_child_autofree(inst)
	await get_tree().process_frame
	return inst

func test_every_menu_dialog_opens_inside_tree() -> void:
	var main = await _spawn_main()
	for name in DIALOGS:
		main._open_dialog(name)
		await get_tree().process_frame
		var dlg = main.dialog_instances.get(name)
		assert_not_null(dlg, "%s deve ser instanciado" % name)
		assert_true(dlg.is_inside_tree(), "%s deve entrar na arvore" % name)
		assert_true(dlg.visible, "%s deve abrir visivel" % name)
		dlg.hide()

func test_dialog_is_reused_not_duplicated() -> void:
	var main = await _spawn_main()
	main._open_dialog("Profile")
	await get_tree().process_frame
	var first = main.dialog_instances.get("Profile")
	first.hide()
	await get_tree().process_frame
	main._open_dialog("Profile")
	await get_tree().process_frame
	var second = main.dialog_instances.get("Profile")
	assert_same(first, second, "reabrir deve reaproveitar a mesma instancia")
	assert_true(second.visible)

func test_furniture_menu_button_opens_dedicated_shop() -> void:
	var main = await _spawn_main()
	var btn_furniture = main.get_node_or_null("UI/MenuButtons/BtnFurniture")
	assert_not_null(btn_furniture, "menu tem botao de moveis")
	btn_furniture.pressed.emit()
	await get_tree().process_frame
	var shop = main.dialog_instances.get("FurnitureShop")
	assert_not_null(shop, "botao abre a loja dedicada")
	assert_true(shop.is_inside_tree())
	assert_true(shop.visible, "loja dedicada visivel")


func test_shop_gets_kiosk_and_area_refs() -> void:
	var main = await _spawn_main()
	main._open_dialog("Shop")
	await get_tree().process_frame
	var shop = main.dialog_instances.get("Shop")
	assert_not_null(shop.quiosque_ref, "Shop precisa da referencia do quiosque")
	assert_not_null(shop.area_ref, "Shop precisa da area de expansao")

func test_station_controls_enqueue_product() -> void:
	var added := not GameState.unlocked_stations.has("cozinha1")
	if added:
		GameState.unlocked_stations.append("cozinha1")
	var main = await _spawn_main()
	var st = main.stations_nodes[0]
	var found: Button = null
	for ch in st.get_children():
		if ch is Button and ch.text == "Produzir":
			found = ch
	assert_not_null(found, "estacao precisa de botao Produzir")
	found.pressed.emit()
	var logic = st.get_node_or_null("StationLogic")
	assert_not_null(logic, "estacao precisa da logica de producao")
	assert_eq(logic.queue.size(), 1, "Produzir deve enfileirar um produto")
	if added:
		GameState.unlocked_stations.erase("cozinha1")

func test_product_icons_have_atlas() -> void:
	for id in ["agua_coco", "acai", "pastel", "mate", "suco"]:
		var atlas = ProductIcons.atlas_for(id)
		assert_not_null(atlas, "icone de %s" % id)
		assert_not_null(atlas.atlas, "sheet de %s" % id)

func test_inventory_helpers() -> void:
	GameState.inventory = {}
	GameState.add_inventory("agua_coco", 2)
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 2)
	assert_true(GameState.remove_inventory("agua_coco", 1))
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 1)
	assert_false(GameState.remove_inventory("acai", 1), "sem estoque nao remove")
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 1)

func test_served_customer_does_not_go_angry() -> void:
	GameState.inventory = {"agua_coco": 1}
	GameState.coins = 0
	var c = load("res://scenes/customer/Customer.tscn").instantiate()
	add_child_autofree(c)
	c.setup("agua_coco", 30.0, 1.0)
	var before: float = c.patience
	c.try_serve()
	c._process(100.0)
	assert_eq(c.patience, before, "cliente atendido nao perde paciencia")
