# GridPlacement: pure model for the isometric 10x10 grid.
# RefCounted (not Node2D) so the model is testable and independent from the view.
# The instance_id is stable and separate from the definition_id.
# Footprints are multi-tile and rotation is real (0/90/180/270).
# Out-of-grid positions (including negative coordinates) are always invalid.
# Persistence flows through GameState.get_state_dict()/apply_state().

extends RefCounted

const GRID_SIZE := 10
const TILE_W := 96
const TILE_H := 48

# instance_id -> {
#   "position": Vector2i,
#   "rotation": int (0/90/180/270),
#   "footprint": Vector2i (width_tiles, height_tiles, unrotated),
#   "definition_id": String,
# }
var placements: Dictionary = {}

var _next_instance_seq: int = 0


func _init() -> void:
	pass


# --- Instance ids ---

func generate_instance_id() -> String:
	_next_instance_seq += 1
	return "pl_%d_%d" % [Time.get_ticks_usec(), _next_instance_seq]


# --- Geometry / projection ---

# Exact tile -> screen conversion for the 96x48 diamond.
func to_screen(tile: Vector2) -> Vector2:
	return Vector2(
		(tile.x - tile.y) * TILE_W / 2.0,
		(tile.x + tile.y) * TILE_H / 2.0
	)


# Exact screen -> tile conversion (inverse of to_screen). Returns fractional tiles.
func from_screen(screen: Vector2) -> Vector2:
	var half_w := TILE_W / 2.0
	var half_h := TILE_H / 2.0
	return Vector2(
		(screen.x / half_w + screen.y / half_h) / 2.0,
		(screen.y / half_h - screen.x / half_w) / 2.0
	)


# Screen -> integer tile index (floor of the fractional position).
func tile_from_screen(screen: Vector2) -> Vector2i:
	var t := from_screen(screen)
	return Vector2i(floori(t.x), floori(t.y))


# Tiles are drawn back-to-front by x+y; ties break on x.
func render_order() -> Array:
	var ids: Array = placements.keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		var pa: Dictionary = placements[a]
		var pb: Dictionary = placements[b]
		var ka: int = int(pa["position"].x) + int(pa["position"].y)
		var kb: int = int(pb["position"].x) + int(pb["position"].y)
		if ka == kb:
			return int(pa["position"].x) < int(pb["position"].x)
		return ka < kb
	)
	return ids


# --- Validation ---

# Rotated footprint size. Only 0/90/180/270 are accepted.
func rotated_size(footprint: Vector2i, rotation: int) -> Vector2i:
	var rot := posmod(rotation, 360)
	if rot == 90 or rot == 270:
		return Vector2i(footprint.y, footprint.x)
	return footprint


func is_valid_rotation(rotation: int) -> bool:
	var rot := posmod(rotation, 360)
	return rot == 0 or rot == 90 or rot == 180 or rot == 270


func in_bounds(x: int, y: int, size: Vector2i) -> bool:
	if size.x <= 0 or size.y <= 0:
		return false
	if x < 0 or y < 0:
		return false
	return x + size.x - 1 < GRID_SIZE and y + size.y - 1 < GRID_SIZE


# True when the placement fits fully in the grid and does not overlap any
# other placement. `ignore_id` lets an existing instance be re-checked.
func can_place(x: int, y: int, footprint: Vector2i, rotation: int = 0, ignore_id: String = "") -> bool:
	if not is_valid_rotation(rotation):
		return false
	var size := rotated_size(footprint, rotation)
	if not in_bounds(x, y, size):
		return false

	for instance_id in placements:
		if instance_id == ignore_id:
			continue
		var other: Dictionary = placements[instance_id]
		var o_pos: Vector2i = other["position"]
		var o_size := rotated_size(other["footprint"], int(other["rotation"]))
		var overlaps := (
			x < o_pos.x + o_size.x and o_pos.x < x + size.x
			and y < o_pos.y + o_size.y and o_pos.y < y + size.y
		)
		if overlaps:
			return false
	return true


# --- Mutation ---

