extends Node
# ServerValidation: authoritative gate for sales, production, scores and social
# actions. LOCAL_MOCK validates on this device and is clearly marked as not
# authoritative; REMOTE calls the Supabase functions and never falls back
# silently. No secret is stored here.

const ServerRulesScript = preload("res://scripts/server/ServerRules.gd")

enum Mode { LOCAL_MOCK, REMOTE }

var _ops: Dictionary = {}
var _rejections: Array = []
var _ranking: Array = []
var _scores: Dictionary = {}
var _active_visits: Dictionary = {}
var _help_last: Dictionary = {}
var _fake_transport: Object = null
var _session_started_msec: int = Time.get_ticks_msec()
const MAX_SESSION_SECONDS := 604800.0


func set_fake_transport(transport: Object) -> void:
	_fake_transport = transport


func clear_fake_transport() -> void:
	_fake_transport = null


func _transport_call(function_name: String, payload: Dictionary) -> Variant:
	if _fake_transport != null:
		return _fake_transport.call_rpc(function_name, payload)
	return await SupabaseClient.call_rpc(function_name, payload)


func server_elapsed_seconds() -> float:
	return minf(float(Time.get_ticks_msec() - _session_started_msec) / 1000.0, MAX_SESSION_SECONDS)


func current_mode() -> int:
	if (SupabaseClient != null
			and SupabaseClient.has_method("is_configured")
			and SupabaseClient.is_configured()
			and SupabaseClient.mode == SupabaseClient.Mode.REMOTE):
		return Mode.REMOTE
	return Mode.LOCAL_MOCK


func is_remote() -> bool:
	if _fake_transport != null:
		return true
	return current_mode() == Mode.REMOTE


func is_real_server_validated() -> bool:
	# Only a configured remote environment can make this true.
	return is_remote()


func local_mock_allowed() -> bool:
	# Development/editor builds may use the labelled local mock. A release
	# export without a configured server must not grant offline rewards.
	return OS.is_debug_build() or Engine.is_editor_hint() or OS.has_feature("editor")


func is_authoritative_result(result: Dictionary) -> bool:
	return bool(result.get("authoritative", false))


# --- sales ---------------------------------------------------------------

func submit_sale(req: Dictionary) -> Dictionary:
	return _submit_sale_local(req)


func submit_sale_remote(req: Dictionary) -> Dictionary:
	var remote = await _transport_call("server_submit_sale", {
		"p_op_id": str(req.get("op_id", "")),
		"p_product_id": str(req.get("product_id", "")),
		"p_customer_mult": float(req.get("customer_mult", 0.0)),
		"p_claimed_price": int(req.get("claimed_price", -1)),
		"p_claimed_xp": int(req.get("claimed_xp", -1)),
	})
	if typeof(remote) != TYPE_DICTIONARY:
		return _reject("sale", "remote_unavailable", str(req.get("op_id", "")))
	if bool(remote.get("ok", false)) and not bool(remote.get("duplicate", false)):
		GameState.remove_inventory(str(req.get("product_id", "")), 1)
		if remote.has("coins") and remote.has("xp"):
			GameState.reconcile_server_economy(int(remote["coins"]), int(remote["xp"]))
		else:
			GameState.add_coins(int(remote.get("coins_delta", 0)))
			GameState.add_xp(int(remote.get("xp_delta", 0)))
	return remote


func _submit_sale_local(req: Dictionary) -> Dictionary:
	var op := _op_key(str(req.get("op_id", "")))
	if op == "":
		return _reject("sale", "missing_op_id", "")
	if not local_mock_allowed():
		return _reject("sale", "server_validation_required", op)
	var cached = _ops.get(op)
	if cached != null:
		var dup: Dictionary = cached.duplicate(true)
		dup["duplicate"] = true
		return dup

	var product_id := str(req.get("product_id", ""))
	var quote: Dictionary = ServerRulesScript.sale_quote(product_id, float(req.get("customer_mult", -1.0)))
	if quote.is_empty():
		return _reject("sale", "unknown_product_or_multiplier", op)

	if int(req.get("claimed_price", -1)) != int(quote["price"]):
		return _reject("sale", "price_mismatch", op)
	if int(req.get("claimed_xp", -1)) != int(quote["xp"]):
		return _reject("sale", "xp_mismatch", op)

	var product: Dictionary = ServerRulesScript.product(product_id)
	if GameState.level < int(product.get("unlock_level", 1)):
		return _reject("sale", "level_too_low", op)
	if not GameState.unlocked_products.has(product_id):
		return _reject("sale", "product_locked", op)

	var balance_before := int(req.get("wallet_before", GameState.coins))
	if balance_before != GameState.coins:
		return _reject("sale", "balance_stale", op)
	if not GameState.remove_inventory(product_id, 1):
		return _reject("sale", "no_inventory", op)

	GameState.add_coins(int(quote["price"]))
	GameState.add_xp(int(quote["xp"]))
	var result := {
		"ok": true,
		"duplicate": false,
		"coins_delta": int(quote["price"]),
		"xp_delta": int(quote["xp"]),
		"authoritative": false,
		"mode": "local_mock",
	}
	_ops[op] = result.duplicate(true)
	return result


