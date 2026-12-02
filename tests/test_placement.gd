extends GutTest
# P1 — GridPlacement model: bounds, footprints, rotation, atomic collision,
# exact projection, and persistence/migration through GameState.

const GridPlacementScript = preload("res://scripts/system/GridPlacement.gd")

var grid
var _snapshot: Dictionary


func before_each() -> void:
	grid = GridPlacementScript.new()
	_snapshot = GameState.get_state_dict().duplicate(true)


func after_each() -> void:
	GameState.apply_state(_snapshot)


# --- Bounds ---

func test_negative_coordinates_are_always_invalid() -> void:
	assert_false(grid.can_place(-1, 0, Vector2i(1, 1)))
	assert_false(grid.can_place(0, -1, Vector2i(1, 1)))
	assert_false(grid.can_place(-1, -1, Vector2i(1, 1)))
	assert_eq(grid.place(-1, 0, Vector2i(1, 1)), "")


func test_out_of_grid_is_invalid() -> void:
	assert_true(grid.can_place(9, 9, Vector2i(1, 1)))
	assert_false(grid.can_place(10, 9, Vector2i(1, 1)))
	assert_false(grid.can_place(9, 10, Vector2i(1, 1)))
	assert_false(grid.can_place(10, 10, Vector2i(1, 1)))


func test_footprint_must_fit_fully() -> void:
	# 2x2 starting at 8 needs columns 8-9 and rows 8-9: fits.
	assert_true(grid.can_place(8, 8, Vector2i(2, 2)))
	# Starting at 9 would need column 10.
	assert_false(grid.can_place(9, 8, Vector2i(2, 2)))
	assert_false(grid.can_place(8, 9, Vector2i(2, 2)))


# --- Rotation ---

func test_rotation_swaps_footprint_dimensions() -> void:
	# 2x1 horizontal at the last column cannot fit; rotated 90 it is 1x2.
	assert_false(grid.can_place(9, 0, Vector2i(2, 1), 0))
	assert_true(grid.can_place(9, 0, Vector2i(2, 1), 90))
	# 2x1 horizontal at the last row fits; rotated it needs two rows.
	assert_true(grid.can_place(0, 9, Vector2i(2, 1), 0))
	assert_false(grid.can_place(0, 9, Vector2i(2, 1), 90))
	# 180 and 270 behave like 0 and 90.
	assert_false(grid.can_place(9, 0, Vector2i(2, 1), 180))
	assert_true(grid.can_place(9, 0, Vector2i(2, 1), 270))


func test_invalid_rotation_is_rejected() -> void:
	assert_false(grid.can_place(0, 0, Vector2i(1, 1), 45))
	assert_false(grid.can_place(0, 0, Vector2i(1, 1), 30))
	# Negative multiples of 90 normalize to their positive equivalent.
	assert_true(grid.can_place(0, 0, Vector2i(1, 1), -90))


# --- Atomic collision ---

func test_collision_is_atomic() -> void:
	var id: String = grid.place(0, 0, Vector2i(2, 2), 0, "quiosque")
	assert_ne(id, "")
	# Every covered tile is blocked.
	assert_false(grid.can_place(1, 1, Vector2i(1, 1)))
	assert_false(grid.can_place(0, 0, Vector2i(1, 1)))
	assert_false(grid.can_place(1, 0, Vector2i(1, 1)))
	# A 1x1 that only touches an edge is free.
	assert_true(grid.can_place(2, 0, Vector2i(1, 1)))
	assert_true(grid.can_place(0, 2, Vector2i(1, 1)))
	# An overlapping multi-tile placement is rejected as a whole.
	assert_false(grid.can_place(1, 1, Vector2i(2, 1)))
	assert_eq(grid.get_placement_count(), 1)


func test_release_frees_tiles() -> void:
	var id: String = grid.place(4, 4, Vector2i(2, 2))
	assert_false(grid.can_place(4, 4, Vector2i(1, 1)))
	assert_true(grid.release(id))
	assert_true(grid.can_place(4, 4, Vector2i(1, 1)))
	assert_false(grid.release(id))


func test_multiple_instances_same_definition() -> void:
	var a: String = grid.place(0, 0, Vector2i(1, 1), 0, "fogao")
	var b: String = grid.place(1, 0, Vector2i(1, 1), 0, "fogao")
	assert_ne(a, b)
	assert_eq(grid.get_placement_count(), 2)
	assert_eq(grid.get_placement(a).definition_id, "fogao")
	assert_eq(grid.get_placement(b).definition_id, "fogao")


func test_occupied_tiles_counts_every_footprint_tile() -> void:
	grid.place(0, 0, Vector2i(2, 2))
	var occupied: Dictionary = grid.get_occupied_tiles()
	assert_eq(occupied.size(), 4)
	assert_true(occupied.has("0,0"))
	assert_true(occupied.has("1,1"))
	assert_false(occupied.has("2,0"))


# --- Projection ---