# Returns the new instance_id, or "" when the placement is invalid.
func place(x: int, y: int, footprint: Vector2i, rotation: int = 0, definition_id: String = "", instance_id: String = "") -> String:
	if not can_place(x, y, footprint, rotation):
		return ""
	var id := instance_id if instance_id != "" else generate_instance_id()
	if placements.has(id):
		return ""
	placements[id] = {
		"position": Vector2i(x, y),
		"rotation": posmod(rotation, 360),
		"footprint": footprint,
		"definition_id": definition_id,
	}
	return id


func release(instance_id: String) -> bool:
	if not placements.has(instance_id):
		return false
	placements.erase(instance_id)
	return true


func get_placement(instance_id: String) -> Dictionary:
	return placements.get(instance_id, {})


func get_placement_count() -> int:
	return placements.size()


# Tiles covered by every placement, keyed by "x,y" for quick lookups.
func get_occupied_tiles() -> Dictionary:
	var occupied: Dictionary = {}
	for instance_id in placements:
		var data: Dictionary = placements[instance_id]
		var pos: Vector2i = data["position"]
		var size := rotated_size(data["footprint"], int(data["rotation"]))
		for tx in range(pos.x, pos.x + size.x):
			for ty in range(pos.y, pos.y + size.y):
				occupied["%d,%d" % [tx, ty]] = true
	return occupied


func is_tile_occupied(x: int, y: int) -> bool:
	for instance_id in placements:
		var data: Dictionary = placements[instance_id]
		var pos: Vector2i = data["position"]
		var size := rotated_size(data["footprint"], int(data["rotation"]))
		if x >= pos.x and x < pos.x + size.x and y >= pos.y and y < pos.y + size.y:
			return true
	return false


# --- Persistence ---

# Serializable placements dict, short keys: pos, rot, fp, def.
func save_state() -> Dictionary:
	var out: Dictionary = {}
	for instance_id in placements:
		var data: Dictionary = placements[instance_id]
		var pos: Vector2i = data["position"]
		var fp: Vector2i = data["footprint"]
		out[instance_id] = {
			"pos": [pos.x, pos.y],
			"rot": int(data["rotation"]),
			"fp": [fp.x, fp.y],
			"def": String(data["definition_id"]),
		}
	return out


# Restores placements. Accepts either the inner placements dict or the whole
# state dict with a "placements" key. A missing key migrates to an empty grid.
func load_state(state: Dictionary) -> void:
	placements.clear()
	var source: Dictionary = state
	if state.has("placements"):
		if typeof(state["placements"]) != TYPE_DICTIONARY:
			return
		source = state["placements"]

	for instance_id in source:
		var raw = source[instance_id]
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var pos: Vector2i = _parse_pos(raw.get("pos"))
		var rot: int = int(raw.get("rot", 0))
		if not is_valid_rotation(rot):
			rot = 0
		var fp: Vector2i = _parse_footprint(raw.get("fp"))
		if not in_bounds(pos.x, pos.y, rotated_size(fp, rot)):
			continue
		placements[String(instance_id)] = {
			"position": pos,
			"rotation": posmod(rot, 360),
			"footprint": fp,
			"definition_id": String(raw.get("def", "")),
		}


func _parse_pos(value) -> Vector2i:
	if typeof(value) == TYPE_VECTOR2I:
		return value
	if typeof(value) == TYPE_VECTOR2:
		return Vector2i(int(value.x), int(value.y))
	if typeof(value) == TYPE_ARRAY and value.size() >= 2:
		return Vector2i(int(value[0]), int(value[1]))
	return Vector2i.ZERO


func _parse_footprint(value) -> Vector2i:
	if typeof(value) == TYPE_VECTOR2I:
		return value
	if typeof(value) == TYPE_VECTOR2:
		return Vector2i(int(value.x), int(value.y))
	if typeof(value) == TYPE_ARRAY and value.size() >= 2:
		return Vector2i(maxi(int(value[0]), 1), maxi(int(value[1]), 1))
	if typeof(value) == TYPE_STRING and not value.is_empty():
		var parts: Array = value.split("x")
		if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
			return Vector2i(maxi(int(parts[0]), 1), maxi(int(parts[1]), 1))
	return Vector2i(1, 1)
