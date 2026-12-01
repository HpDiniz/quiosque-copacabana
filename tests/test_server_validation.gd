extends GutTest
# P4b — server-authoritative validation: sales, production, upgrades, score,
# visits/help, idempotency, concurrency and client/SQL alignment.

const ServerRulesScript = preload("res://scripts/server/ServerRules.gd")

var _snapshot: Dictionary


func before_each() -> void:
	_snapshot = GameState.get_state_dict().duplicate(true)
	ServerValidation.reset_for_tests()
	GameState.player_id = "player-1"
	GameState.display_name = "Teste"
	GameState.coins = 100
	GameState.xp = 0
	GameState.level = 1
	GameState.inventory = {"agua_coco": 2, "acai": 1}
	GameState.unlocked_products = ["agua_coco", "acai"]
	GameState.unlocked_stations = ["balcao"]
	GameState.stations = {"balcao": {"level": 1, "queue": []}}
	GameState.purchased_upgrades = []


func after_each() -> void:
	ServerValidation.reset_for_tests()
	GameState.apply_state(_snapshot.duplicate(true))
	AudioManager.shutdown()


func _sale(overrides: Dictionary = {}) -> Dictionary:
	var req := {
		"op_id": "sale-1",
		"product_id": "agua_coco",
		"customer_mult": 1.0,
		"claimed_price": 8,
		"claimed_xp": 2,
		"wallet_before": GameState.coins,
	}
	req.merge(overrides, true)
	return req


func _production(overrides: Dictionary = {}) -> Dictionary:
	var req := {
		"op_id": "prod-1",
		"product_id": "agua_coco",
		"station_id": "balcao",
		"station_level": 1,
		"elapsed": 4.0,
	}
	req.merge(overrides, true)
	return req


# --- sales ---------------------------------------------------------------

func test_valid_sale_is_recomputed_server_side() -> void:
	var res := ServerValidation.submit_sale(_sale())
	assert_true(res.get("ok", false), "venda valida aceita")
	assert_eq(int(res.get("coins_delta", 0)), 8, "preco do catalogo")
	assert_eq(int(res.get("xp_delta", 0)), 2, "xp do catalogo")
	assert_eq(GameState.coins, 108, "saldo creditado uma vez")
	assert_eq(GameState.xp, 2, "xp creditado")
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 1, "estoque debitado")
	assert_false(bool(res.get("authoritative", true)), "mock local nao e autoritativo")


func test_tampered_price_is_rejected() -> void:
	var res := ServerValidation.submit_sale(_sale({"claimed_price": 999}))
	assert_false(res.get("ok", true), "preco adulterado recusado")
	assert_eq(res.get("reason"), "price_mismatch")
	assert_eq(GameState.coins, 100, "nenhum credito")
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 2, "nenhum debito")


func test_tampered_xp_is_rejected() -> void:
	var res := ServerValidation.submit_sale(_sale({"claimed_xp": 999}))
	assert_false(res.get("ok", true))
	assert_eq(res.get("reason"), "xp_mismatch")
	assert_eq(GameState.xp, 0)


func test_locked_product_or_low_level_is_rejected() -> void:
	GameState.unlocked_products = []
	var res := ServerValidation.submit_sale(_sale())
	assert_false(res.get("ok", true))
	assert_eq(res.get("reason"), "product_locked")

	GameState.unlocked_products = ["acai"]
	GameState.level = 1
	var res2 := ServerValidation.submit_sale(_sale({"product_id": "acai", "claimed_price": 12, "claimed_xp": 3}))
	assert_false(res2.get("ok", true))
	assert_eq(res2.get("reason"), "level_too_low")


func test_stale_balance_blocks_a_second_sale() -> void:
	var first := ServerValidation.submit_sale(_sale({"op_id": "sale-a"}))
	assert_true(first.get("ok", false))
	# same wallet_before, as if two clients had read the balance before either write
	var second := ServerValidation.submit_sale(_sale({"op_id": "sale-b", "wallet_before": 100}))
	assert_false(second.get("ok", true), "segunda escrita concorrente recusada")
	assert_eq(second.get("reason"), "balance_stale")
	assert_eq(GameState.coins, 108, "apenas um credito")


func test_replay_is_idempotent() -> void:
	var first := ServerValidation.submit_sale(_sale())
	var second := ServerValidation.submit_sale(_sale())
	assert_true(first.get("ok", false))
	assert_true(second.get("ok", false))
	assert_true(bool(second.get("duplicate", false)), "replay marcado como duplicado")
	assert_eq(GameState.coins, 108, "replay nao credita de novo")
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 1, "replay nao debita de novo")


