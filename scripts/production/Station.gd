extends Node2D
# Kitchen station: queue of product ids, produces after N seconds.

signal produced(product_id: String)

const ProductIcons = preload("res://scripts/ui/ProductIcons.gd")

var station_id: String = ""
var level: int = 1
var queue: Array = []
var current: String = ""
var timer: float = 0.0

func _process(delta: float) -> void:
	if current == "" and queue.size() > 0:
		current = queue.pop_front()
		timer = Economy.production_time(current, level)
		AudioManager.play_sfx("prep_chop", AudioManager.BUS_SFX, -3.0, 0.08)
		_show_product(current)
		var vapor = get_node_or_null("Vapor")
		if vapor: vapor.emitting = true
		var progress = get_node_or_null("Progress")
		if progress: progress.value = 0
	if current != "":
		timer -= delta
		if timer <= 0:
			produced.emit(current)
			AudioManager.play_sfx("can_open", AudioManager.BUS_SFX, -2.0, 0.06)
			GameState.add_inventory(current, 1)
			# visual: ready
			var vapor = get_node_or_null("Vapor")
			if vapor: vapor.emitting = false
			var progress = get_node_or_null("Progress")
			if progress: progress.value = 100
			var icon = get_node_or_null("ProductIcon")
			if icon: icon.visible = false
			current = ""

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
