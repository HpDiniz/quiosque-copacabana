extends Node2D
# Kitchen station: queue of product ids, produces after N seconds.

signal produced(product_id: String)

const ProductIcons = preload("res://scripts/ui/ProductIcons.gd")

var station_id: String = ""
var level: int = 1
var queue: Array = []
var current: String = ""
var timer: float = 0.0
var _elapsed: float = 0.0
var _seq: int = 0
var _op_token: String = ""
var _current_op_id: String = ""
var _remote_starting: bool = false
var _remote_started: bool = false
var _remote_claiming: bool = false

func _process(delta: float) -> void:
	if current == "" and queue.size() > 0:
		_begin_next()
	if current == "":
		return
	if _remote_starting or _remote_claiming:
		return
	timer -= delta
	_elapsed += delta
	if timer > 0:
		return
	if ServerValidation.is_remote():
		_claim_remote()
	else:
		var res: Dictionary = ServerValidation.claim_production({
			"op_id": _current_op_id,
			"product_id": current,
			"station_id": station_id,
			"station_level": level,
			"elapsed": _elapsed,
		})
		_finish_visual(bool(res.get("ok", false)))
		_clear_current()


func _begin_next() -> void:
	current = queue.pop_front()
	_seq += 1
	_op_token = "%d_%d" % [Time.get_ticks_usec(), randi()]
	_current_op_id = "prod_%s_%s_%s_%d" % [station_id, current, _op_token, _seq]
	_elapsed = 0.0
	timer = Economy.production_time(current, level)
	AudioManager.play_sfx("prep_chop", AudioManager.BUS_SFX, -3.0, 0.08)
	_show_product(current)
	var vapor = get_node_or_null("Vapor")
	if vapor: vapor.emitting = true
	var progress = get_node_or_null("Progress")
	if progress: progress.value = 0
	if ServerValidation.is_remote():
		_remote_starting = true
		_remote_started = false
		_start_remote()
	else:
		_remote_starting = false
		_remote_started = true


func _start_remote() -> void:
	var res: Dictionary = await ServerValidation.start_production_remote(
		station_id, current, _current_op_id)
	if not bool(res.get("ok", false)):
		_remote_starting = false
		_remote_started = false
		push_warning("Production start rejected: %s" % str(res.get("reason", "unknown")))
		_finish_visual(false)
		_clear_current()
		return
	_remote_starting = false
	_remote_started = true
	# Count the full server duration from the confirmation, not from the request.
	timer = Economy.production_time(current, level)
	_elapsed = 0.0


func _claim_remote() -> void:
	_remote_claiming = true
	var res: Dictionary = await ServerValidation.claim_production_remote({
		"op_id": _current_op_id,
		"product_id": current,
		"station_id": station_id,
		"station_level": level,
	})
	var accepted := bool(res.get("ok", false))
	if not accepted:
		push_warning("Production claim rejected: %s" % str(res.get("reason", "unknown")))
	_finish_visual(accepted)
	_remote_claiming = false
	_remote_started = false
	_clear_current()


func _finish_visual(accepted: bool) -> void:
	if accepted:
		produced.emit(current)
		AudioManager.play_sfx("can_open", AudioManager.BUS_SFX, -2.0, 0.06)
	var vapor = get_node_or_null("Vapor")
	if vapor: vapor.emitting = false
	var progress = get_node_or_null("Progress")
	if progress: progress.value = 100 if accepted else 0
	var icon = get_node_or_null("ProductIcon")
	if icon: icon.visible = false


func _clear_current() -> void:
	current = ""
	_elapsed = 0.0
	_current_op_id = ""

func enqueue(product_id: String) -> bool:
	queue.append(product_id)
	return true

func _show_product(product_id: String) -> void:
	var icon = get_node_or_null("ProductIcon")
	if icon == null:
		return
	icon.texture = ProductIcons.atlas_for(product_id)
	icon.visible = icon.texture != null

func upgrade() -> void:
	level += 1
	if not GameState.stations.has(station_id):
		GameState.stations[station_id] = {"level": level, "queue": []}
	else:
		GameState.stations[station_id]["level"] = level