# --- production ----------------------------------------------------------

func test_production_uses_server_duration() -> void:
	var res := ServerValidation.claim_production(_production())
	assert_true(res.get("ok", false), "producao no tempo aceita")
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 3, "entrega uma unidade")
	assert_almost_eq(float(res.get("expected_time", 0.0)), 4.0, 0.001)


func test_production_too_fast_is_rejected() -> void:
	var res := ServerValidation.claim_production(_production({"elapsed": 1.0}))
	assert_false(res.get("ok", true))
	assert_eq(res.get("reason"), "too_fast")
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 2, "nao entrega")


func test_production_level_mismatch_is_rejected() -> void:
	var res := ServerValidation.claim_production(_production({"station_level": 2}))
	assert_false(res.get("ok", true))
	assert_eq(res.get("reason"), "level_mismatch")


func test_production_replay_does_not_duplicate() -> void:
	assert_true(ServerValidation.claim_production(_production()).get("ok", false))
	var second := ServerValidation.claim_production(_production())
	assert_true(bool(second.get("duplicate", false)))
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 3, "uma unidade apenas")


# --- upgrade -------------------------------------------------------------

func test_upgrade_validates_cost_and_balance() -> void:
	var cost := ServerRulesScript.station_upgrade_cost("balcao", 1)
	assert_eq(cost, 100, "custo do servidor")
	var res := ServerValidation.upgrade_station({
		"op_id": "up-1", "station_id": "balcao", "claimed_cost": cost})
	assert_true(res.get("ok", false), "melhoria valida")
	assert_eq(GameState.station_level("balcao"), 2)
	assert_eq(GameState.coins, 0, "saldo debitado")

	GameState.coins = 100
	var bad := ServerValidation.upgrade_station({
		"op_id": "up-2", "station_id": "balcao", "claimed_cost": 50})
	assert_false(bad.get("ok", true), "custo adulterado recusado")
	assert_eq(bad.get("reason"), "cost_mismatch")
	assert_eq(GameState.coins, 100, "nada debitado")


func test_upgrade_blocked_without_balance() -> void:
	GameState.coins = 0
	var cost := ServerRulesScript.station_upgrade_cost("balcao", 1)
	var res := ServerValidation.upgrade_station({
		"op_id": "up-3", "station_id": "balcao", "claimed_cost": cost})
	assert_false(res.get("ok", true))
	assert_eq(res.get("reason"), "insufficient_balance")


# --- ranking -------------------------------------------------------------

func test_score_tamper_is_rejected_and_valid_score_ranks() -> void:
	var bad := ServerValidation.submit_score({
		"op_id": "score-bad", "score": 9999, "elapsed_seconds": 0.0})
	assert_false(bad.get("ok", true), "score acima do teto recusado")
	assert_eq(bad.get("reason"), "score_above_ceiling")

	var ok := ServerValidation.submit_score({
		"op_id": "score-ok", "score": 100, "elapsed_seconds": 10.0})
	assert_true(ok.get("ok", false), "score plausivel aceito")
	assert_eq(ServerValidation.fetch_my_rank().get("rank", 0), 1)
	assert_eq(ServerValidation.fetch_ranking().size(), 1)


# --- visits and help -----------------------------------------------------

func test_visit_rejects_self_and_second_active_visit() -> void:
	var self_visit := ServerValidation.start_visit("player-1", "v-0")
	assert_false(self_visit.get("ok", true))
	assert_eq(self_visit.get("reason"), "self_visit")

	var first := ServerValidation.start_visit("host-1", "v-1")
	assert_true(first.get("ok", false))
	assert_ne(str(first.get("visit_id", "")), "")
	var second := ServerValidation.start_visit("host-2", "v-2")
	assert_false(second.get("ok", true))
	assert_eq(second.get("reason"), "visit_already_active")
	assert_true(ServerValidation.end_visit(str(first["visit_id"])).get("ok", false))


func test_help_has_cooldown_but_replay_is_idempotent() -> void:
	var first := ServerValidation.help_friend("host-1", "prep", "h-1")
	assert_true(first.get("allowed", false))
	var second := ServerValidation.help_friend("host-1", "prep", "h-2")
	assert_false(second.get("allowed", true), "cooldown do servidor")
	assert_eq(second.get("reason"), "cooldown")
	assert_gt(int(second.get("cooldown_remaining_sec", 0)), 0)
	var replay := ServerValidation.help_friend("host-1", "prep", "h-1")
	assert_true(replay.get("allowed", false), "replay da mesma operacao e idempotente")
	assert_true(bool(replay.get("duplicate", false)))


