extends Node

var _dirty := false
var _timer: Timer

func _ready() -> void:
	_timer = Timer.new()
	_timer.wait_time = 0.5
	_timer.one_shot = true
	_timer.timeout.connect(_do_save)
	add_child(_timer)

func _notification(what: int) -> void:
	# Flush the queue/current operation when the app goes to background or closes.
	if what == NOTIFICATION_WM_CLOSE_REQUEST \
			or what == NOTIFICATION_WM_GO_BACK_REQUEST \
			or what == NOTIFICATION_APPLICATION_PAUSED:
		force_save()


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
	# Reconnect: reconcile pending offline production first, then apply the
	# authoritative server save. The local file is only used when no remote
	# state is available (the server state always wins).
	await ProductionSync.reconcile_after_reconnect()
	var remote = await SupabaseClient.fetch_state()
	if typeof(remote) == TYPE_DICTIONARY and remote.has("last_save_ts"):
		GameState.apply_state(remote)
		return
	GameState.load_local()
