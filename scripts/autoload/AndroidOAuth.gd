extends Node

signal oauth_callback(access_token: String, refresh_token: String)

var _plugin = null

func _ready() -> void:
	if Engine.has_singleton("GodotAndroidOAuth"):
		_plugin = Engine.get_singleton("GodotAndroidOAuth")
		_plugin.oauth_callback.connect(_on_oauth_callback)

func _on_oauth_callback(at: String, rt: String) -> void:
	if at != "":
		SupabaseClient.set_session(at, rt)
		print("OAuth session set via Android plugin")
	oauth_callback.emit(at, rt)