# --- logging and client/server alignment --------------------------------

func test_rejection_log_has_no_sensitive_data() -> void:
	ServerValidation.submit_sale(_sale({"claimed_price": 1}))
	var log := ServerValidation.rejections()
	assert_eq(log.size(), 1)
	var entry: Dictionary = log[0]
	assert_eq(entry.keys().size(), 4, "apenas kind, reason, op_hash e ts")
	assert_false(entry.has("display_name"))
	assert_false(entry.has("access_token"))
	assert_false(JSON.stringify(entry).contains("player-1"), "sem id de jogador")
	assert_eq(str(entry.get("reason")), "price_mismatch")


func test_local_mock_is_not_reported_as_real_server() -> void:
	assert_false(SupabaseClient.is_configured(), "sem credenciais reais neste ambiente")
	assert_false(ServerValidation.is_real_server_validated(), "nao declarar servidor real validado")
	assert_eq(ServerValidation.current_mode(), ServerValidation.Mode.LOCAL_MOCK)
	assert_true(ServerValidation.local_mock_allowed(), "mock permitido em debug/editor")


func test_every_sql_function_has_a_client_rpc() -> void:
	var sql := FileAccess.get_file_as_string("res://supabase_migration_v3.sql")
	var client := FileAccess.get_file_as_string("res://scripts/autoload/SupabaseClient.gd")
	assert_false(sql.is_empty(), "migracao v3 presente")
	for fn in ["server_submit_sale", "server_start_production", "server_claim_production",
			"server_upgrade_station", "server_submit_score", "server_start_visit",
			"server_end_visit", "server_record_help"]:
		assert_true(sql.contains("function public.%s" % fn), "SQL define %s" % fn)
		assert_true(client.contains('rpc("%s"' % fn), "cliente chama %s" % fn)


func test_no_service_role_secret_in_server_files() -> void:
	for path in ["res://supabase_migration_v3.sql", "res://scripts/autoload/SupabaseClient.gd",
			"res://scripts/autoload/ServerValidation.gd"]:
		var text := FileAccess.get_file_as_string(path)
		assert_false(text.contains("service_role"), "sem service_role em %s" % path)
		assert_false(text.contains("eyJhbGciOi"), "sem JWT colado em %s" % path)


# --- real game paths -----------------------------------------------------

func test_customer_serve_goes_through_validation() -> void:
	GameState.inventory = {"agua_coco": 1}
	GameState.coins = 0
	GameState.xp = 0
	var c = load("res://scenes/customer/Customer.tscn").instantiate()
	add_child_autofree(c)
	c.setup("agua_coco", 30.0, 1.0)
	var ok: bool = await c.try_serve()
	assert_true(ok)
	assert_eq(GameState.coins, 8, "venda real passou pela validacao")
	assert_eq(GameState.xp, 2)
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 0)


func test_station_completion_goes_through_validation() -> void:
	GameState.inventory = {}
	GameState.stations = {"balcao": {"level": 1, "queue": []}}
	var st = preload("res://scripts/production/Station.gd").new()
	autofree(st)
	st.station_id = "balcao"
	st.level = 1
	assert_true(st.enqueue("agua_coco"))
	var total := ServerRulesScript.production_time("agua_coco", 1, [])
	st._process(total + 0.01)
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 1, "estacao entrega via validacao")
	st._process(1.0)
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 1, "sem duplicar")


# --- REMOTE paths with an injected transport -----------------------------

class FakeTransport extends RefCounted:
	var calls: Array = []
	var responses: Dictionary = {}

	func call_rpc(function_name: String, payload: Dictionary) -> Variant:
		calls.append({"name": function_name, "payload": payload})
		return responses.get(function_name, {"ok": false, "reason": "no_response"})

	func names() -> Array:
		return calls.map(func(c): return c["name"])


