extends Node2D

signal served(product_id: String)
signal left_angry

var wanted: String = ""
var patience: float = 30.0
var pay_mult: float = 1.0

func setup(product_id: String, patience_base: float, pay_mult_base: float) -> void:
	wanted = product_id
	patience = patience_base
	pay_mult = pay_mult_base

func _process(delta: float) -> void:
	patience -= delta * Content.balance.get("patience_decay",1.0)
	if patience <= 0:
		left_angry.emit()
		queue_free()

func try_serve() -> bool:
	if GameState.inventory.get(wanted,0) > 0:
		GameState.inventory[wanted] -= 1
		var price := int(Economy.sell_price(wanted) * pay_mult)
		GameState.add_coins(price)
		GameState.add_xp(Economy.xp_reward(wanted))
		served.emit(wanted)
		queue_free()
		return true
	return false
