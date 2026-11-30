extends GutTest

func test_main_scene_opens() -> void:
	var scn = load("res://scenes/Main.tscn")
	var inst = scn.instantiate()
	add_child_autofree(inst)
	await get_tree().process_frame
	assert_true(is_instance_valid(inst))
	assert_true(inst.is_inside_tree())

func test_customer_screentouch_serves() -> void:
	GameState.inventory = {"agua_coco": 1}
	GameState.coins = 0
	var c = load("res://scenes/customer/Customer.tscn").instantiate()
	add_child_autofree(c)
	c.setup("agua_coco", 30.0, 1.0)
	var ev := InputEventScreenTouch.new()
	ev.pressed = true
	ev.position = Vector2.ZERO
	c._on_input_event(null, ev, 0)
	await get_tree().process_frame
	assert_gt(GameState.coins, 0)
