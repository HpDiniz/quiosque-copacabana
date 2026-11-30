extends RefCounted
# Product icon mapping over assets/sprites/products/food_tropical_32x32.png (5x6 grid of 32px).
# Placeholder art until the designer ships dedicated icons.

const SHEET := "res://assets/sprites/products/food_tropical_32x32.png"
const CELL := 32

static func region(product_id: String) -> Rect2:
	var cell := Vector2i(0, 0)
	match product_id:
		"agua_coco": cell = Vector2i(3, 4) # whole coconut
		"acai": cell = Vector2i(2, 0)      # purple fruit
		"pastel": cell = Vector2i(4, 2)    # pineapple
		"mate": cell = Vector2i(2, 3)      # coconut half
		"suco": cell = Vector2i(3, 3)      # watermelon
		_: cell = Vector2i(0, 0)
	return Rect2(cell.x * CELL, cell.y * CELL, CELL, CELL)

static func atlas_for(product_id: String) -> AtlasTexture:
	var sheet := load(SHEET) as Texture2D
	if sheet == null:
		return null
	var atlas := AtlasTexture.new()
	atlas.atlas = sheet
	atlas.region = region(product_id)
	return atlas
