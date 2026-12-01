extends SceneTree
# P4a — captures the avatar in the HUD and the Profile header at 1080x1920.

const OUT_DIR := "/home/dev/OpenBot/Shared/avatar_p4a"


func _initialize() -> void:
	call_deferred("_capture")


func _capture() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	DisplayServer.window_set_size(Vector2i(1080, 1920))
	root.size = Vector2i(1080, 1920)
	await process_frame
	await process_frame
	var gs = root.get_node("GameState")
	gs.avatar_variant = "tourist"
	gs.avatar_state = "happy"
	var main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	var hud_path := "%s/avatar_hud_1080x1920.png" % OUT_DIR
	img.save_png(hud_path)
	print("SAVED ", hud_path, " size=", img.get_size())

	main._open_dialog("Profile")
	await process_frame
	await process_frame
	img = root.get_texture().get_image()
	var profile_path := "%s/avatar_profile_1080x1920.png" % OUT_DIR
	img.save_png(profile_path)
	print("SAVED ", profile_path, " size=", img.get_size())
	main.queue_free()
	await process_frame
	quit()
