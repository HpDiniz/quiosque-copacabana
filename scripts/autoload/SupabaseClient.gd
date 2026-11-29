extends Node

enum Mode { LOCAL, REMOTE }
var mode: Mode = Mode.LOCAL

const SUPABASE_URL := "https://YOUR_PROJECT.supabase.co"
const SUPABASE_ANON := "YOUR_ANON_KEY"

var _http: HTTPRequest

func _ready() -> void:
	_http = HTTPRequest.new()
	add_child(_http)

func _headers() -> PackedStringArray:
	return PackedStringArray([
		"apikey: " + SUPABASE_ANON,
		"Authorization: Bearer " + SUPABASE_ANON,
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
