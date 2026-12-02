extends GutTest
# P1 — GridView render/hit-test + current kiosk objects registered on the grid.

const GridPlacementScript = preload("res://scripts/system/GridPlacement.gd")
const GridViewScript = preload("res://scripts/system/GridView.gd")
const CameraController = preload("res://scripts/visual/CameraController.gd")

var grid
var view
var _snapshot: Dictionary


func before_each() -> void:
	_snapshot = GameState.get_state_dict().duplicate(true)
	grid = GridPlacementScript.new()
	view = GridViewScript.new()
	view.setup(Vector2(540, 450), grid)
	add_child_autofree(view)
	await get_tree().process_frame


func after_each() -> void:
	GameState.apply_state(_snapshot)


func test_tile_and_world_coordinates_round_trip() -> void:
	assert_eq(view.tile_to_world(Vector2(0, 0)), Vector2(540, 450))
	assert_eq(view.tile_to_world(Vector2(1, 0)), Vector2(588, 474))
	assert_eq(view.tile_to_world(Vector2(0, 1)), Vector2(492, 474))
	for x in range(GridPlacementScript.GRID_SIZE):
		for y in range(GridPlacementScript.GRID_SIZE):
			assert_eq(view.world_to_tile(view.tile_to_world(Vector2(x, y))), Vector2i(x, y))


func test_tile_states_free_occupied_blocked() -> void:
	assert_eq(view.tile_state(Vector2i(0, 0)), "free")
	view.set_blocked(Vector2i(1, 1))
	assert_eq(view.tile_state(Vector2i(1, 1)), "blocked")
	assert_false(view.is_walkable(Vector2i(1, 1)))
	grid.place(2, 2, Vector2i(1, 1))
	assert_eq(view.tile_state(Vector2i(2, 2)), "occupied")
	assert_false(view.is_walkable(Vector2i(2, 2)))
	assert_true(view.is_walkable(Vector2i(0, 0)))
	# Outside the 10x10 is blocked, never free.
	assert_eq(view.tile_state(Vector2i(-1, 0)), "blocked")
	assert_eq(view.tile_state(Vector2i(10, 0)), "blocked")


func test_place_node_registers_and_centers_multi_tile_object() -> void:
	var node := Node2D.new()
	add_child_autofree(node)
	var id: String = view.place_node(node, "quiosque_test", Vector2i(4, 4), Vector2i(2, 2), 0, "quiosque")
	assert_eq(id, "quiosque_test")
	assert_eq(grid.get_placement_count(), 1)
	assert_eq(node.position, view.tile_to_world(Vector2(4.5, 4.5)))
	assert_eq(grid.get_placement("quiosque_test").footprint, Vector2i(2, 2))
	# Restoring the same instance keeps its persisted tile instead of duplicating.
	var again := Node2D.new()
	add_child_autofree(again)
	view.place_node(again, "quiosque_test", Vector2i(0, 0), Vector2i(2, 2), 0, "quiosque")
	assert_eq(grid.get_placement_count(), 1)
	assert_eq(again.position, node.position)


func test_place_node_rejects_overlap_without_moving_node() -> void:
	grid.place(0, 0, Vector2i(2, 2))
	var node := Node2D.new()
	node.position = Vector2(123, 456)
	add_child_autofree(node)
	var id: String = view.place_node(node, "blocked", Vector2i(1, 1), Vector2i(1, 1))
	assert_eq(id, "")
	assert_eq(node.position, Vector2(123, 456))
	assert_eq(grid.get_placement_count(), 1)


func test_touch_selects_and_deselects_tile() -> void:
	var tile := Vector2i(3, 2)
	var down := InputEventScreenTouch.new()
	down.pressed = true
	down.position = view.tile_to_world(tile)
	view._unhandled_input(down)
	assert_eq(view.selected_tile, tile)
	var up := InputEventScreenTouch.new()
	up.pressed = false
	up.position = down.position
	view._unhandled_input(up)
	assert_eq(view.selected_tile, tile, "soltar o dedo nao muda a selecao")
	# Tapping the same tile clears it.
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	tap.position = down.position
	view._unhandled_input(tap)
	assert_eq(view.selected_tile, Vector2i(-1, -1))


func test_main_registers_current_kiosk_and_three_stations() -> void:
	# Start from a fresh grid so the scene registers its default layout.
	GameState.grid.placements.clear()
	var main = load("res://scenes/Main.tscn").instantiate()
	add_child_autofree(main)
	await get_tree().process_frame
	await get_tree().process_frame

	assert_not_null(main.grid_view)
	assert_eq(GameState.grid.get_placement("quiosque").definition_id, "quiosque")
	assert_eq(GameState.grid.get_placement("quiosque").footprint, Vector2i(2, 2))
	for i in range(3):
		var sid := "cozinha%d" % (i + 1)
		assert_eq(GameState.grid.get_placement(sid).definition_id, "fogao")
		assert_eq(GameState.grid.get_placement(sid).footprint, Vector2i(1, 1))
		# Existing production logic is preserved on every station.
		assert_not_null(main.stations_nodes[i].get_node_or_null("StationLogic"))
	# No two registered objects share a tile.
	var occupied: Dictionary = {}
	for id in GameState.grid.placements:
		var data: Dictionary = GameState.grid.get_placement(id)
		var size: Vector2i = GameState.grid.rotated_size(data.footprint, data.rotation)
		for dx in range(size.x):
			for dy in range(size.y):
				var key := "%d,%d" % [data.position.x + dx, data.position.y + dy]
				assert_false(occupied.has(key), "tile %s duplicado" % key)
				occupied[key] = true
	# The object nodes sit on the grid, not on hardcoded screen positions.
	assert_eq(main.kiosk_ref.position, main.grid_view.tile_to_world(Vector2(4.5, 2.5)))
	assert_false(main.grid_view.is_walkable(Vector2i(4, 9)), "entrada reservada bloqueada")


func test_camera_zoom_is_clamped_and_pan_is_bounded() -> void:
	var cam = CameraController.new()
	add_child_autofree(cam)
	await get_tree().process_frame
	assert_eq(cam.zoom, Vector2.ONE)
	cam.set_zoom_level(0.25)
	assert_eq(cam.zoom, Vector2(cam.min_zoom, cam.min_zoom))
	cam.set_zoom_level(10.0)
	assert_eq(cam.zoom, Vector2(cam.max_zoom, cam.max_zoom))
	cam.position = Vector2(540, 960)
	cam.pan_by(Vector2(100000, 100000))
	assert_true(cam.position.x <= cam.world_size.x)
	assert_true(cam.position.y <= cam.world_size.y)
	cam.pan_by(Vector2(-100000, -100000))
	assert_true(cam.position.x >= 0.0)
	assert_true(cam.position.y >= 0.0)