# --- production ----------------------------------------------------------

func claim_production(req: Dictionary) -> Dictionary:
	return _claim_production_local(req)


func claim_production_remote(req: Dictionary) -> Dictionary:
	var remote = await _transport_call("server_claim_production", {"p_op_id": str(req.get("op_id", ""))})
	if typeof(remote) != TYPE_DICTIONARY:
		return _reject("production", "remote_unavailable", str(req.get("op_id", "")))
	if bool(remote.get("ok", false)) and not bool(remote.get("duplicate", false)):
		GameState.add_inventory(str(req.get("product_id", "")), 1)
	return remote


func start_production_remote(station_id: String, product_id: String, op_id: String) -> Dictionary:
	var remote = await _transport_call("server_start_production", {
		"p_op_id": op_id,
		"p_station_id": station_id,
		"p_product_id": product_id,
	})
	if typeof(remote) != TYPE_DICTIONARY:
		return _reject("production", "remote_unavailable", op_id)
	return remote


func _claim_production_local(req: Dictionary) -> Dictionary:
	var op := _op_key(str(req.get("op_id", "")))
	if op == "":
		return _reject("production", "missing_op_id", "")
	if not local_mock_allowed():
		return _reject("production", "server_validation_required", op)
	var cached = _ops.get(op)
	if cached != null:
		var dup: Dictionary = cached.duplicate(true)
		dup["duplicate"] = true
		return dup

	var product_id := str(req.get("product_id", ""))
	var station_id := str(req.get("station_id", ""))
	var claimed_level := int(req.get("station_level", 0))
	var station_rules: Dictionary = ServerRulesScript.station(station_id)
	if station_rules.is_empty():
		return _reject("production", "unknown_station", op)
	var product_rules: Dictionary = ServerRulesScript.product(product_id)
	if product_rules.is_empty() or not ServerRulesScript.RECIPES.has(product_id):
		return _reject("production", "unknown_product", op)
	if not GameState.unlocked_products.has(product_id):
		return _reject("production", "product_locked", op)
	if GameState.level < int(product_rules.get("unlock_level", 1)):
		return _reject("production", "product_level_too_low", op)
	if GameState.level < int(station_rules.get("unlock_level", 1)):
		return _reject("production", "station_level_too_low", op)

	var server_level := GameState.station_level(station_id)
	if server_level <= 0:
		return _reject("production", "station_locked", op)
	if claimed_level != server_level:
		return _reject("production", "level_mismatch", op)

	var expected := ServerRulesScript.production_time(
		product_id, server_level, GameState.purchased_upgrades)
	var elapsed := float(req.get("elapsed", 0.0))
	if elapsed + ServerRulesScript.PRODUCTION_TOLERANCE_SEC < expected:
		return _reject("production", "too_fast", op)

	GameState.add_inventory(product_id, 1)
	var result := {
		"ok": true,
		"duplicate": false,
		"inventory_delta": 1,
		"expected_time": expected,
		"authoritative": false,
		"mode": "local_mock",
	}
	_ops[op] = result.duplicate(true)
	return result


# --- station upgrade -----------------------------------------------------

func upgrade_station(req: Dictionary) -> Dictionary:
	var station_id := str(req.get("station_id", ""))
	var claimed_cost := int(req.get("claimed_cost", -1))
	var op := _op_key(str(req.get("op_id", "")))
	if op == "":
		return _reject("upgrade", "missing_op_id", "")
	if not local_mock_allowed():
		return _reject("upgrade", "server_validation_required", op)
	var cached = _ops.get(op)
	if cached != null:
		var dup: Dictionary = cached.duplicate(true)
		dup["duplicate"] = true
		return dup

	var station_rules: Dictionary = ServerRulesScript.station(station_id)
	if station_rules.is_empty():
		return _reject("upgrade", "unknown_station", op)
	if GameState.level < int(station_rules.get("unlock_level", 1)):
		return _reject("upgrade", "station_level_too_low", op)
	var current_level := GameState.station_level(station_id)
	var reason := ServerRulesScript.station_upgrade_allowed(
		station_id, claimed_cost, GameState.coins, current_level)
	if reason != "":
		return _reject("upgrade", reason, op)

	if not GameState.upgrade_station(station_id):
		return _reject("upgrade", "domain_rejected", op)
	var result := {
		"ok": true,
		"duplicate": false,
		"level": GameState.station_level(station_id),
		"coins_delta": -claimed_cost,
		"authoritative": false,
		"mode": "local_mock",
	}
	_ops[op] = result.duplicate(true)
	return result


