extends GutTest

const StationScript = preload("res://scripts/production/Station.gd")

func test_production_time_then_inventory() -> void:
	GameState.inventory = {}
	var st = StationScript.new()
	st.station_id = "balcao"
	st.level = 1
	st.enqueue("agua_coco")
	# advance time
	var total := Economy.production_time("agua_coco", 1)
	var steps := 20
	for i in range(steps):
		st._process(total / steps + 0.01)
	assert_gt(GameState.inventory.get("agua_coco", 0), 0, "produto deve entrar no inventario apos tempo")

func test_customer_serve_pays() -> void:
	GameState.inventory = {"agua_coco": 1}
	GameState.coins = 0
	GameState.xp = 0
	var c = load("res://scenes/customer/Customer.tscn").instantiate()
	add_child_autofree(c)
	c.setup("agua_coco", 30.0, 1.0)
	var ok: bool = await c.try_serve()
	assert_true(ok)
	assert_eq(GameState.coins, Economy.sell_price("agua_coco"))
	assert_eq(GameState.xp, Economy.xp_reward("agua_coco"))
	assert_eq(GameState.inventory["agua_coco"], 0)

func test_customer_no_patience_no_pay() -> void:
	GameState.inventory = {"agua_coco": 1}
	GameState.coins = 0
	var c = load("res://scenes/customer/Customer.tscn").instantiate()
	add_child_autofree(c)
	c.setup("agua_coco", 0.01, 1.0)
	# deplete patience
	c._process(1.0)
	# after leaving, coins unchanged
	assert_eq(GameState.coins, 0)

func test_save_restore() -> void:
	GameState.coins = 42
	GameState.xp = 7
	var d := GameState.get_state_dict()
	GameState.coins = 0
	GameState.apply_state(d)
	assert_eq(GameState.coins, 42)
	assert_eq(GameState.xp, 7)