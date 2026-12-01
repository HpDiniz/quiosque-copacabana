extends Node
# AudioManager: buses, pooled SFX with pitch variation, music crossfade, ducking and
# persisted volumes. Asset paths follow assets/audio conventions from the audio spec.

const AUDIO_CFG := "user://audio_settings.cfg"
const MAX_VOICES := 12
const POOL_SIZE := 20

const BUS_MUSIC := "Music"
const BUS_AMBIENT := "Ambient"
const BUS_SFX := "SFX"
const BUS_UI := "UI"

const DEFAULT_VOLUMES := {
	"Master": 1.0,
	"Music": 0.501,
	"Ambient": 0.398,
	"SFX": 1.0,
	"UI": 0.631,
}

const MUSIC_GAMEPLAY := "res://assets/audio/music/gameplay/springyspringo_-_bossa_hd.mp3"
const MUSIC_SHOP_THEME := "res://assets/audio/music/gameplay/mus_gameplay_shop_theme_loop.ogg"
const AMBIENT_BEACH := "res://assets/audio/sfx/ambient/beach/amb_beach_wind_loop.mp3"
const AMBIENT_KITCHEN := "res://assets/audio/sfx/ambient/kitchen/amb_kitchen_fry_sizzle_loop.mp3"

const SFX_LIBRARY := {
	"ui_click": [
		"res://assets/audio/sfx/ui/clicks/ui_click_primary_01.ogg",
		"res://assets/audio/sfx/ui/clicks/ui_click_primary_02.ogg",
		"res://assets/audio/sfx/ui/clicks/ui_click_primary_03.ogg",
		"res://assets/audio/sfx/ui/clicks/ui_click_primary_04.ogg",
	],
	"ui_back": ["res://assets/audio/sfx/ui/menus/ui_menu_back_01.ogg"],
	"ui_close": ["res://assets/audio/sfx/ui/menus/ui_menu_close_01.ogg"],
	"ui_confirm": ["res://assets/audio/sfx/ui/notifications/ui_notify_confirm_01.ogg"],
	"ui_success": ["res://assets/audio/sfx/ui/notifications/ui_notify_success_01.ogg"],
	"ui_error": ["res://assets/audio/sfx/ui/feedback/ui_feedback_error_01.ogg"],
	"ui_fail": ["res://assets/audio/sfx/ui/feedback/ui_feedback_fail_01.ogg"],
	"coin": ["res://assets/audio/sfx/gameplay/economy/sfx_economy_coin_01.ogg"],
	"coin_cascade": ["res://assets/audio/sfx/gameplay/economy/sfx_economy_coin_cascade.mp3"],
	"purchase": ["res://assets/audio/sfx/gameplay/economy/sfx_economy_purchase_01.ogg"],
	"prep_chop": ["res://assets/audio/sfx/gameplay/kitchen/sfx_kitchen_prep_chop_01.ogg"],
	"can_open": ["res://assets/audio/sfx/gameplay/cooking/sfx_cooking_can_open_01.mp3"],
	"serve_place": ["res://assets/audio/sfx/gameplay/serving/sfx_serving_place_01.ogg"],
	"customer_happy": ["res://assets/audio/sfx/gameplay/customers/sfx_customers_happy_01.ogg"],
	"customer_greeting": ["res://assets/audio/sfx/gameplay/customers/sfx_customers_happy_01.ogg"],
	"customer_impatient": ["res://assets/audio/sfx/gameplay/customers/sfx_customers_impatient_01.ogg"],
	"footstep_01": ["res://assets/audio/sfx/gameplay/movement/sfx_movement_footstep_01.ogg"],
	"footstep_02": ["res://assets/audio/sfx/gameplay/movement/sfx_movement_footstep_02.ogg"],
	"footstep_03": ["res://assets/audio/sfx/gameplay/movement/sfx_movement_footstep_03.ogg"],
	"level_up": ["res://assets/audio/music/jingles/jgl_achievement_small_01.ogg"],
}

var volumes: Dictionary = {}
var last_played: String = ""
var played_history: Array[String] = []
var current_music_path: String = ""

var _pool: Array[AudioStreamPlayer] = []
var _active: Array[AudioStreamPlayer] = []
var _pool_index := 0
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _ambient_players: Array[AudioStreamPlayer] = []
var _duck_tween: Tween
var _music_on_a := true
var _stream_cache: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_buses()
	_build_players()
	load_volumes()


func _ensure_buses() -> void:
	for bus_name in [BUS_MUSIC, BUS_AMBIENT, BUS_SFX, BUS_UI]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus_name)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")


