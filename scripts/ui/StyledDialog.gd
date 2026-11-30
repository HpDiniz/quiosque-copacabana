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
		ap.play("slide_in")
