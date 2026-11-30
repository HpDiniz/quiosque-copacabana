extends GutTest

const StationScript = preload("res://scripts/production/Station.gd")

func test_production_time_then_inventory() -> void:
	GameState.inventory = {}
	var st = StationScript.new()
	autofree(st)
	st.station_id = "balcao"
	st.level = 1
	assert_true(st.enqueue("agua_coco"))
	var total := Economy.production_time("agua_coco", 1)
	# metade do tempo: produto ainda nao pode existir
	st._process(total * 0.5)
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 0, "nao entrega antes da duracao")
	st._process(total * 0.4)
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 0, "nao entrega antes da duracao")
	# conclusao: exatamente 1 unidade
	st._process(total * 0.2 + 0.01)
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 1, "entrega exatamente 1 ao concluir")
	# processar de novo sem fila nao duplica
	st._process(1.0)
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 1, "sem fila nao duplica")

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
	GameState.inventory = {"agua_coco": 2, "pastel": 1}
	var d := GameState.get_state_dict()
	GameState.coins = 0
	GameState.xp = 0
	GameState.inventory = {}
	GameState.apply_state(d)
	assert_eq(GameState.coins, 42)
	assert_eq(GameState.xp, 7)
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 2, "inventario restaurado")
	assert_eq(int(GameState.inventory.get("pastel", 0)), 1, "inventario restaurado")
	assert_eq(GameState.inventory.size(), 2)

func test_serve_wrong_or_missing_product_does_not_pay() -> void:
	GameState.coins = 100
	GameState.xp = 0
	GameState.inventory = {"agua_coco": 1}
	var c = load("res://scenes/customer/Customer.tscn").instantiate()
	add_child_autofree(c)
	c.setup("pastel", 30.0, 1.0)
	var ok: bool = await c.try_serve()
	assert_false(ok, "produto errado nao atende")
	assert_eq(GameState.coins, 100, "produto errado nao paga")
	assert_eq(GameState.xp, 0, "produto errado nao da xp")
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 1, "estoque alheio intacto")
	assert_false(GameState.inventory.has("pastel"))

	var c2 = load("res://scenes/customer/Customer.tscn").instantiate()
	add_child_autofree(c2)
	c2.setup("agua_coco", 30.0, 1.0)
	GameState.inventory = {}
	var ok2: bool = await c2.try_serve()
	assert_false(ok2, "estoque vazio nao atende")
	assert_eq(GameState.coins, 100, "estoque vazio nao paga")
	assert_eq(GameState.xp, 0, "estoque vazio nao da xp")
	assert_true(GameState.inventory.is_empty(), "estoque vazio continua vazio")