func upgrade_station_remote(req: Dictionary) -> Dictionary:
	var remote = await _transport_call("server_upgrade_station", {
		"p_op_id": str(req.get("op_id", "")),
		"p_station_id": str(req.get("station_id", "")),
		"p_claimed_cost": int(req.get("claimed_cost", -1)),
	})
	if typeof(remote) != TYPE_DICTIONARY:
		return _reject("upgrade", "remote_unavailable", str(req.get("op_id", "")))
	if bool(remote.get("ok", false)) and not bool(remote.get("duplicate", false)):
		GameState.reconcile_station_upgrade(
			str(req.get("station_id", "")),
			int(remote.get("level", 1)),
			int(remote.get("coins", GameState.coins)))
	return remote


# --- expansions ----------------------------------------------------------

func purchase_expansion(req: Dictionary) -> Dictionary:
	var expansion_id := str(req.get("expansion_id", ""))
	var claimed_cost := int(req.get("claimed_cost", -1))
	var op := _op_key(str(req.get("op_id", "")))
	if op == "":
		return _reject("expansion", "missing_op_id", "")
	if not local_mock_allowed():
		return _reject("expansion", "server_validation_required", op)
	var cached = _ops.get(op)
	if cached != null:
		var dup: Dictionary = cached.duplicate(true)
		dup["duplicate"] = true
		return dup

	var reason := ServerRulesScript.expansion_allowed(
		expansion_id, GameState.expansions, GameState.level, claimed_cost, GameState.coins)
	if reason != "":
		return _reject("expansion", reason, op)

	var expansion := Content.find_expansion(expansion_id)
	if expansion.is_empty():
		return _reject("expansion", "unknown_expansion", op)
	if not GameState.spend_coins(claimed_cost):
		return _reject("expansion", "insufficient_balance", op)
	if not GameState.apply_expansion(expansion):
		return _reject("expansion", "already_owned", op)
	var result := {
		"ok": true,
		"duplicate": false,
		"expansion_id": expansion_id,
		"coins": GameState.coins,
		"capacity": GameState.max_customers(),
		"authoritative": false,
		"mode": "local_mock",
	}
	_ops[op] = result.duplicate(true)
	return result


func purchase_expansion_remote(req: Dictionary) -> Dictionary:
	var expansion_id := str(req.get("expansion_id", ""))
	var remote = await _transport_call("server_purchase_expansion", {
		"p_op_id": str(req.get("op_id", "")),
		"p_expansion_id": expansion_id,
		"p_claimed_cost": int(req.get("claimed_cost", -1)),
	})
	if typeof(remote) != TYPE_DICTIONARY:
		return _reject("expansion", "remote_unavailable", str(req.get("op_id", "")))
	if bool(remote.get("ok", false)) and not bool(remote.get("duplicate", false)):
		GameState.reconcile_expansion(expansion_id, int(remote.get("coins", GameState.coins)))
	return remote


func purchase_furniture(req: Dictionary) -> Dictionary:
	var furniture_id := str(req.get("furniture_id", ""))
	var claimed_cost := int(req.get("claimed_cost", -1))
	var op := _op_key(str(req.get("op_id", "")))
	if op == "":
		return _reject("furniture", "missing_op_id", "")
	if not local_mock_allowed():
		return _reject("furniture", "server_validation_required", op)
	var cached = _ops.get(op)
	if cached != null:
		var dup: Dictionary = cached.duplicate(true)
		dup["duplicate"] = true
		return dup

	var item := Content.find_furniture(furniture_id)
	if item.is_empty():
		return _reject("furniture", "unknown_furniture", op)
	var price := int(item.get("price", 0))
	if claimed_cost != price:
		return _reject("furniture", "price_mismatch", op)
	if GameState.level < int(item.get("level", 1)):
		return _reject("furniture", "level_too_low", op)
	if not GameState.spend_coins(price):
		return _reject("furniture", "insufficient_balance", op)

	var result := {
		"ok": true,
		"duplicate": false,
		"furniture_id": furniture_id,
		"coins": GameState.coins,
		"authoritative": false,
		"mode": "local_mock",
	}
	_ops[op] = result.duplicate(true)
	return result


