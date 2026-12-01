extends GutTest
# P3 — mobile framing: fixed kiosk camera, safe areas and real touch path.

const CameraController = preload("res://scripts/visual/CameraController.gd")


func _spawn_main() -> Node:
	var main = load("res://scenes/Main.tscn").instantiate()
	add_child_autofree(main)
	await get_tree().process_frame
	await get_tree().process_frame
	return main


func test_portrait_viewport_settings() -> void:
	assert_eq(int(ProjectSettings.get_setting("display/window/size/viewport_width")), 1080)
	assert_eq(int(ProjectSettings.get_setting("display/window/size/viewport_height")), 1920)
	assert_eq(str(ProjectSettings.get_setting("display/window/stretch/mode")), "canvas_items")
	assert_eq(int(ProjectSettings.get_setting("display/window/handheld/orientation")), 1, "retrato")


func test_camera_is_fixed_on_kiosk_with_deterministic_limits() -> void:
	var main = await _spawn_main()
	var cam = main.get_node("Camera") as Camera2D
	assert_not_null(cam, "camera existe na cena")
	assert_true(cam.is_current(), "camera ativa")
	assert_eq(cam.target, main.kiosk_ref, "alvo fixo no quiosque")
	assert_eq(cam.zoom, Vector2.ONE, "zoom deterministico")
	assert_eq(cam.limit_left, 0)
	assert_eq(cam.limit_top, 0)
	assert_eq(cam.limit_right, 1080)
	assert_eq(cam.limit_bottom, 1920)
	assert_false(cam.limit_smoothed, "limites sem suavizacao")
	assert_eq(cam.smooth_speed, 5.0, "suavidade 5.0")


func test_kiosk_and_customer_row_fully_visible() -> void:
	var main = await _spawn_main()
	var cam = main.get_node("Camera") as Camera2D
	var view: Rect2 = cam.view_rect()
	assert_true(view.encloses(Rect2(main.kiosk_ref.position - Vector2(160, 220), Vector2(320, 440))), "quiosque inteiro no enquadramento")
	for st in main.stations_nodes:
		assert_true(view.encloses(Rect2(st.position - Vector2(90, 90), Vector2(180, 180))), "estacao visivel")
	GameState.unlocked_products = ["agua_coco"]
	main._spawn_customer()
	await get_tree().process_frame
	assert_eq(main.customers.size(), 1, "cliente do caminho real")
	var c = main.customers[0]
	assert_true(view.has_point(c.position), "cliente visivel")
	assert_true(view.has_point(Vector2(200, 1200)), "inicio da fila visivel")
	assert_true(view.has_point(Vector2(800, 1200)), "fim da fila visivel")


func test_hud_and_menu_respect_safe_area_and_central_play_area() -> void:
	var main = await _spawn_main()
	var hud = main.get_node("UI/HUD") as Control
	var menu = main.get_node("UI/MenuButtons") as Control
	var hud_rect := hud.get_global_rect()
	var menu_rect := menu.get_global_rect()
	assert_gte(hud_rect.position.x, 24.0, "margem lateral esquerda")
	assert_gte(hud_rect.position.y, 24.0, "margem superior")
	assert_lte(hud_rect.end.x, 1056.0, "margem lateral direita")
	assert_gte(menu_rect.position.y, 1000.0, "menu no rodape")
	assert_lte(menu_rect.end.y, 1896.0, "margem inferior de 24")
	for btn in menu.get_children():
		if btn is Button:
			assert_gte(btn.custom_minimum_size.x, 60.0, "alvo de toque largura")
			assert_gte(btn.custom_minimum_size.y, 60.0, "alvo de toque altura")
	var central := Rect2(Vector2(0, hud_rect.end.y), Vector2(1080, menu_rect.position.y - hud_rect.end.y))
	assert_true(central.encloses(Rect2(main.kiosk_ref.position - Vector2(160, 220), Vector2(320, 440))), "quiosque fora da UI")
	assert_true(central.has_point(Vector2(540, 1200)), "fila livre de UI")


func test_shake_only_on_events_and_resets() -> void:
	var main = await _spawn_main()
	var cam = main.get_node("Camera") as Camera2D
	assert_eq(cam.offset, Vector2.ZERO, "sem shake em repouso")
	await get_tree().create_timer(0.2).timeout
	assert_eq(cam.offset, Vector2.ZERO, "processo normal nao treme")
	main._on_customer_served()
	await get_tree().create_timer(0.05).timeout
	assert_ne(cam.offset, Vector2.ZERO, "venda dispara shake")
	await get_tree().create_timer(0.4).timeout
	assert_eq(cam.offset, Vector2.ZERO, "shake volta ao repouso")


func test_real_screen_touch_opens_asset_manager() -> void:
	var main = await _spawn_main()
	var btn = main.get_node("UI/MenuButtons/BtnAssets") as Button
	var center := btn.get_global_rect().get_center()
	var down := InputEventScreenTouch.new()
	down.pressed = true
	down.position = center
	Input.parse_input_event(down)
	main.get_viewport().push_input(down, true)
	await get_tree().process_frame
	var up := InputEventScreenTouch.new()
	up.pressed = false
	up.position = center
	Input.parse_input_event(up)
	main.get_viewport().push_input(up, true)
	await get_tree().process_frame
	var dlg = main.dialog_instances.get("AssetManager")
	assert_not_null(dlg, "toque real abre o gerenciador")
	if dlg:
		assert_true(dlg.visible, "modal visivel apos toque")