func test_remote_sale_reconciles_absolute_state_and_replay() -> void:
	var fake := FakeTransport.new()
	fake.responses["server_submit_sale"] = {
		"ok": true, "duplicate": false, "coins": 150, "xp": 22, "authoritative": true}
	ServerValidation.set_fake_transport(fake)
	GameState.coins = 100
	GameState.xp = 0
	GameState.inventory = {"agua_coco": 1}
	var res: Dictionary = await ServerValidation.submit_sale_remote(_sale())
	assert_true(res.get("ok", false))
	assert_eq(GameState.coins, 150, "saldo absoluto reconciliado")
	assert_eq(GameState.xp, 22, "xp absoluto reconciliado")
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 0, "estoque debitado")
	assert_eq(fake.names(), ["server_submit_sale"])

	fake.responses["server_submit_sale"] = {
		"ok": true, "duplicate": true, "coins": 150, "xp": 22, "authoritative": true}
	GameState.inventory = {"agua_coco": 1}
	var replay: Dictionary = await ServerValidation.submit_sale_remote(_sale())
	assert_true(bool(replay.get("duplicate", false)))
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 1, "replay nao debita de novo")


func test_remote_production_start_then_claim_order() -> void:
	var fake := FakeTransport.new()
	fake.responses["server_start_production"] = {"ok": true, "station_level": 1, "authoritative": true}
	fake.responses["server_claim_production"] = {"ok": true, "duplicate": false, "authoritative": true}
	ServerValidation.set_fake_transport(fake)
	GameState.inventory = {}
	GameState.unlocked_products = ["agua_coco"]
	GameState.stations = {"balcao": {"level": 1, "queue": []}}
	var st = preload("res://scripts/production/Station.gd").new()
	autofree(st)
	st.station_id = "balcao"
	st.level = 1
	assert_true(st.enqueue("agua_coco"))
	st._process(0.01)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(fake.names(), ["server_start_production"], "inicia no servidor antes")
	var total := ServerRulesScript.production_time("agua_coco", 1, [])
	st._process(total + 0.01)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(fake.names(), ["server_start_production", "server_claim_production"], "claim apos start")
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 1, "entrega somente apos claim ok")


func test_remote_production_failure_gives_no_reward() -> void:
	var fake := FakeTransport.new()
	fake.responses["server_start_production"] = {"ok": false, "reason": "station_locked"}
	ServerValidation.set_fake_transport(fake)
	GameState.inventory = {}
	GameState.unlocked_products = ["agua_coco"]
	var st = preload("res://scripts/production/Station.gd").new()
	autofree(st)
	st.station_id = "balcao"
	st.level = 1
	var emitted: Array = []
	st.produced.connect(func(pid): emitted.append(pid))
	st.enqueue("agua_coco")
	st._process(0.01)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(fake.names(), ["server_start_production"], "sem claim apos falha de start")
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 0, "sem recompensa")
	assert_true(emitted.is_empty(), "nao emite produzido")
	assert_eq(st.current, "", "estacao libera o slot sem recompensa")


func test_remote_upgrade_reconciles_coins_and_level() -> void:
	var fake := FakeTransport.new()
	fake.responses["server_upgrade_station"] = {
		"ok": true, "duplicate": false, "level": 3, "coins": 42, "authoritative": true}
	ServerValidation.set_fake_transport(fake)
	GameState.coins = 100
	GameState.stations = {"balcao": {"level": 1, "queue": []}}
	GameState.unlocked_stations = ["balcao"]
	var res: Dictionary = await ServerValidation.upgrade_station_remote({
		"op_id": "up-remote", "station_id": "balcao", "claimed_cost": 100})
	assert_true(res.get("ok", false))
	assert_eq(GameState.coins, 42, "saldo absoluto do servidor")
	assert_eq(GameState.station_level("balcao"), 3, "nivel autoritativo aplicado")


func test_remote_social_only_updates_on_success() -> void:
	var fake := FakeTransport.new()
	fake.responses["server_start_visit"] = {"ok": true, "visit_id": "v9", "authoritative": true}
	fake.responses["server_record_help"] = {"ok": true, "allowed": true, "authoritative": true}
	fake.responses["server_end_visit"] = {"ok": true, "authoritative": true}
	ServerValidation.set_fake_transport(fake)
	GameState.player_id = "player-1"
	SocialManager.active_visit_id = ""
	SocialManager.active_host_id = ""
	var vid = await SocialManager.start_visit("host-9")
	assert_eq(vid, "v9")
	assert_eq(SocialManager.active_visit_id, "v9", "visita so ativa apos sucesso")
	var help = await SocialManager.help_friend("host-9", "prep")
	assert_true(help.get("allowed", false))
	await SocialManager.end_visit("v9")
	assert_eq(SocialManager.active_visit_id, "", "visita encerrada no servidor")

	fake.responses["server_start_visit"] = {"ok": false, "reason": "self_visit"}
	SocialManager.active_visit_id = ""
	var failed = await SocialManager.start_visit("host-9")
	assert_eq(failed, "", "falha remota nao ativa visita")
	assert_eq(SocialManager.active_visit_id, "", "estado permanece vazio")


