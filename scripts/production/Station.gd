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

func _process(delta: float) -> void:
	if current == "" and queue.size() > 0:
		current = queue.pop_front()
		_seq += 1
		_op_token = "%d_%d" % [Time.get_ticks_usec(), randi()]
		_elapsed = 0.0
		timer = Economy.production_time(current, level)
		AudioManager.play_sfx("prep_chop", AudioManager.BUS_SFX, -3.0, 0.08)
		_show_product(current)
		var vapor = get_node_or_null("Vapor")
		if vapor: vapor.emitting = true
		var progress = get_node_or_null("Progress")
		if progress: progress.value = 0
	if current != "":
		timer -= delta
		_elapsed += delta
		if timer <= 0:
			var req := {
				"op_id": "prod_%s_%s_%s_%d" % [station_id, current, _op_token, _seq],
				"product_id": current,
				"station_id": station_id,
				"station_level": level,
				"elapsed": _elapsed,
			}
			var accepted := true
			if ServerValidation.is_remote():
				_claim_remote(req)
			else:
				var res: Dictionary = ServerValidation.claim_production(req)
				accepted = bool(res.get("ok", false))
			if accepted:
				produced.emit(current)
				AudioManager.play_sfx("can_open", AudioManager.BUS_SFX, -2.0, 0.06)
			var vapor = get_node_or_null("Vapor")
			if vapor: vapor.emitting = false
			var progress = get_node_or_null("Progress")
			if progress: progress.value = 100 if accepted else 0
			var icon = get_node_or_null("ProductIcon")
			if icon: icon.visible = false
			current = ""
			_elapsed = 0.0


func _claim_remote(req: Dictionary) -> void:
	var res: Dictionary = await ServerValidation.claim_production_remote(req)
	if not bool(res.get("ok", false)):
		push_warning("Production rejected: %s" % str(res.get("reason", "unknown")))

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
