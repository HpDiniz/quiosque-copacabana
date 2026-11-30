extends Node2D
# Kitchen station: queue of product ids, produces after N seconds.

signal produced(product_id: String)

var station_id: String = ""
var level: int = 1
var queue: Array = []
var current: String = ""
var timer: float = 0.0

func _process(delta: float) -> void:
	if current == "" and queue.size() > 0:
		current = queue.pop_front()
		timer = Economy.production_time(current, level)
		var vapor = get_node_or_null("Vapor")
		if vapor: vapor.emitting = true
		var progress = get_node_or_null("Progress")
		if progress: progress.value = 0
	if current != "":
		timer -= delta
		if timer <= 0:
			produced.emit(current)
			GameState.inventory[current] = GameState.inventory.get(current,0) + 1
			# visual: ready
			var vapor = get_node_or_null("Vapor")
			if vapor: vapor.emitting = false
			var progress = get_node_or_null("Progress")
			if progress: progress.value = 100
			current = ""

func enqueue(product_id: String) -> bool:
	queue.append(product_id)
	return true

func upgrade() -> void:
	level += 1
	if not GameState.stations.has(station_id):
		GameState.stations[station_id] = {"level": level, "queue": []}
	else:
		GameState.stations[station_id]["level"] = level