func test_remote_ranking_reads_rpc_not_stub() -> void:
	var fake := FakeTransport.new()
	fake.responses["server_fetch_ranking"] = [
		{"user_id": "u2", "score": 90, "rank": 1},
		{"user_id": "u1", "score": 50, "rank": 2},
	]
	fake.responses["server_my_rank"] = {"rank": 2, "score": 50}
	ServerValidation.set_fake_transport(fake)
	await RankingManager.refresh()
	assert_eq(RankingManager.ranking.size(), 2, "ranking remoto lido")
	assert_eq(RankingManager.my_rank.get("rank"), 2)
	var social_top = await SocialManager.fetch_ranking(5, 0)
	assert_eq(social_top.size(), 2, "SocialManager tambem usa o RPC")
	assert_true(fake.names().has("server_fetch_ranking"))


func test_huge_client_elapsed_does_not_raise_score_ceiling() -> void:
	ServerValidation.reset_for_tests()
	GameState.level = 1
	var res := ServerValidation.submit_score({
		"op_id": "score-huge", "score": 9999, "elapsed_seconds": 999999999.0})
	assert_false(res.get("ok", true), "tempo do cliente ignorado")
	assert_eq(res.get("reason"), "score_above_ceiling")
	assert_lt(ServerValidation.server_elapsed_seconds(), 60.0, "relogio do servidor local")


func test_sql_has_remote_guards_and_server_time() -> void:
	var sql := FileAccess.get_file_as_string("res://supabase_migration_v3.sql")
	assert_true(sql.contains("product_level_too_low"), "guarda de nivel do produto")
	assert_true(sql.contains("station_level_too_low"), "guarda de nivel da estacao")
	assert_true(sql.contains("v_op.result->>'station_level'"), "claim usa nivel do start")
	assert_true(sql.contains("server_player_state"), "tempo derivado no servidor")
	assert_true(sql.contains("server_fetch_ranking"), "ranking remoto implementado")
	assert_true(sql.contains("server_my_rank"), "posicao remota implementada")
	assert_false(sql.contains("coalesce(p_play_seconds"), "nao confia no tempo do cliente")
	var client := FileAccess.get_file_as_string("res://scripts/autoload/SupabaseClient.gd")
	assert_true(client.contains('call_rpc("server_fetch_ranking"'), "cliente busca ranking real")
	assert_true(client.contains('call_rpc("server_my_rank"'), "cliente busca posicao real")


func test_remote_claim_failure_gives_no_reward() -> void:
	var fake := FakeTransport.new()
	fake.responses["server_start_production"] = {"ok": true, "station_level": 1, "authoritative": true}
	fake.responses["server_claim_production"] = {"ok": false, "reason": "too_fast"}
	ServerValidation.set_fake_transport(fake)
	GameState.inventory = {}
	GameState.unlocked_products = ["agua_coco"]
	var st = preload("res://scripts/production/Station.gd").new()
	autofree(st)
	st.station_id = "balcao"
	st.level = 1
	var emitted: Array = []
	st.produced.connect(func(pid): emitted.append(pid))
	st.enqueue("agua_coco")
	st._process(0.01)
	await get_tree().process_frame
	await get_tree().process_frame
	var total := ServerRulesScript.production_time("agua_coco", 1, [])
	st._process(total + 0.01)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(fake.names(), ["server_start_production", "server_claim_production"])
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), 0, "claim recusado nao entrega")
	assert_true(emitted.is_empty(), "claim recusado nao emite produzido")
	assert_eq(st.current, "", "slot liberado sem recompensa")


func test_social_mutations_require_op_id_in_sql_and_client() -> void:
	var sql := FileAccess.get_file_as_string("res://supabase_migration_v3.sql")
	var client := FileAccess.get_file_as_string("res://scripts/autoload/SupabaseClient.gd")
	assert_true(sql.contains("server_end_visit(p_op_id text, p_visit_id uuid)"), "end_visit exige op_id")
	assert_eq(sql.count("server_log_rejection('visit', 'missing_op_id'"), 2,
		"start e end de visita exigem op_id")
	assert_true(client.contains('"p_op_id": op_id, "p_visit_id": visit_id'), "cliente envia op_id")
	for fn in ["server_start_visit", "server_end_visit", "server_record_help"]:
		assert_true(client.contains('call_rpc("%s"' % fn), "mutacao social %s via RPC" % fn)
