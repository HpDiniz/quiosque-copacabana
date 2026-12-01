extends SceneTree
# Captures the main scene at 1080x1920 and a different proportion for QA/art review.

const OUT_DIR := "/home/dev/OpenBot/Shared/camera_p3"
const SIZES := [Vector2i(1080, 1920), Vector2i(1080, 1440)]


func _initialize() -> void:
	call_deferred("_capture_all")


func _capture_all() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	for size in SIZES:
		DisplayServer.window_set_size(size)
		root.size = size
		await process_frame
		await process_frame
		var main = load("res://scenes/Main.tscn").instantiate()
		root.add_child(main)
		await process_frame
		await process_frame
		for i in range(3):
			main._spawn_customer()
		await process_frame
		for i in range(main.customers.size()):
			main.customers[i].position = Vector2(300 + i * 200, 1200)
		await process_frame
		await process_frame
		var img := root.get_texture().get_image()
		var path := "%s/camera_%dx%d.png" % [OUT_DIR, size.x, size.y]
		img.save_png(path)
		print("SAVED ", path, " size=", img.get_size())
		main.queue_free()
		await process_frame
	quit()