func _build_players() -> void:
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "SFXPool%d" % i
		add_child(p)
		_pool.append(p)
	_music_a = AudioStreamPlayer.new()
	_music_a.name = "MusicA"
	_music_a.bus = BUS_MUSIC
	_music_a.volume_db = -80.0
	add_child(_music_a)
	_music_b = AudioStreamPlayer.new()
	_music_b.name = "MusicB"
	_music_b.bus = BUS_MUSIC
	_music_b.volume_db = -80.0
	add_child(_music_b)
	for i in range(2):
		var amb := AudioStreamPlayer.new()
		amb.name = "Ambient%d" % i
		amb.bus = BUS_AMBIENT
		amb.volume_db = -80.0
		add_child(amb)
		_ambient_players.append(amb)


# --- volumes -------------------------------------------------------------

func set_volume(bus_name: String, linear: float, persist: bool = true) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	volumes[bus_name] = clampf(linear, 0.0, 1.0)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(volumes[bus_name], 0.0001)))
	if persist:
		save_volumes()


func get_volume(bus_name: String) -> float:
	return float(volumes.get(bus_name, 1.0))


func save_volumes() -> void:
	var cfg := ConfigFile.new()
	for bus_name in volumes:
		cfg.set_value("volumes", bus_name, volumes[bus_name])
	cfg.save(AUDIO_CFG)


func load_volumes() -> void:
	volumes = DEFAULT_VOLUMES.duplicate(true)
	var cfg := ConfigFile.new()
	if cfg.load(AUDIO_CFG) == OK:
		for bus_name in DEFAULT_VOLUMES:
			if cfg.has_section_key("volumes", bus_name):
				volumes[bus_name] = float(cfg.get_value("volumes", bus_name))
	for bus_name in volumes:
		var idx := AudioServer.get_bus_index(bus_name)
		if idx != -1:
			AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(float(volumes[bus_name]), 0.0001)))


# --- sfx -----------------------------------------------------------------

func play_sfx(key: String, bus: String = BUS_SFX, vol_db: float = 0.0, pitch_range: float = 0.08) -> AudioStreamPlayer:
	var stream := _stream_for(key)
	if stream == null:
		return null
	return _play_stream(stream, key, bus, vol_db, pitch_range)


func _play_stream(stream: AudioStream, key: String, bus: String, vol_db: float, pitch_range: float) -> AudioStreamPlayer:
	_prune_active()
	var p: AudioStreamPlayer
	if _active.size() >= MAX_VOICES:
		p = _active.pop_front() as AudioStreamPlayer
		p.stop()
	else:
		p = _pool[_pool_index]
		_pool_index = (_pool_index + 1) % POOL_SIZE
	p.stream = stream
	p.bus = bus
	p.volume_db = vol_db
	p.pitch_scale = 1.0 + randf_range(-pitch_range, pitch_range)
	p.play()
	_active.append(p)
	last_played = key
	played_history.append(key)
	if played_history.size() > 32:
		played_history.pop_front()
	return p


func _prune_active() -> void:
	var still: Array[AudioStreamPlayer] = []
	for p in _active:
		if p.playing:
			still.append(p)
	_active = still


func _stream_for(key: String) -> AudioStream:
	var paths = SFX_LIBRARY.get(key)
	if paths == null or paths.is_empty():
		push_warning("Unknown SFX key: %s" % key)
		return null
	var path: String = paths[randi() % paths.size()]
	if not _stream_cache.has(path):
		var raw = load(path)
		if raw == null:
			push_warning("Missing audio file: %s" % path)
			return null
		_stream_cache[path] = raw
	return _stream_cache[path]


func play_ui_click() -> void:
	play_sfx("ui_click", BUS_UI, -2.0, 0.06)

func play_ui_back() -> void:
	play_sfx("ui_back", BUS_UI, -2.0, 0.04)

func play_ui_close() -> void:
	play_sfx("ui_close", BUS_UI, -2.0, 0.04)

func play_sale() -> void:
	play_sfx("coin", BUS_SFX, -1.0, 0.06)

func play_purchase() -> void:
	play_sfx("purchase", BUS_SFX, -2.0, 0.05)
	play_sfx("coin_cascade", BUS_SFX, -8.0, 0.05)
	duck_music()

