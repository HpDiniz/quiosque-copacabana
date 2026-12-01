extends GutTest

const StationScript = preload("res://scripts/production/Station.gd")

func after_each() -> void:
	AudioManager.shutdown()

func test_all_buses_exist_and_route_to_master() -> void:
	for bus_name in ["Master", "Music", "Ambient", "SFX", "UI"]:
		assert_ne(AudioServer.get_bus_index(bus_name), -1, "bus %s" % bus_name)
	for bus_name in ["Music", "Ambient", "SFX", "UI"]:
		var idx := AudioServer.get_bus_index(bus_name)
		assert_eq(AudioServer.get_bus_send(idx), "Master", "%s envia ao Master" % bus_name)

func test_volume_is_saved_and_loaded() -> void:
	AudioManager.set_volume("SFX", 0.42)
	assert_almost_eq(AudioManager.get_volume("SFX"), 0.42, 0.01)
	var cfg := ConfigFile.new()
	assert_eq(cfg.load(AudioManager.AUDIO_CFG), OK, "config de audio deve existir")
	assert_almost_eq(float(cfg.get_value("volumes", "SFX")), 0.42, 0.01)
	AudioManager.volumes["SFX"] = 1.0
	AudioManager.load_volumes()
	assert_almost_eq(AudioManager.get_volume("SFX"), 0.42, 0.01)
	AudioManager.set_volume("SFX", 1.0)

func test_sfx_plays_on_requested_bus_with_pitch_variation() -> void:
	AudioManager.played_history.clear()
	var p := AudioManager.play_sfx("ui_click", "UI", -2.0, 0.06)
	assert_not_null(p, "player de UI")
	assert_eq(p.bus, "UI")
	assert_eq(AudioManager.last_played, "ui_click")
	assert_between(p.pitch_scale, 0.94, 1.06)
	assert_not_null(p.stream)

func test_voice_limit_is_respected() -> void:
	AudioManager.stop_all_sfx()
	for i in range(30):
		AudioManager.play_sfx("coin")
	assert_lte(AudioManager._active.size(), AudioManager.MAX_VOICES, "limite de vozes")

func test_duck_music_restores_bus_volume() -> void:
	var idx := AudioServer.get_bus_index("Music")
	var before := AudioServer.get_bus_volume_db(idx)
	AudioManager.duck_music(-8.0, 0.05)
	await wait_seconds(0.6)
	assert_almost_eq(AudioServer.get_bus_volume_db(idx), before, 0.6)

func test_music_crossfade_sets_current_track() -> void:
	AudioManager.play_music(AudioManager.MUSIC_GAMEPLAY, 0.1)
	assert_eq(AudioManager.current_music_path, AudioManager.MUSIC_GAMEPLAY)
	await wait_seconds(0.2)
	var any_playing := AudioManager._music_a.playing or AudioManager._music_b.playing
	assert_true(any_playing, "uma faixa de musica deve estar tocando")

func test_menu_button_plays_click_through_real_signal() -> void:
	var main = load("res://scenes/Main.tscn").instantiate()
	add_child_autofree(main)
	await get_tree().process_frame
	AudioManager.played_history.clear()
	var btn = main.get_node("UI/MenuButtons/BtnShop")
	btn.pressed.emit()
	assert_true(AudioManager.played_history.has("ui_click"), "clique do botao toca UI")

func test_station_enqueue_and_production_play_sounds() -> void:
	GameState.inventory = {}
	AudioManager.played_history.clear()
	var st = StationScript.new()
	add_child_autofree(st)
	st.station_id = "balcao"
	st.level = 1
	st.enqueue("agua_coco")
	st._process(0.01)
	assert_true(AudioManager.played_history.has("prep_chop"), "inicio do preparo toca corte")
	var total := Economy.production_time("agua_coco", 1)
	for i in range(20):
		st._process(total / 20.0 + 0.01)
	assert_gt(int(GameState.inventory.get("agua_coco", 0)), 0)
	assert_true(AudioManager.played_history.has("can_open"), "coco pronto toca abrir lata")

func test_customer_arrival_plays_greeting_once() -> void:
	var main = load("res://scenes/Main.tscn").instantiate()
	add_child_autofree(main)
	await get_tree().process_frame
	AudioManager.played_history.clear()
	main._spawn_customer()
	var count := 0
	for key in AudioManager.played_history:
		if key == "customer_greeting":
			count += 1
	assert_eq(count, 1, "chegada do cliente sauda uma vez")

func test_customer_serve_plays_payment_and_happy() -> void:
	GameState.inventory = {"agua_coco": 1}
	GameState.coins = 0
	AudioManager.played_history.clear()
	var c = load("res://scenes/customer/Customer.tscn").instantiate()
	add_child_autofree(c)
	c.setup("agua_coco", 30.0, 1.0)
	var ok: bool = await c.try_serve()
	assert_true(ok)
	assert_true(AudioManager.played_history.has("coin"), "venda toca moeda")
	assert_true(AudioManager.played_history.has("customer_happy"), "cliente feliz")

func test_real_stream_is_decodable() -> void:
	# playback position nao avanca no driver dummy do headless; validar o stream real importado
	var p := AudioManager.play_sfx("coin", "SFX", 0.0, 0.0)
	assert_not_null(p)
	assert_gt(p.stream.get_length(), 0.0, "stream de moeda deve ter duracao")
	var music = load(AudioManager.MUSIC_GAMEPLAY)
	assert_not_null(music, "musica deve importar")
	assert_gt(music.get_length(), 10.0, "musica deve ter duracao de trilha")

func test_impatient_customer_plays_warning_once() -> void:
	GameState.inventory = {}
	AudioManager.played_history.clear()
	var c = load("res://scenes/customer/Customer.tscn").instantiate()
	add_child_autofree(c)
	c.setup("agua_coco", 10.0, 1.0)
	c._process(8.0)
	c._process(0.5)
	var count := 0
	for key in AudioManager.played_history:
		if key == "customer_impatient":
			count += 1
	assert_eq(count, 1, "aviso de impaciencia toca uma vez")
