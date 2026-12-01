extends Node
# ProductionSync — offline production persistence and reconciliation.
#
# Each station stores its pending queue and the in-flight operation in
# GameState.stations[station_id], which is saved to disk by SaveManager:
#   { "level": int, "queue": [product_id], "current": {
#       "product_id", "op_id", "started_unix", "started_mono", "session", "level" } }
#
# Elapsed time uses the monotonic clock while the app is open and the wall
# clock after a restart, capped by OfflineRules.MAX_OFFLINE_SECONDS. Rewards
# are only granted by the server in REMOTE mode; the labelled local mock is
# allowed in editor/debug builds only. A release build without a server keeps
# the operation pending and grants nothing.

const OfflineRulesScript = preload("res://scripts/server/OfflineRules.gd")

var _session_id: int = 0
var _seq: int = 0
var _fake_transport: Object = null
var _last_anomalies: Array = []


func _ready() -> void:
	_session_id = randi()
	_seq = 0


func set_fake_transport(transport: Object) -> void:
	_fake_transport = transport


func clear_fake_transport() -> void:
	_fake_transport = null


func is_remote() -> bool:
	return _fake_transport != null or ServerValidation.is_remote()


func reset_for_tests() -> void:
	_session_id = randi()
	_seq = 0
	_fake_transport = null
	_last_anomalies.clear()


func current_session_id() -> int:
	return _session_id


func new_op_id(kind: String, owner: String = "") -> String:
	_seq += 1
	var who := owner if owner != "" else (GameState.player_id if GameState.player_id != "" else "local")
	return OfflineRulesScript.unique_op_id(kind, who, _seq, randi())


# --- persisted station state --------------------------------------------

func _station(station_id: String, level: int = 1) -> Dictionary:
	if not GameState.stations.has(station_id):
		GameState.stations[station_id] = {"level": level, "queue": []}
	var st: Dictionary = GameState.stations[station_id]
	if typeof(st.get("queue")) != TYPE_ARRAY:
		st["queue"] = []
	if not st.has("level"):
		st["level"] = level
	GameState.stations[station_id] = st
	return st


func save_queue(station_id: String, queue: Array, level: int = 1) -> void:
	var st := _station(station_id, level)
	st["queue"] = queue.duplicate()
	GameState.stations[station_id] = st
	GameState._mark_dirty()


func begin(station_id: String, level: int, product_id: String, op_id: String) -> Dictionary:
	var st := _station(station_id, level)
	var current := {
		"product_id": product_id,
		"op_id": op_id,
		"started_unix": Time.get_unix_time_from_system(),
		"started_mono": Time.get_ticks_msec(),
		"session": _session_id,
		"level": level,
	}
	st["current"] = current
	GameState.stations[station_id] = st
	GameState._mark_dirty()
	return current


func clear_current(station_id: String, queue: Array, level: int = 1) -> void:
	var st := _station(station_id, level)
	st.erase("current")
	st["queue"] = queue.duplicate()
	GameState.stations[station_id] = st
	GameState._mark_dirty()


func current(station_id: String) -> Dictionary:
	var st: Dictionary = GameState.stations.get(station_id, {})
	var cur = st.get("current")
	return cur if typeof(cur) == TYPE_DICTIONARY else {}


func pending_ops() -> Array:
	var out: Array = []
	for station_id in GameState.stations.keys():
		var cur: Dictionary = current(str(station_id))
		if not cur.is_empty() and str(cur.get("op_id", "")) != "":
			var entry: Dictionary = cur.duplicate(true)
			entry["station_id"] = str(station_id)
			out.append(entry)
	return out


func pending_count() -> int:
	return pending_ops().size()


# --- resume --------------------------------------------------------------

# Returns { has_current, product_id, op_id, level, queue, elapsed, anomaly,
#           capped, ready } without changing state.
func resume(station_id: String) -> Dictionary:
	var st: Dictionary = GameState.stations.get(station_id, {})
	var cur: Dictionary = current(station_id)
	var queue: Array = st.get("queue", [])
	if cur.is_empty():
		return {"has_current": false, "queue": queue.duplicate()}
	var same_session := int(cur.get("session", -1)) == _session_id
	var mono_delta := -1.0
	if same_session:
		mono_delta = float(Time.get_ticks_msec() - int(cur.get("started_mono", 0)))
	var rec := OfflineRulesScript.reconcile_elapsed(
		Time.get_unix_time_from_system(),
		float(cur.get("started_unix", 0)),
		mono_delta,
		same_session)
	var level := maxi(int(cur.get("level", 1)), 1)
	var product_id := str(cur.get("product_id", ""))
	var needed := Economy.production_time(product_id, level)
	if rec["anomaly"] != "":
		_last_anomalies.append({"station_id": station_id, "anomaly": rec["anomaly"], "op_id": str(cur.get("op_id", ""))})
	return {
		"has_current": true,
		"product_id": product_id,
		"op_id": str(cur.get("op_id", "")),
		"level": level,
		"queue": queue.duplicate(),
		"elapsed": float(rec["elapsed"]),
		"needed": needed,
		"anomaly": rec["anomaly"],
		"capped": bool(rec["capped"]),
		"ready": float(rec["elapsed"]) >= needed,
	}


func anomalies() -> Array:
	return _last_anomalies.duplicate(true)


func reset_anomalies() -> void:
	_last_anomalies.clear()


# --- claiming ------------------------------------------------------------

