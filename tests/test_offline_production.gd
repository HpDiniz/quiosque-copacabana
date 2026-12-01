extends GutTest
# P4c — offline production and synchronisation.
# Covers restart resume, forward/backward clock, replay/double sync,
# local/remote conflicts, the offline limit and the real production path.

const OfflineRulesScript = preload("res://scripts/server/OfflineRules.gd")
const ServerRulesScript = preload("res://scripts/server/ServerRules.gd")

var _snapshot: Dictionary


func before_each() -> void:
	_snapshot = GameState.get_state_dict().duplicate(true)
	ServerValidation.reset_for_tests()
	ProductionSync.reset_for_tests()
	GameState.player_id = "player-1"
	GameState.display_name = "Teste"
	GameState.coins = 100
	GameState.xp = 0
	GameState.level = 1
	GameState.inventory = {}
	GameState.unlocked_products = ["agua_coco"]
	GameState.unlocked_stations = ["balcao"]
	GameState.stations = {"balcao": {"level": 1, "queue": []}}
	GameState.purchased_upgrades = []


func after_each() -> void:
	ProductionSync.reset_for_tests()
	ServerValidation.reset_for_tests()
	GameState.apply_state(_snapshot.duplicate(true))
	AudioManager.shutdown()


func _seed_pending(station_id: String, product_id: String, level: int,
		ago_seconds: float, same_session: bool = false) -> String:
	var op_id := ProductionSync.new_op_id("prod", station_id)
	var started_mono := 0
	if same_session:
		started_mono = Time.get_ticks_msec() - int(ago_seconds * 1000.0)
	GameState.stations[station_id] = {
		"level": level,
		"queue": [],
		"current": {
			"product_id": product_id,
			"op_id": op_id,
			"started_unix": Time.get_unix_time_from_system() - ago_seconds,
			"started_mono": started_mono,
			"session": ProductionSync.current_session_id() if same_session else -999,
			"level": level,
		},
	}
	return op_id


# --- pure rules ----------------------------------------------------------

func test_monotonic_time_wins_while_app_is_open() -> void:
	var rec := OfflineRulesScript.reconcile_elapsed(1000.0, 990.0, 10.0, true)
	assert_almost_eq(float(rec["elapsed"]), 10.0, 0.001)
	assert_eq(rec["anomaly"], "")


func test_wall_clock_used_after_restart() -> void:
	var rec := OfflineRulesScript.reconcile_elapsed(1000.0, 940.0, -1.0, false)
	assert_almost_eq(float(rec["elapsed"]), 60.0, 0.001)
	assert_eq(rec["anomaly"], "")


func test_clock_backward_gives_no_progress() -> void:
	var rec := OfflineRulesScript.reconcile_elapsed(1000.0, 1600.0, -1.0, false)
	assert_eq(float(rec["elapsed"]), 0.0)
	assert_eq(rec["anomaly"], "clock_backward")
	assert_gt(float(rec["wall_delta"]), -10000.0)


func test_clock_forward_is_capped_not_rewarded() -> void:
	var rec := OfflineRulesScript.reconcile_elapsed(1000000.0, 1000.0, -1.0, false)
	assert_almost_eq(float(rec["elapsed"]), OfflineRulesScript.MAX_OFFLINE_SECONDS, 0.001)
	assert_true(bool(rec["capped"]))
	assert_eq(rec["anomaly"], "clock_forward_capped")


func test_same_session_detects_wall_clock_backward() -> void:
	var rec := OfflineRulesScript.reconcile_elapsed(500.0, 600.0, 30.0, true)
	assert_almost_eq(float(rec["elapsed"]), 30.0, 0.001, "monotonico manda")
	assert_eq(rec["anomaly"], "clock_backward")


func test_op_ids_are_unique_and_valid() -> void:
	var seen := {}
	for i in range(50):
		var op := ProductionSync.new_op_id("prod", "player 1")
		assert_true(OfflineRulesScript.op_id_is_valid(op), op)
		assert_false(seen.has(op), "op id duplicado")
		seen[op] = true


# --- persistence and restart ---------------------------------------------

func test_queue_and_current_are_persisted_and_survive_reload() -> void:
	var op := ProductionSync.new_op_id("prod", "balcao")
	ProductionSync.begin("balcao", 1, "agua_coco", op)
	ProductionSync.save_queue("balcao", ["agua_coco", "agua_coco"], 1)
	var saved := JSON.stringify(GameState.get_state_dict())
	var restored: Dictionary = JSON.parse_string(saved)
	GameState.apply_state(restored)
	var st: Dictionary = GameState.stations["balcao"]
	assert_eq(st["queue"].size(), 2, "fila persistida")
	assert_eq(st["current"]["op_id"], op, "operacao em curso persistida")
	assert_eq(st["current"]["product_id"], "agua_coco")


