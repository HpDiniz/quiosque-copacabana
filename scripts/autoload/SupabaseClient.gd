extends Node

enum Mode { LOCAL, REMOTE }
const SUPABASE_URL := "https://YOUR_PROJECT.supabase.co"
const SUPABASE_ANON := "YOUR_ANON_KEY"

var mode: Mode = Mode.LOCAL
var access_token: String = ""
var refresh_token: String = ""
var _http: HTTPRequest

func _ready() -> void:
	_http = HTTPRequest.new()
	add_child(_http)
	_load_tokens()

func _load_tokens() -> void:
	var path := "user://supabase_tokens.json"
	if not FileAccess.file_exists(path): return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null: return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) == TYPE_DICTIONARY:
		access_token = parsed.get("access_token","")
		refresh_token = parsed.get("refresh_token","")
		if access_token != "":
			mode = Mode.REMOTE

func _save_tokens() -> void:
	var f := FileAccess.open("user://supabase_tokens.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"access_token":access_token,"refresh_token":refresh_token}))
		f.close()

func sign_in_google() -> String:
	# returns OAuth URL to open in browser; callback handling requires Android deep-link (not implemented)
	var redirect := "com.openbot.quiosque://auth-callback"
	return SUPABASE_URL + "/auth/v1/authorize?provider=google&redirect_to=" + redirect

func set_session(at: String, rt: String) -> void:
	access_token = at
	refresh_token = rt
	mode = Mode.REMOTE if at != "" else Mode.LOCAL
	_save_tokens()

func _headers() -> PackedStringArray:
	var bearer: String = SUPABASE_ANON
	if access_token != "":
		bearer = access_token
	return PackedStringArray([
		"apikey: " + SUPABASE_ANON,
		"Authorization: Bearer " + bearer,
		"Content-Type: application/json",
		"Prefer: resolution=merge-duplicates,return=representation",
	])

func fetch_state() -> Variant:
	if mode == Mode.LOCAL:
		return null
	var url := SUPABASE_URL + "/rest/v1/saves?select=state,last_save_ts&limit=1"
	var err := _http.request(url, _headers(), HTTPClient.METHOD_GET)
	if err != OK: return null
	var res = await _http.request_completed
	if res[0] != 0 or res[1] < 200 or res[1] >= 300: return null
	var parsed = JSON.parse_string(res[3].get_string_from_utf8())
	if typeof(parsed) == TYPE_ARRAY and parsed.size() > 0:
		var row = parsed[0]
		if typeof(row) == TYPE_DICTIONARY and row.has("state"):
			var s = row["state"]
			if typeof(s) == TYPE_DICTIONARY:
				s["last_save_ts"] = row.get("last_save_ts", 0)
				return s
	return null

func sync_state(d: Dictionary) -> void:
	if mode == Mode.LOCAL:
		return
	var url := SUPABASE_URL + "/rest/v1/saves?on_conflict=user_id"
	var body := JSON.stringify({"user_id": d.get("player_id",""), "state": d, "last_save_ts": d.get("last_save_ts",0)})
	_http.request(url, _headers(), HTTPClient.METHOD_POST, body)

# Social stubs (remote not implemented; local mode returns empty)
func search_players(_q: String) -> Array:
	return []

func send_friend_request(_to_id: String) -> void:
	pass

func accept_friend_request(_req_id: String) -> void:
	pass

func reject_friend_request(_req_id: String) -> void:
	pass

func remove_friend(_friend_id: String) -> void:
	pass

func list_friends() -> Array:
	return []

func list_pending_requests(_incoming: bool) -> Array:
	return []

func start_visit(_host_id: String) -> String:
	return ""

func end_visit(_visit_id: String) -> void:
	pass

func fetch_visited_kiosk(_host_id: String) -> Dictionary:
	return {}

func help_friend(host_id: String, action_type: String) -> Dictionary:
	if mode == Mode.LOCAL:
		return {"allowed": true, "cooldown_remaining_sec": 0, "effect": {}}
	var url := SUPABASE_URL + "/functions/v1/help_friend"
	var body := JSON.stringify({"helper_id": GameState.player_id, "host_id": host_id, "action_type": action_type})
	var err := _http.request(url, _headers(), HTTPClient.METHOD_POST, body)
	if err != OK:
		return {"allowed": false, "cooldown_remaining_sec": 0, "effect": {}}
	var res = await _http.request_completed
	if res[0] != 0 or res[1] < 200 or res[1] >= 300:
		return {"allowed": false, "cooldown_remaining_sec": 0, "effect": {}}
	var parsed = JSON.parse_string(res[3].get_string_from_utf8())
	if typeof(parsed) == TYPE_DICTIONARY:
		return parsed
	return {"allowed": false, "cooldown_remaining_sec": 0, "effect": {}}

func fetch_ranking(_limit: int, _offset: int) -> Array:
	return []

func fetch_my_rank() -> Dictionary:
	return {"rank": 0, "score": 0}
