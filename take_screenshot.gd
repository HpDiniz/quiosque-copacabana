@tool
extends SceneTree

func _initialize() -> void:
	DisplayServer.window_set_size(Vector2i(1080, 1920))
	await process_frame
	var main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	for i in range(6):
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := "res://screenshot_vendavel.png"
	var err := image.save_png(path)
	print("screenshot ", path, " err=", err, " size=", image.get_size())
	quit(0)