func test_restart_resumes_and_grants_once() -> void:
	GameState.inventory = {}
	_seed_pending("balcao", "agua_coco", 1,
		ServerRulesScript.production_time("agua_coco", 1, []) + 1.0, false)
	var info := ProductionSync.resume("balcao")
	assert_true(bool(info["has_current"]))
	assert_true(bool(info["ready"]), "tempo offline suficiente")
	var first := await ProductionSync.claim_resumed("balcao")
	assert_true(bool(first.get("granted", false)), "retoma e entrega")
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 1)
	assert_eq(ProductionSync.pending_count(), 0, "operacao encerrada")
	var second := await ProductionSync.claim_resumed("balcao")
	assert_eq(second.get("reason"), "no_pending")
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 1, "sem duplicar")


func test_not_enough_offline_time_waits() -> void:
	GameState.inventory = {}
	_seed_pending("balcao", "agua_coco", 1, 1.0, false)
	var res := await ProductionSync.claim_resumed("balcao")
	assert_false(bool(res.get("granted", true)))
	assert_true(bool(res.get("waiting", false)))
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 0)


func test_reloading_the_same_op_does_not_duplicate() -> void:
	GameState.inventory = {}
	var op := _seed_pending("balcao", "agua_coco", 1,
		ServerRulesScript.production_time("agua_coco", 1, []) + 1.0, false)
	var grant := await ProductionSync.claim_resumed("balcao")
	assert_true(bool(grant.get("granted", false)))
	# a crashed save could still carry the same op_id: replay it
	GameState.stations["balcao"]["current"] = {
		"product_id": "agua_coco", "op_id": op,
		"started_unix": Time.get_unix_time_from_system() - 60,
		"started_mono": 0, "session": -999, "level": 1,
	}
	var replay := await ProductionSync.claim_resumed("balcao")
	assert_true(bool(replay.get("duplicate", false)), "replay marcado")
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 1, "uma unidade")


func test_clock_forward_grants_only_the_capped_claim() -> void:
	GameState.inventory = {}
	var info_ago := 90000.0
	var op := _seed_pending("balcao", "agua_coco", 1, info_ago, false)
	var info := ProductionSync.resume("balcao")
	assert_true(bool(info["capped"]))
	assert_almost_eq(float(info["elapsed"]), OfflineRulesScript.MAX_OFFLINE_SECONDS, 0.001)
	var grant := await ProductionSync.claim_resumed("balcao")
	assert_true(bool(grant.get("granted", false)))
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 1)
	assert_gte(ProductionSync.anomalies().size(), 1, "anomalia registrada")
	assert_eq(ProductionSync.anomalies()[0]["anomaly"], "clock_forward_capped")
	assert_true(op != "")


func test_clock_backward_blocks_reward() -> void:
	GameState.inventory = {}
	_seed_pending("balcao", "agua_coco", 1, -3600.0, false)
	var res := await ProductionSync.claim_resumed("balcao")
	assert_false(bool(res.get("granted", true)))
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 0, "sem recompensa")


func test_queue_does_not_produce_many_items_offline() -> void:
	GameState.inventory = {}
	var op := ProductionSync.new_op_id("prod", "balcao")
	GameState.stations["balcao"] = {
		"level": 1,
		"queue": ["agua_coco", "agua_coco", "agua_coco"],
		"current": {
			"product_id": "agua_coco", "op_id": op,
			"started_unix": Time.get_unix_time_from_system() - 9000,
			"started_mono": 0, "session": -999, "level": 1,
		},
	}
	var grant := await ProductionSync.claim_resumed("balcao")
	assert_true(bool(grant.get("granted", false)))
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 1, "so a operacao em curso")
	assert_eq(GameState.stations["balcao"]["queue"].size(), 3, "fila preservada")


# --- REMOTE paths --------------------------------------------------------

class FakeTransport extends RefCounted:
	var calls: Array = []
	var responses: Dictionary = {}

	func call_rpc(function_name: String, payload: Dictionary) -> Variant:
		calls.append({"name": function_name, "payload": payload})
		return responses.get(function_name, {"ok": false, "reason": "no_response"})

	func names() -> Array:
		return calls.map(func(c): return c["name"])


