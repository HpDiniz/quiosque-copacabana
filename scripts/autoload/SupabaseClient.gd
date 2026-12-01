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

func is_configured() -> bool:
	return not SUPABASE_URL.contains("YOUR_PROJECT") \
		and not SUPABASE_ANON.contains("YOUR_ANON") \
		and SUPABASE_URL.begins_with("https://")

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


# --- authoritative RPCs -------------------------------------------------
# Payload keys match supabase_migration_v3.sql. Only callable with a real
# configured project and a signed-in session; otherwise the caller stays in
# ServerValidation.LOCAL_MOCK and the result is not authoritative.

func call_rpc(function_name: String, payload: Dictionary) -> Variant:
	if not is_configured() or access_token == "":
		return null
	var url := SUPABASE_URL + "/rest/v1/rpc/" + function_name
	var err := _http.request(url, _headers(), HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		return null
	var res = await _http.request_completed
	if res[0] != 0 or res[1] < 200 or res[1] >= 300:
		return null
	return JSON.parse_string(res[3].get_string_from_utf8())

func validate_sale_rpc(req: Dictionary) -> Variant:
	return await call_rpc("server_submit_sale", {
		"p_op_id": str(req.get("op_id", "")),
		"p_product_id": str(req.get("product_id", "")),
		"p_customer_mult": float(req.get("customer_mult", 0.0)),
		"p_claimed_price": int(req.get("claimed_price", -1)),
		"p_claimed_xp": int(req.get("claimed_xp", -1)),
	})

func start_production_rpc(op_id: String, station_id: String, product_id: String) -> Variant:
	return await call_rpc("server_start_production", {
		"p_op_id": op_id,
		"p_station_id": station_id,
		"p_product_id": product_id,
	})

func claim_production_rpc(op_id: String) -> Variant:
	return await call_rpc("server_claim_production", {"p_op_id": op_id})

func upgrade_station_rpc(station_id: String, claimed_cost: int, op_id: String) -> Variant:
	return await call_rpc("server_upgrade_station", {
		"p_op_id": op_id,
		"p_station_id": station_id,
		"p_claimed_cost": claimed_cost,
	})

func submit_score_rpc(score: int, play_seconds: float = 0.0) -> Variant:
	return await call_rpc("server_submit_score", {
		"p_score": score,
		"p_play_seconds": play_seconds,
	})

func record_help_rpc(op_id: String, host_id: String, action_type: String) -> Variant:
	return await call_rpc("server_record_help", {
		"p_op_id": op_id,
		"p_host_id": host_id,
		"p_action_type": action_type,
	})

func start_visit_rpc(op_id: String, host_id: String) -> Variant:
	return await call_rpc("server_start_visit", {
		"p_op_id": op_id,
		"p_host_id": host_id,
	})

func end_visit_rpc(op_id: String, visit_id: String) -> Variant:
	return await call_rpc("server_end_visit", {"p_op_id": op_id, "p_visit_id": visit_id})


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

func help_friend(_host_id: String, _action_type: String) -> Dictionary:
	return {"allowed": true, "cooldown_remaining_sec": 0, "effect": {}}

func purchase_expansion_rpc(op_id: String, expansion_id: String, claimed_cost: int) -> Variant:
	return await call_rpc("server_purchase_expansion", {
		"p_op_id": op_id, "p_expansion_id": expansion_id, "p_claimed_cost": claimed_cost})


func claim_offline_rpc(ops: Array) -> Variant:
	return await call_rpc("server_claim_offline", {"p_ops": ops})


func fetch_ranking(limit: int, offset: int) -> Array:
	var res = await call_rpc("server_fetch_ranking", {"p_limit": limit, "p_offset": offset})
	if typeof(res) == TYPE_ARRAY:
		return res
	if typeof(res) == TYPE_DICTIONARY and typeof(res.get("rows")) == TYPE_ARRAY:
		return res["rows"]
	return []

func fetch_my_rank() -> Dictionary:
	var res = await call_rpc("server_my_rank", {})
	if typeof(res) == TYPE_DICTIONARY:
		return res
	return {"rank": 0, "score": 0}
