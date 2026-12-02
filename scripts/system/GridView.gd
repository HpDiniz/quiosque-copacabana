# GridView: isometric renderer + hit testing for the GridPlacement model.
# Draws the 10x10 diamond grid, tile states (free/occupied/blocked), and the
# current selection. It never owns game data: GameState.grid is the source.

extends Node2D

signal tile_selected(tile: Vector2i)
signal tile_deselected

const GridPlacementScript = preload("res://scripts/system/GridPlacement.gd")

const TILE_W := 96
const TILE_H := 48

const COLOR_FREE := Color(0.96, 0.84, 0.58, 0.62)
const COLOR_OCCUPIED := Color(0.93, 0.52, 0.32, 0.72)
const COLOR_BLOCKED := Color(0.33, 0.34, 0.40, 0.78)
const COLOR_GRID := Color(0.36, 0.28, 0.2, 0.32)
const COLOR_SELECTED := Color(1.0, 0.95, 0.6, 0.95)

# World position of the center of tile (0,0).
var origin: Vector2 = Vector2(540, 450)
var grid = null
var blocked_tiles: Dictionary = {}
var selected_tile: Vector2i = Vector2i(-1, -1)
var input_enabled: bool = true
var preview_tiles: Dictionary = {}
var preview_valid: bool = true


func _ready() -> void:
	if grid == null:
		grid = GameState.grid
	z_index = 1
	set_process_unhandled_input(true)
	queue_redraw()


func setup(new_origin: Vector2, model = null) -> void:
	origin = new_origin
	if model != null:
		grid = model
	queue_redraw()


func set_blocked(tile: Vector2i) -> void:
	if _in_bounds(tile):
		blocked_tiles[Vector2i(tile)] = true
		queue_redraw()


func clear_blocked(tile: Vector2i) -> void:
	blocked_tiles.erase(tile)
	queue_redraw()


# --- Placement preview ---------------------------------------------------

# Marks every tile covered by a preview footprint. Invalid previews paint the
# whole footprint red, including out-of-grid tiles.
func show_placement_preview(tile: Vector2i, footprint: Vector2i, rotation: int = 0, valid: bool = true) -> void:
	preview_tiles.clear()
	preview_valid = valid
	var size: Vector2i = grid.rotated_size(footprint, rotation)
	for dx in range(size.x):
		for dy in range(size.y):
			preview_tiles[Vector2i(tile.x + dx, tile.y + dy)] = valid
	queue_redraw()


func clear_placement_preview() -> void:
	preview_tiles.clear()
	preview_valid = true
	queue_redraw()


func refresh() -> void:
	queue_redraw()


# --- Coordinates ---

func tile_to_world(tile: Vector2) -> Vector2:
	return origin + Vector2(
		(tile.x - tile.y) * TILE_W / 2.0,
		(tile.x + tile.y) * TILE_H / 2.0
	)


func world_to_tile(world: Vector2) -> Vector2i:
	var local := world - origin
	var half_w := TILE_W / 2.0
	var half_h := TILE_H / 2.0
	var fx := (local.x / half_w + local.y / half_h) / 2.0
	var fy := (local.y / half_h - local.x / half_w) / 2.0
	return Vector2i(floori(fx), floori(fy))


# Center of a placed footprint, used to position the object node.
func footprint_world_center(tile: Vector2i, footprint: Vector2i, rotation: int = 0) -> Vector2:
	var size: Vector2i = grid.rotated_size(footprint, rotation)
	var center := Vector2(
		tile.x + (size.x - 1) / 2.0,
		tile.y + (size.y - 1) / 2.0
	)
	return tile_to_world(center)


# --- Tile state ---

func tile_state(tile: Vector2i) -> String:
	if not _in_bounds(tile):
		return "blocked"
	if grid and grid.is_tile_occupied(tile.x, tile.y):
		return "occupied"
	if blocked_tiles.has(tile):
		return "blocked"
	return "free"


func is_walkable(tile: Vector2i) -> bool:
	return tile_state(tile) == "free"


func _in_bounds(tile: Vector2i) -> bool:
	return tile.x >= 0 and tile.y >= 0 and tile.x < GridPlacementScript.GRID_SIZE and tile.y < GridPlacementScript.GRID_SIZE


# --- Placement helper for current objects ---