func test_remote_reconnect_uses_server_state_and_clears_pending() -> void:
	var op := _seed_pending("balcao", "agua_coco", 1, 30.0, false)
	var fake := FakeTransport.new()
	fake.responses["server_claim_offline"] = {
		"ok": true, "applied": [op], "rejected": [], "granted": 1,
		"coins": 250, "xp": 9, "inventory": {"agua_coco": 4}, "authoritative": true}
	ProductionSync.set_fake_transport(fake)
	var res := await ProductionSync.claim_offline_all()
	assert_true(bool(res.get("ok", false)))
	assert_eq(int(res.get("granted", 0)), 1)
	assert_eq(GameState.coins, 250, "estado absoluto do servidor")
	assert_eq(GameState.xp, 9)
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 4, "inventario autoritativo")
	assert_eq(ProductionSync.pending_count(), 0, "pendencia resolvida")
	assert_eq(fake.names(), ["server_claim_offline"])
	var sent: Array = fake.calls[0]["payload"]["p_ops"]
	assert_eq(sent[0]["op_id"], op, "reenvia o op_id original")
	assert_eq(ServerValidation.local_ops_count(), 0, "nao creditou localmente")


func test_remote_unavailable_keeps_pending_and_grants_nothing() -> void:
	_seed_pending("balcao", "agua_coco", 1, 30.0, false)
	var fake := FakeTransport.new()
	fake.responses["server_claim_offline"] = null
	ProductionSync.set_fake_transport(fake)
	var res := await ProductionSync.claim_offline_all()
	assert_false(bool(res.get("ok", true)))
	assert_eq(res.get("reason"), "remote_unavailable")
	assert_eq(ProductionSync.pending_count(), 1, "nada perdido")
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 0, "nenhuma recompensa local")


func test_remote_rejection_keeps_pending_without_reward() -> void:
	_seed_pending("balcao", "agua_coco", 1, 30.0, false)
	var fake := FakeTransport.new()
	fake.responses["server_claim_offline"] = {
		"ok": true, "applied": [], "rejected": [{"reason": "too_fast"}],
		"granted": 0, "coins": 100, "xp": 0, "inventory": {}, "authoritative": true}
	ProductionSync.set_fake_transport(fake)
	var res := await ProductionSync.claim_offline_all()
	assert_eq(int(res.get("granted", -1)), 0)
	assert_eq(ProductionSync.pending_count(), 1, "continua pendente")
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 0)


func test_offline_batch_is_limited_to_eight_and_keeps_the_rest() -> void:
	var fake := FakeTransport.new()
	var applied: Array = []
	for i in range(9):
		var sid := "cozinha%d" % i
		GameState.stations[sid] = {"level": 1, "queue": []}
		applied.append(_seed_pending(sid, "agua_coco", 1, 60.0, false))
	fake.responses["server_claim_offline"] = {
		"ok": true, "applied": applied.slice(0, 8), "rejected": [],
		"granted": 8, "coins": 100, "xp": 0,
		"inventory": {"agua_coco": 8}, "authoritative": true}
	ProductionSync.set_fake_transport(fake)
	var res := await ProductionSync.claim_offline_all()
	assert_eq(int(res.get("granted", 0)), 8, "limite por reconexao")
	assert_eq(ProductionSync.pending_count(), 1, "um fica para a proxima")
	var sent: Array = fake.calls[0]["payload"]["p_ops"]
	assert_eq(sent.size(), 8)


func test_remote_conflict_uses_authoritative_state() -> void:
	_seed_pending("balcao", "agua_coco", 1, 60.0, false)
	GameState.coins = 9999
	GameState.inventory = {"agua_coco": 99}
	var fake := FakeTransport.new()
	fake.responses["server_claim_offline"] = {
		"ok": true, "applied": [GameState.stations["balcao"]["current"]["op_id"]],
		"rejected": [], "granted": 1, "coins": 120, "xp": 2,
		"inventory": {"agua_coco": 1}, "authoritative": true}
	ProductionSync.set_fake_transport(fake)
	await ProductionSync.claim_offline_all()
	assert_eq(GameState.coins, 120, "servidor vence o conflito")
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 1, "inventario do servidor")
	assert_eq(GameState.xp, 2)


func test_real_station_resume_path_claims_after_reopen() -> void:
	GameState.inventory = {}
	_seed_pending("balcao", "agua_coco", 1,
		ServerRulesScript.production_time("agua_coco", 1, []) + 1.0, false)
	var st = preload("res://scripts/production/Station.gd").new()
	st.station_id = "balcao"
	add_child_autofree(st)
	assert_eq(st.current, "agua_coco", "estacao retoma o item")
	st._process(0.1)
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 1, "entrega ao reabrir")
	assert_eq(ProductionSync.pending_count(), 0)


