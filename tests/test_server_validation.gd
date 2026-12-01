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
