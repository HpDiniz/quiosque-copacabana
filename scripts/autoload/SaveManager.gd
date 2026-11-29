extends Node

var _dirty := false
var _timer: Timer

func _ready() -> void:
	_timer = Timer.new()
	_timer.wait_time = 0.5
	_timer.one_shot = true
	_timer.timeout.connect(_do_save)
	add_child(_timer)

func schedule_save() -> void:
	_dirty = true
	_timer.start()

func _do_save() -> void:
	if not _dirty: return
	_dirty = false
	var d := GameState.get_state_dict()
	var f := FileAccess.open(GameState.SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))
		f.close()
	# try server sync (best effort)
	SupabaseClient.sync_state(d)

func force_save() -> void:
	_timer.stop()
	_do_save()

func load_from_server_then_local() -> void:
	# reconciliation: last save wins
	var remote = await SupabaseClient.fetch_state()
	if typeof(remote) == TYPE_DICTIONARY and remote.has("last_save_ts"):
		if int(remote.get("last_save_ts",0)) > GameState.last_save_ts:
			GameState.apply_state(remote)
			return
	GameState.load_local()