# --- ranking -------------------------------------------------------------

func submit_score(req: Dictionary) -> Dictionary:
	var score := int(req.get("score", -1))
	var elapsed := server_elapsed_seconds()
	var op := _op_key(str(req.get("op_id", "")))
	if op == "":
		return _reject("score", "missing_op_id", "")
	if not local_mock_allowed():
		return _reject("score", "server_validation_required", op)
	var cached = _ops.get(op)
	if cached != null:
		var dup: Dictionary = cached.duplicate(true)
		dup["duplicate"] = true
		return dup

	var reason := ServerRulesScript.score_allowed(score, GameState.level, elapsed)
	if reason != "":
		return _reject("score", reason, op)

	var pid := GameState.player_id if GameState.player_id != "" else "local_player"
	var previous := int(_scores.get(pid, -1))
	if score > previous:
		_scores[pid] = score
		_rebuild_ranking()
	var result := {
		"ok": true,
		"duplicate": false,
		"score": maxi(score, previous),
		"authoritative": false,
		"mode": "local_mock",
	}
	_ops[op] = result.duplicate(true)
	return result


func submit_score_remote(req: Dictionary) -> Dictionary:
	# The server derives play time from its own timestamps; the client value is ignored.
	var remote = await _transport_call("server_submit_score", {
		"p_score": int(req.get("score", -1)),
		"p_play_seconds": 0.0,
	})
	if typeof(remote) != TYPE_DICTIONARY:
		return _reject("score", "remote_unavailable", str(req.get("op_id", "")))
	return remote


func fetch_ranking(limit: int = 50, offset: int = 0) -> Array:
	var end := mini(_ranking.size(), offset + limit)
	if offset >= _ranking.size():
		return []
	return _ranking.slice(offset, end)


func fetch_my_rank() -> Dictionary:
	var pid := GameState.player_id if GameState.player_id != "" else "local_player"
	for i in range(_ranking.size()):
		if str(_ranking[i].get("player_id", "")) == pid:
			return {"rank": i + 1, "score": int(_ranking[i].get("score", 0))}
	return {"rank": 0, "score": 0}


func fetch_ranking_remote(limit: int = 50, offset: int = 0) -> Array:
	var remote = await _transport_call("server_fetch_ranking", {
		"p_limit": limit, "p_offset": offset})
	if typeof(remote) == TYPE_ARRAY:
		return remote
	if typeof(remote) == TYPE_DICTIONARY and typeof(remote.get("rows")) == TYPE_ARRAY:
		return remote["rows"]
	return []


func fetch_my_rank_remote() -> Dictionary:
	var remote = await _transport_call("server_my_rank", {})
	if typeof(remote) == TYPE_DICTIONARY:
		return remote
	return {"rank": 0, "score": 0}


func _rebuild_ranking() -> void:
	_ranking.clear()
	for pid in _scores.keys():
		_ranking.append({
			"player_id": pid,
			"display_name": GameState.display_name if pid == GameState.player_id else "Jogador",
			"score": int(_scores[pid]),
		})
	_ranking.sort_custom(func(a, b): return int(a["score"]) > int(b["score"]))


# --- visits and help -----------------------------------------------------

func start_visit(host_id: String, op_id: String) -> Dictionary:
	if is_remote():
		return _reject("visit", "remote_social_async_required", op_id)
	if host_id == "":
		return _reject("visit", "missing_host", op_id)
	if GameState.player_id != "" and host_id == GameState.player_id:
		return _reject("visit", "self_visit", op_id)
	var op := _op_key(op_id)
	if op == "":
		return _reject("visit", "missing_op_id", "")
	var cached = _ops.get(op)
	if cached != null:
		var dup: Dictionary = cached.duplicate(true)
		dup["duplicate"] = true
		return dup
	var visitor := GameState.player_id if GameState.player_id != "" else "local_player"
	if _active_visits.has(visitor):
		var active: Dictionary = _active_visits[visitor]
		if str(active.get("host_id", "")) == host_id:
			var dup2: Dictionary = active.duplicate(true)
			dup2["duplicate"] = true
			return dup2
		return _reject("visit", "visit_already_active", op)
	var visit_id := "visit_%s_%d" % [visitor, Time.get_ticks_usec()]
	var result := {
		"ok": true,
		"visit_id": visit_id,
		"host_id": host_id,
		"duplicate": false,
		"authoritative": false,
		"mode": "local_mock",
	}
	_active_visits[visitor] = result.duplicate(true)
	_ops[op] = result.duplicate(true)
	return result


