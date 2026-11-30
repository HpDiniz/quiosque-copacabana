extends PopupPanel

func _ready() -> void:
	if has_node("AnimationPlayer"):
		var ap := $AnimationPlayer
		var anim := Animation.new()
		anim.length = 0.2
		var track := anim.add_track(Animation.TYPE_VALUE)
		anim.track_set_path(track, ".:position:y")
		anim.track_insert_key(track, 0.0, position.y + 40.0)
		anim.track_insert_key(track, 0.2, position.y)
		ap.add_animation("slide_in", anim)
		# fade in parallel
		var fade := Animation.new()
		fade.length = 0.2
		var ftrack := fade.add_track(Animation.TYPE_VALUE)
		fade.track_set_path(ftrack, ".:modulate:a")
		fade.track_insert_key(ftrack, 0.0, 0.0)
		fade.track_insert_key(ftrack, 0.2, 1.0)
		ap.add_animation("fade_in", fade)
		ap.play("slide_in")
		ap.play("fade_in")