func play_prepare(product_id: String) -> void:
	match product_id:
		"agua_coco", "mate":
			play_sfx("can_open", BUS_SFX, -2.0, 0.06)
		"pastel", "acai":
			play_sfx("prep_chop", BUS_SFX, -3.0, 0.08)
		_:
			play_sfx("serve_place", BUS_SFX, -3.0, 0.06)

func play_serve() -> void:
	play_sfx("serve_place", BUS_SFX, -2.0, 0.05)

func play_customer_greeting() -> void:
	play_sfx("customer_greeting", BUS_SFX, -10.0, 0.12)

func play_customer_happy() -> void:
	play_sfx("customer_happy", BUS_SFX, -4.0, 0.05)

func play_customer_impatient() -> void:
	play_sfx("customer_impatient", BUS_SFX, -3.0, 0.04)

func play_level_up() -> void:
	play_sfx("level_up", BUS_UI, -2.0, 0.02)
	duck_music()

func play_expand() -> void:
	play_purchase()


# --- music and ambience --------------------------------------------------

func play_music(path: String = MUSIC_GAMEPLAY, fade: float = 1.0) -> void:
	if path == current_music_path:
		var active := _music_a if _music_on_a else _music_b
		if active.playing:
			return
	crossfade_to(path, fade)


func crossfade_to(path: String, duration: float = 1.0) -> void:
	var stream := _looping_stream(path)
	if stream == null:
		return
	var old := _music_a if _music_on_a else _music_b
	var new := _music_b if _music_on_a else _music_a
	_music_on_a = not _music_on_a
	new.stream = stream
	new.volume_db = -60.0
	new.play()
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(new, "volume_db", 0.0, duration)
	tween.tween_property(old, "volume_db", -60.0, duration)
	tween.chain().tween_callback(func(): old.stop())
	current_music_path = path


func stop_music(fade: float = 0.8) -> void:
	var active := _music_a if _music_on_a else _music_b
	var tween := create_tween()
	tween.tween_property(active, "volume_db", -60.0, fade)
	tween.tween_callback(func(): active.stop())
	current_music_path = ""


func play_ambience() -> void:
	_start_ambient(0, AMBIENT_BEACH, -3.0)
	_start_ambient(1, AMBIENT_KITCHEN, -16.0)


func _start_ambient(index: int, path: String, vol_db: float) -> void:
	var p := _ambient_players[index]
	if p.playing:
		return
	var stream := _looping_stream(path)
	if stream == null:
		return
	p.stream = stream
	p.volume_db = vol_db
	p.play()


func _looping_stream(path: String) -> AudioStream:
	if _stream_cache.has(path):
		return _stream_cache[path]
	var stream = load(path)
	if stream == null:
		push_warning("Missing audio file: %s" % path)
		return null
	if stream is AudioStreamMP3:
		stream.loop = true
	elif stream is AudioStreamOggVorbis:
		stream.loop = true
	elif stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_stream_cache[path] = stream
	return stream


func duck_music(amount_db: float = -8.0, hold: float = 0.4) -> void:
	var idx := AudioServer.get_bus_index(BUS_MUSIC)
	if idx == -1:
		return
	var base_linear := get_volume(BUS_MUSIC)
	var duck_db := linear_to_db(maxf(base_linear * db_to_linear(amount_db), 0.0001))
	if _duck_tween and _duck_tween.is_valid():
		_duck_tween.kill()
	_duck_tween = create_tween()
	_duck_tween.tween_method(_set_music_bus_db, AudioServer.get_bus_volume_db(idx), duck_db, 0.1)
	_duck_tween.tween_interval(hold)
	_duck_tween.tween_method(_set_music_bus_db, duck_db, linear_to_db(base_linear), 0.3)


func _set_music_bus_db(value: float) -> void:
	var idx := AudioServer.get_bus_index(BUS_MUSIC)
	if idx != -1:
		AudioServer.set_bus_volume_db(idx, value)


func stop_all_sfx() -> void:
	for p in _active:
		p.stop()
	_active.clear()


func shutdown() -> void:
	if _duck_tween and _duck_tween.is_valid():
		_duck_tween.kill()
	_duck_tween = null
	for p in _active:
		if is_instance_valid(p):
			p.stop()
			p.stream = null
	_active.clear()
	for p in _pool:
		if is_instance_valid(p):
			p.stop()
			p.stream = null
	for p in [_music_a, _music_b]:
		if is_instance_valid(p):
			p.stop()
			p.stream = null
	for p in _ambient_players:
		if is_instance_valid(p):
			p.stop()
			p.stream = null
	_stream_cache.clear()
	current_music_path = ""


func _exit_tree() -> void:
	shutdown()
