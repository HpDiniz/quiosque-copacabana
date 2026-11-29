extends Node
# Isometric helper: world <-> screen conversion.

const TILE_W := 128
const TILE_H := 64

static func to_iso(v: Vector2) -> Vector2:
	return Vector2((v.x - v.y) * TILE_W / 2.0, (v.x + v.y) * TILE_H / 2.0)

static func from_iso(v: Vector2) -> Vector2:
	var x := (v.x / (TILE_W/2.0) + v.y / (TILE_H/2.0)) / 2.0
	var y := (v.y / (TILE_H/2.0) - v.x / (TILE_W/2.0)) / 2.0
	return Vector2(x, y)