func test_to_screen_is_exact_for_diamond() -> void:
	assert_eq(grid.to_screen(Vector2(0, 0)), Vector2(0, 0))
	assert_eq(grid.to_screen(Vector2(1, 0)), Vector2(48, 24))
	assert_eq(grid.to_screen(Vector2(0, 1)), Vector2(-48, 24))
	assert_eq(grid.to_screen(Vector2(1, 1)), Vector2(0, 48))


func test_from_screen_is_the_inverse() -> void:
	for x in range(GridPlacementScript.GRID_SIZE):
		for y in range(GridPlacementScript.GRID_SIZE):
			var tile := Vector2(x, y)
			var round_trip: Vector2 = grid.from_screen(grid.to_screen(tile))
			assert_almost_eq(round_trip.x, tile.x, 0.0001)
			assert_almost_eq(round_trip.y, tile.y, 0.0001)
			assert_eq(grid.tile_from_screen(grid.to_screen(tile)), Vector2i(x, y))


func test_render_order_is_back_to_front() -> void:
	grid.place(5, 0, Vector2i(1, 1))
	grid.place(0, 0, Vector2i(1, 1))
	grid.place(1, 1, Vector2i(1, 1))
	var order: Array = grid.render_order()
	var keys: Array = []
	for id in order:
		var p: Vector2i = grid.get_placement(id).position
		keys.append(p.x + p.y)
	assert_eq(keys, [0, 2, 5])


# --- Persistence ---

func test_save_state_uses_short_keys_and_round_trips() -> void:
	var id: String = grid.place(3, 4, Vector2i(2, 1), 90, "fogao")
	var saved: Dictionary = grid.save_state()
	assert_true(saved.has(id))
	assert_eq(saved[id]["pos"], [3, 4])
	assert_eq(saved[id]["rot"], 90)
	assert_eq(saved[id]["fp"], [2, 1])
	assert_eq(saved[id]["def"], "fogao")

	var restored = GridPlacementScript.new()
	restored.load_state(saved)
	assert_eq(restored.get_placement_count(), 1)
	assert_eq(restored.get_placement(id).position, Vector2i(3, 4))
	assert_eq(restored.get_placement(id).rotation, 90)
	assert_eq(restored.get_placement(id).footprint, Vector2i(2, 1))
	assert_eq(restored.get_placement(id).definition_id, "fogao")


func test_save_survives_json_round_trip() -> void:
	var id: String = grid.place(1, 2, Vector2i(1, 2), 180, "quiosque")
	var json: String = JSON.stringify(grid.save_state())
	var parsed = JSON.parse_string(json)
	var restored = GridPlacementScript.new()
	restored.load_state(parsed)
	var data: Dictionary = restored.get_placement(id)
	assert_eq(data.position, Vector2i(1, 2))
	assert_eq(data.rotation, 180)
	assert_eq(data.footprint, Vector2i(1, 2))


func test_old_save_without_placements_key_migrates_to_empty() -> void:
	var restored = GridPlacementScript.new()
	restored.load_state({})
	assert_eq(restored.get_placement_count(), 0)
	# The whole state dict without the key also migrates cleanly.
	restored.load_state({"coins": 10})
	assert_eq(restored.get_placement_count(), 0)


func test_invalid_saved_placement_is_dropped() -> void:
	var restored = GridPlacementScript.new()
	restored.load_state({
		"bad_negative": {"pos": [-1, 0], "rot": 0, "fp": [1, 1], "def": "x"},
		"bad_bounds": {"pos": [9, 9], "rot": 0, "fp": [2, 2], "def": "x"},
		"good": {"pos": [0, 0], "rot": 0, "fp": [1, 1], "def": "x"},
	})
	assert_eq(restored.get_placement_count(), 1)
	assert_true(restored.get_placement("good").position == Vector2i.ZERO)


# --- GameState integration ---

func test_gamestate_round_trip_keeps_placements_and_economy() -> void:
	GameState.coins = 777
	GameState.inventory = {"agua_coco": 3}
	GameState.expansions = ["salao"]
	var before := GameState.grid.get_placement_count()
	var id: String = GameState.grid.place(2, 3, Vector2i(1, 1), 0, "fogao")
	var saved := GameState.get_state_dict()
	assert_true(saved.has("placements"))
	assert_true(saved["placements"].has(id))

	GameState.coins = 0
	GameState.inventory = {}
	GameState.expansions = []
	GameState.apply_state(saved)

	assert_eq(GameState.coins, 777)
	assert_eq(GameState.inventory, {"agua_coco": 3})
	assert_eq(GameState.expansions, ["salao"])
	assert_eq(GameState.grid.get_placement_count(), before + 1)
	assert_eq(GameState.grid.get_placement(id).definition_id, "fogao")
	# The shared dictionary stays in sync with the model.
	assert_true(GameState.placements.has(id))


func test_gamestate_old_save_without_placements_keeps_economy() -> void:
	var legacy := GameState.get_state_dict().duplicate(true)
	legacy.erase("placements")
	legacy["coins"] = 42
	GameState.apply_state(legacy)
	assert_eq(GameState.coins, 42)
	assert_eq(GameState.grid.get_placement_count(), 0)