# Claim the in-flight operation after a restart. Grants nothing until the
# reward path confirms it. Returns { ok, granted, waiting, reason, duplicate }.
func claim_resumed(station_id: String) -> Dictionary:
	var info := resume(station_id)
	if not bool(info.get("has_current", false)):
		return {"ok": true, "granted": false, "waiting": false, "reason": "no_pending"}
	if not bool(info.get("ready", false)):
		return {"ok": true, "granted": false, "waiting": true,
			"reason": "waiting", "remaining": float(info["needed"]) - float(info["elapsed"])}

	var product_id := str(info["product_id"])
	var level := int(info["level"])
	var elapsed := float(info["elapsed"])
	var op_id := str(info["op_id"])
	var res: Dictionary
	if is_remote():
		res = await _claim_remote([{
			"op_id": op_id, "station_id": station_id,
			"product_id": product_id, "station_level": level,
		}])
	else:
		res = _claim_local(station_id, product_id, level, elapsed, op_id)

	if bool(res.get("ok", false)) and bool(res.get("granted", false)):
		var st: Dictionary = GameState.stations.get(station_id, {})
		var queue: Array = st.get("queue", [])
		clear_current(station_id, queue, level)
	return res


# Claim every pending operation, bounded by the offline limit. This is the
# reconnect path; the server keeps the authoritative result.
func claim_offline_all() -> Dictionary:
	var ops := pending_ops()
	if ops.is_empty():
		return {"ok": true, "applied": [], "rejected": [], "granted": 0}
	if ops.size() > OfflineRulesScript.MAX_OFFLINE_CLAIMS:
		ops = ops.slice(0, OfflineRulesScript.MAX_OFFLINE_CLAIMS)
	if is_remote():
		var res: Dictionary = await _claim_remote(ops)
		if bool(res.get("ok", false)):
			_clear_applied(res)
		return res
	return _claim_local_batch(ops)


# Reconnect flow: push every pending operation through the server, then let
# the caller apply the authoritative state. Never grants a local reward here.
func reconcile_after_reconnect() -> Dictionary:
	return await claim_offline_all()


func _claim_local_batch(ops: Array) -> Dictionary:
	var applied: Array = []
	var rejected: Array = []
	for op in ops:
		var station_id := str(op.get("station_id", ""))
		var info := resume(station_id)
		if not bool(info.get("has_current", false)):
			continue
		if not bool(info.get("ready", false)):
			continue
		var res := _claim_local(station_id, str(info["product_id"]),
			int(info["level"]), float(info["elapsed"]), str(info["op_id"]))
		if bool(res.get("ok", false)) and bool(res.get("granted", false)):
			var st: Dictionary = GameState.stations.get(station_id, {})
			clear_current(station_id, st.get("queue", []), int(info["level"]))
			applied.append(str(info["op_id"]))
		else:
			rejected.append({"op_id": str(info["op_id"]), "reason": str(res.get("reason", "unknown"))})
	return {"ok": true, "applied": applied, "rejected": rejected,
		"granted": applied.size(), "authoritative": false, "mode": "local_mock"}


func _claim_local(station_id: String, product_id: String, level: int,
		elapsed: float, op_id: String) -> Dictionary:
	if not ServerValidation.local_mock_allowed():
		# Release build without a validated server: keep it pending, grant nothing.
		return {"ok": false, "granted": false, "reason": "server_validation_required"}
	var res: Dictionary = ServerValidation.claim_production({
		"op_id": op_id,
		"product_id": product_id,
		"station_id": station_id,
		"station_level": level,
		"elapsed": OfflineRulesScript.clamp_elapsed(elapsed),
	})
	res["granted"] = bool(res.get("ok", false))
	return res


func _claim_remote(ops: Array) -> Dictionary:
	var payload: Array = []
	for op in ops:
		payload.append({
			"op_id": str(op.get("op_id", "")),
			"station_id": str(op.get("station_id", "")),
			"product_id": str(op.get("product_id", "")),
			"station_level": int(op.get("station_level", op.get("level", 1))),
		})
	var remote = await _transport_call("server_claim_offline", {"p_ops": payload})
	if typeof(remote) != TYPE_DICTIONARY:
		# Keep everything pending; never grant a local reward in release.
		return {"ok": false, "reason": "remote_unavailable", "granted": 0,
			"applied": [], "rejected": []}
	if bool(remote.get("ok", false)):
		_apply_authoritative(remote)
		return {
			"ok": true,
			"granted": int(remote.get("granted", (remote.get("applied", []) as Array).size())),
			"applied": remote.get("applied", []),
			"replayed": remote.get("replayed", []),
			"rejected": remote.get("rejected", []),
			"authoritative": true,
			"capped": remote.get("capped", 0),
		}
	return {
		"ok": false,
		"reason": str(remote.get("reason", "rejected")),
		"granted": 0,
		"applied": remote.get("applied", []),
		"rejected": remote.get("rejected", []),
	}


func _apply_authoritative(remote: Dictionary) -> void:
	var inventory = remote.get("inventory")
	if typeof(inventory) == TYPE_DICTIONARY:
		GameState.reconcile_inventory_absolute(inventory)
	var coins = remote.get("coins")
	var xp = remote.get("xp")
	if coins != null and xp != null:
		GameState.reconcile_server_economy(int(coins), int(xp))


func _clear_applied(res: Dictionary) -> void:
	var applied: Array = res.get("applied", [])
	for station_id in GameState.stations.keys():
		var cur: Dictionary = current(str(station_id))
		if cur.is_empty():
			continue
		if applied.has(str(cur.get("op_id", ""))):
			var st: Dictionary = GameState.stations[station_id]
			clear_current(str(station_id), st.get("queue", []), int(st.get("level", 1)))


func _transport_call(function_name: String, payload: Dictionary) -> Variant:
	if _fake_transport != null:
		return _fake_transport.call_rpc(function_name, payload)
	return await SupabaseClient.call_rpc(function_name, payload)