# --- static client/SQL alignment ----------------------------------------

func test_sql_and_client_have_offline_function() -> void:
	var sql := FileAccess.get_file_as_string("res://supabase_migration_v3.sql")
	var client := FileAccess.get_file_as_string("res://scripts/autoload/SupabaseClient.gd")
	assert_true(sql.contains("function public.server_claim_offline(p_ops jsonb)"), "SQL define")
	assert_true(sql.contains("server_op_id_valid"), "validacao de op_id no SQL")
	assert_true(sql.contains("offline_batch_too_large"), "limite de lote no SQL")
	assert_true(sql.contains("offline_expired"), "expiracao offline no SQL")
	assert_true(sql.contains("offline_unknown_op"), "operacao desconhecida recusada")
	assert_true(client.contains('call_rpc("server_claim_offline"'), "cliente chama RPC")
	assert_false(sql.contains("p_elapsed"), "servidor nao aceita tempo do cliente")


func test_release_guard_is_documented_and_enforced() -> void:
	assert_false(ServerValidation.local_mock_allowed() and not ServerValidation.is_real_server_validated()
		and OS.is_debug_build() == false, "mock so em debug/editor")
	var sync_text := FileAccess.get_file_as_string("res://scripts/autoload/ProductionSync.gd")
	assert_true(sync_text.contains("server_validation_required"), "release sem servidor nao premia")
	assert_true(sync_text.contains("remote_unavailable"), "remoto indisponivel mantem pendente")


func test_reconnect_reconciles_pending_before_applying_state() -> void:
	var op := _seed_pending("balcao", "agua_coco", 1, 60.0, false)
	var fake := FakeTransport.new()
	fake.responses["server_claim_offline"] = {
		"ok": true, "applied": [op], "rejected": [], "granted": 1,
		"coins": 140, "xp": 3, "inventory": {"agua_coco": 2}, "authoritative": true}
	ProductionSync.set_fake_transport(fake)
	var res := await ProductionSync.reconcile_after_reconnect()
	assert_true(bool(res.get("ok", false)))
	assert_eq(ProductionSync.pending_count(), 0)
	assert_eq(GameState.coins, 140)
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 2)


func test_force_save_persists_the_in_flight_operation() -> void:
	var op := ProductionSync.new_op_id("prod", "balcao")
	ProductionSync.begin("balcao", 1, "agua_coco", op)
	ProductionSync.save_queue("balcao", ["agua_coco"], 1)
	SaveManager.force_save()
	var f := FileAccess.open(GameState.SAVE_PATH, FileAccess.READ)
	assert_not_null(f, "save gravado")
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	assert_eq(parsed["stations"]["balcao"]["current"]["op_id"], op, "operacao no disco")


func test_remote_replay_clears_pending_but_is_not_a_new_reward() -> void:
	var op := _seed_pending("balcao", "agua_coco", 1, 60.0, false)
	var fake := FakeTransport.new()
	fake.responses["server_claim_offline"] = {
		"ok": true, "applied": [op], "replayed": [op], "rejected": [],
		"granted": 0, "coins": 100, "xp": 0,
		"inventory": {"agua_coco": 1}, "authoritative": true}
	ProductionSync.set_fake_transport(fake)
	var res := await ProductionSync.claim_offline_all()
	assert_eq(int(res.get("granted", -1)), 0, "replay nao conta recompensa nova")
	assert_eq((res.get("replayed", []) as Array).size(), 1, "replay separado")
	assert_eq(ProductionSync.pending_count(), 0, "pendencia limpa")
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 1, "inventario do servidor")


func test_sql_counts_granted_only_when_not_duplicate() -> void:
	var sql := FileAccess.get_file_as_string("res://supabase_migration_v3.sql")
	assert_true(sql.contains("v_granted int := 0"), "contador separado")
	assert_true(sql.contains("v_replayed jsonb := '[]'::jsonb"), "lista de replays")
	assert_true(sql.contains("if coalesce((v_res->>'duplicate')::boolean, false) then"),
		"replay tratado a parte")
	assert_true(sql.contains("v_granted := v_granted + 1"), "so conta recompensa nova")
	assert_true(sql.contains("'granted', v_granted"), "devolve o contador")
	assert_true(sql.contains("'replayed', v_replayed"), "devolve replays")
	assert_false(sql.contains("'granted', jsonb_array_length(v_applied)"),
		"replay nao infla granted")