# Registers a node on the grid (or restores its persisted placement) and moves
# the node to the footprint center. Returns the instance id.
func place_node(node: Node2D, instance_id: String, tile: Vector2i, footprint: Vector2i, rotation: int = 0, definition_id: String = "") -> String:
	var existing: Dictionary = grid.get_placement(instance_id)
	if existing.is_empty():
		var new_id: String = grid.place(tile.x, tile.y, footprint, rotation, definition_id, instance_id)
		if new_id == "":
			push_warning("GridView: cannot place %s at %s (occupied or out of grid)" % [instance_id, tile])
			return ""
		existing = grid.get_placement(instance_id)

	var pos: Vector2i = existing["position"]
	var fp: Vector2i = existing["footprint"]
	var rot: int = int(existing["rotation"])
	node.position = footprint_world_center(pos, fp, rot)
	# Depth order: objects further down the grid draw in front.
	node.z_index = 10 + pos.x + pos.y
	queue_redraw()
	return instance_id


# --- Rendering ---

func _draw() -> void:
	if grid == null:
		return
	var order: Array = _tile_order()
	for tile in order:
		_draw_tile(tile, tile_state(tile))
	_draw_preview()
	if _in_bounds(selected_tile):
		_draw_selection(selected_tile)


func _tile_order() -> Array:
	var tiles: Array = []
	for sum in range(GridPlacementScript.GRID_SIZE * 2 - 1):
		for x in range(GridPlacementScript.GRID_SIZE):
			var y := sum - x
			if y >= 0 and y < GridPlacementScript.GRID_SIZE:
				tiles.append(Vector2i(x, y))
	return tiles


func _draw_tile(tile: Vector2i, state: String) -> void:
	var c := tile_to_world(tile)
	var points := PackedVector2Array([
		c + Vector2(0, -TILE_H / 2.0),
		c + Vector2(TILE_W / 2.0, 0),
		c + Vector2(0, TILE_H / 2.0),
		c + Vector2(-TILE_W / 2.0, 0),
	])
	var color := COLOR_FREE
	match state:
		"occupied":
			color = COLOR_OCCUPIED
		"blocked":
			color = COLOR_BLOCKED
	draw_colored_polygon(points, color)
	draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[3], points[0]]), COLOR_GRID, 1.0)


func _draw_preview() -> void:
	if preview_tiles.is_empty():
		return
	for tile in preview_tiles:
		var c := tile_to_world(tile)
		var points := PackedVector2Array([
			c + Vector2(0, -TILE_H / 2.0),
			c + Vector2(TILE_W / 2.0, 0),
			c + Vector2(0, TILE_H / 2.0),
			c + Vector2(-TILE_W / 2.0, 0),
		])
		var color := Color(0.25, 0.78, 0.42, 0.55) if preview_valid else Color(0.88, 0.18, 0.16, 0.62)
		draw_colored_polygon(points, color)
		points.append(points[0])
		draw_polyline(points, Color(1, 1, 1, 0.75), 2.0)


func _draw_selection(tile: Vector2i) -> void:
	var c := tile_to_world(tile)
	var points := PackedVector2Array([
		c + Vector2(0, -TILE_H / 2.0),
		c + Vector2(TILE_W / 2.0, 0),
		c + Vector2(0, TILE_H / 2.0),
		c + Vector2(-TILE_W / 2.0, 0),
		c + Vector2(0, -TILE_H / 2.0),
	])
	draw_polyline(points, COLOR_SELECTED, 3.0)
	var label := "(%d,%d) %s" % [tile.x, tile.y, tile_state(tile)]
	draw_string(ThemeDB.fallback_font, c + Vector2(-60, TILE_H + 6), label,
		HORIZONTAL_ALIGNMENT_CENTER, 120, 14, Color(0.2, 0.15, 0.1, 0.95))


# --- Input ---

func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	var world_pos := Vector2.ZERO
	var pressed := false
	if event is InputEventScreenTouch and event.pressed:
		world_pos = get_canvas_transform().affine_inverse() * event.position
		pressed = true
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		world_pos = get_canvas_transform().affine_inverse() * event.position
		pressed = true
	if not pressed:
		return
	var tile := world_to_tile(world_pos)
	if tile == selected_tile:
		selected_tile = Vector2i(-1, -1)
		tile_deselected.emit()
	else:
		selected_tile = tile
		tile_selected.emit(tile)
	queue_redraw()
	get_viewport().set_input_as_handled()