func end_visit(visit_id: String) -> Dictionary:
	if is_remote():
		return _reject("visit", "remote_social_async_required", visit_id)
	var visitor := GameState.player_id if GameState.player_id != "" else "local_player"
	if not _active_visits.has(visitor):
		return {"ok": true, "duplicate": true, "authoritative": false, "mode": "local_mock"}
	var active: Dictionary = _active_visits[visitor]
	if str(active.get("visit_id", "")) != visit_id:
		return _reject("visit", "visit_mismatch", visit_id)
	_active_visits.erase(visitor)
	return {"ok": true, "duplicate": false, "authoritative": false, "mode": "local_mock"}


func start_visit_remote(host_id: String, op_id: String) -> Dictionary:
	var remote = await _transport_call("server_start_visit", {
		"p_op_id": op_id, "p_host_id": host_id})
	if typeof(remote) != TYPE_DICTIONARY:
		return _reject("visit", "remote_unavailable", op_id)
	return remote


func end_visit_remote(visit_id: String, op_id: String = "") -> Dictionary:
	var oid := op_id if op_id != "" else "visit_end_%s_%d" % [visit_id, Time.get_ticks_usec()]
	var remote = await _transport_call("server_end_visit", {
		"p_op_id": oid, "p_visit_id": visit_id})
	if typeof(remote) != TYPE_DICTIONARY:
		return _reject("visit", "remote_unavailable", visit_id)
	return remote


func help_friend_remote(host_id: String, action_type: String, op_id: String) -> Dictionary:
	var remote = await _transport_call("server_record_help", {
		"p_op_id": op_id, "p_host_id": host_id, "p_action_type": action_type})
	if typeof(remote) != TYPE_DICTIONARY:
		return _reject("help", "remote_unavailable", op_id)
	return remote


func help_friend(host_id: String, action_type: String, op_id: String) -> Dictionary:
	if is_remote():
		return _reject("help", "remote_social_async_required", op_id)
	if not ServerRulesScript.help_allowed(action_type):
		return _reject("help", "unknown_action", op_id)
	if host_id == "":
		return _reject("help", "missing_host", op_id)
	if GameState.player_id != "" and host_id == GameState.player_id:
		return _reject("help", "self_help", op_id)
	var op := _op_key(op_id)
	if op == "":
		return _reject("help", "missing_op_id", "")
	var cached = _ops.get(op)
	if cached != null:
		var dup: Dictionary = cached.duplicate(true)
		dup["duplicate"] = true
		return dup

	var helper := GameState.player_id if GameState.player_id != "" else "local_player"
	var cooldown_key := "%s|%s|%s" % [helper, host_id, action_type]
	var now := Time.get_ticks_msec()
	var last := int(_help_last.get(cooldown_key, -1000000))
	var wait := ServerRulesScript.HELP_COOLDOWN_MS - (now - last)
	if wait > 0:
		return {
			"ok": false,
			"allowed": false,
			"cooldown_remaining_sec": int(ceil(wait / 1000.0)),
			"reason": "cooldown",
			"authoritative": false,
			"mode": "local_mock",
		}
	_help_last[cooldown_key] = now
	var result := {
		"ok": true,
		"allowed": true,
		"cooldown_remaining_sec": 0,
		"effect": {"action": action_type},
		"duplicate": false,
		"authoritative": false,
		"mode": "local_mock",
	}
	_ops[op] = result.duplicate(true)
	return result


# --- diagnostics ---------------------------------------------------------

func rejections() -> Array:
	return _rejections.duplicate(true)


func local_ops_count() -> int:
	# Number of operations granted by the labelled local mock (not remote).
	return _ops.size()


func reset_for_tests() -> void:
	_ops.clear()
	_rejections.clear()
	_ranking.clear()
	_scores.clear()
	_active_visits.clear()
	_help_last.clear()
	_fake_transport = null
	_session_started_msec = Time.get_ticks_msec()


func _op_key(op_id: String) -> String:
	if op_id == "":
		return ""
	var owner := GameState.player_id if GameState.player_id != "" else "local_player"
	return "%s:%s" % [owner, op_id]


func _reject(kind: String, reason: String, op_id: String) -> Dictionary:
	# Rejection log: no names, tokens, emails or raw operation ids.
	_rejections.append({
		"kind": kind,
		"reason": reason,
		"op_hash": op_id.md5_text().substr(0, 12) if op_id != "" else "",
		"ts": Time.get_unix_time_from_system(),
	})
	return {
		"ok": false,
		"reason": reason,
		"authoritative": false,
		"mode": "local_mock",
	}
