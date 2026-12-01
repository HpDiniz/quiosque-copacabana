extends GutTest
# P4d — kiosk construction/expansion: catalog, prerequisites, preview+confirm,
# real application, persistence, server validation and idempotency.

const ServerRulesScript = preload("res://scripts/server/ServerRules.gd")

var _snapshot: Dictionary


func before_each() -> void:
	_snapshot = GameState.get_state_dict().duplicate(true)
	ServerValidation.reset_for_tests()
	GameState.player_id = "player-1"
	GameState.display_name = "Teste"
	GameState.coins = 1000
	GameState.xp = 0
	GameState.level = 5
	GameState.inventory = {}
	GameState.unlocked_products = ["agua_coco"]
	GameState.unlocked_stations = ["balcao", "cozinha1"]
	GameState.stations = {"balcao": {"level": 1, "queue": []}, "cozinha1": {"level": 1, "queue": []}}
	GameState.purchased_upgrades = []
	GameState.expansions = []
	GameState.expansion_bought = false


func after_each() -> void:
	ServerValidation.reset_for_tests()
	GameState.apply_state(_snapshot.duplicate(true))
	AudioManager.shutdown()


func _req(expansion_id: String, cost: int = -1, op: String = "") -> Dictionary:
	var e := Content.find_expansion(expansion_id)
	var claimed := cost if cost >= 0 else int(e.get("cost", 0))
	return {
		"op_id": op if op != "" else "exp_%s_%d" % [expansion_id, Time.get_ticks_usec()],
		"expansion_id": expansion_id,
		"claimed_cost": claimed,
	}


# --- catalog -------------------------------------------------------------

func test_catalog_has_costs_prerequisites_and_capacity() -> void:
	assert_eq(Content.expansions.size(), 3)
	for e in Content.expansions:
		assert_gt(int(e.get("cost", 0)), 0, "%s tem custo" % str(e.get("id")))
		assert_true(int(e.get("capacity", 0)) >= 0)
		for req in e.get("requires", []):
			assert_false(Content.find_expansion(str(req)).is_empty(),
				"prerequisito %s existe" % str(req))


func test_server_rules_mirror_the_catalog() -> void:
	for e in Content.expansions:
		var id := str(e.get("id", ""))
		var rule := ServerRulesScript.expansion(id)
		assert_false(rule.is_empty(), "regra para %s" % id)
		assert_eq(int(rule["cost"]), int(e["cost"]), "custo igual em %s" % id)
		assert_eq(int(rule["min_level"]), int(e["min_level"]))
		assert_eq(int(rule["capacity"]), int(e["capacity"]))


# --- purchases -----------------------------------------------------------

func test_valid_purchase_applies_real_capacity() -> void:
	assert_eq(GameState.max_customers(), 4)
	var res := ServerValidation.purchase_expansion(_req("salao"))
	assert_true(res.get("ok", false), "compra valida")
	assert_eq(GameState.coins, 700, "custo debitado")
	assert_true(GameState.has_expansion("salao"))
	assert_true(GameState.expansion_bought, "flag legada sincronizada")
	assert_eq(GameState.max_customers(), 6, "capacidade real aumentou")
	assert_false(bool(res.get("authoritative", true)), "mock local nao e autoritativo")


func test_purchase_of_station_expansion_unlocks_and_creates_it() -> void:
	ServerValidation.purchase_expansion(_req("salao"))
	GameState.coins = 1000
	var res := ServerValidation.purchase_expansion(_req("cozinha_extra"))
	assert_true(res.get("ok", false))
	assert_true(GameState.unlocked_stations.has("cozinha4"), "estacao liberada")
	assert_true(GameState.stations.has("cozinha4"), "estacao criada")
	assert_eq(GameState.station_level("cozinha4"), 1)
	assert_eq(GameState.max_customers(), 7)


func test_insufficient_balance_is_rejected() -> void:
	GameState.coins = 100
	var res := ServerValidation.purchase_expansion(_req("salao"))
	assert_false(res.get("ok", true))
	assert_eq(res.get("reason"), "insufficient_balance")
	assert_eq(GameState.coins, 100)
	assert_eq(GameState.expansions.size(), 0)


func test_tampered_cost_is_rejected() -> void:
	var res := ServerValidation.purchase_expansion(_req("salao", 1))
	assert_false(res.get("ok", true))
	assert_eq(res.get("reason"), "cost_mismatch")
	assert_eq(GameState.coins, 1000, "nada debitado")


func test_missing_prerequisite_is_rejected() -> void:
	GameState.level = 5
	var res := ServerValidation.purchase_expansion(_req("cozinha_extra"))
	assert_false(res.get("ok", true))
	assert_eq(res.get("reason"), "prerequisite_missing")
	assert_false(GameState.unlocked_stations.has("cozinha4"))


func test_level_requirement_is_enforced() -> void:
	ServerValidation.purchase_expansion(_req("salao"))
	GameState.level = 1
	var res := ServerValidation.purchase_expansion(_req("varanda"))
	assert_false(res.get("ok", true))
	assert_eq(res.get("reason"), "level_too_low")
	assert_eq(GameState.coins, 700, "nada debitado")


func test_replay_is_idempotent_and_double_buy_is_blocked() -> void:
	var first := ServerValidation.purchase_expansion(_req("salao", -1, "exp-fixed"))
	assert_true(first.get("ok", false))
	var replay := ServerValidation.purchase_expansion(_req("salao", -1, "exp-fixed"))
	assert_true(replay.get("ok", false))
	assert_true(bool(replay.get("duplicate", false)), "replay marcado")
	assert_eq(GameState.coins, 700, "replay nao cobra de novo")
	assert_eq(GameState.expansions.count("salao"), 1)
	var again := ServerValidation.purchase_expansion(_req("salao", -1, "exp-other"))
	assert_false(again.get("ok", true))
	assert_eq(again.get("reason"), "already_owned")
	assert_eq(GameState.coins, 700)


func test_unknown_expansion_is_rejected() -> void:
	var res := ServerValidation.purchase_expansion({
		"op_id": "exp-unknown", "expansion_id": "piscina", "claimed_cost": 100})
	assert_false(res.get("ok", true))
	assert_eq(res.get("reason"), "unknown_expansion")


# --- persistence ---------------------------------------------------------

func test_expansions_survive_save_and_reload() -> void:
	ServerValidation.purchase_expansion(_req("salao"))
	var saved := JSON.stringify(GameState.get_state_dict())
	GameState.expansions = []
	GameState.expansion_bought = false
	GameState.apply_state(JSON.parse_string(saved))
	assert_true(GameState.has_expansion("salao"), "expansao persistida")
	assert_true(GameState.expansion_bought)
	assert_eq(GameState.max_customers(), 6)


func test_legacy_expansion_flag_migrates_to_catalog() -> void:
	var legacy := GameState.get_state_dict().duplicate(true)
	legacy.erase("expansions")
	legacy["expansion_bought"] = true
	GameState.apply_state(legacy)
	assert_true(GameState.has_expansion("salao"), "save antigo vira salao")


# --- remote path ---------------------------------------------------------

class FakeTransport extends RefCounted:
	var calls: Array = []
	var responses: Dictionary = {}

	func call_rpc(function_name: String, payload: Dictionary) -> Variant:
		calls.append({"name": function_name, "payload": payload})
		return responses.get(function_name, {"ok": false, "reason": "no_response"})


func test_remote_purchase_applies_authoritative_state() -> void:
	var fake := FakeTransport.new()
	fake.responses["server_purchase_expansion"] = {
		"ok": true, "duplicate": false, "expansion_id": "salao",
		"coins": 640, "capacity": 6, "authoritative": true}
	ServerValidation.set_fake_transport(fake)
	var res: Dictionary = await ServerValidation.purchase_expansion_remote(_req("salao"))
	assert_true(res.get("ok", false))
	assert_eq(GameState.coins, 640, "saldo absoluto do servidor")
	assert_true(GameState.has_expansion("salao"), "expansao aplicada")
	assert_eq(fake.calls[0]["payload"]["p_claimed_cost"], 300)
	var sent: Dictionary = fake.calls[0]["payload"]
	assert_eq(sent["p_expansion_id"], "salao")
	assert_true(str(sent["p_op_id"]).length() >= 8)


func test_remote_rejection_changes_nothing() -> void:
	var fake := FakeTransport.new()
	fake.responses["server_purchase_expansion"] = {"ok": false, "reason": "insufficient_balance"}
	ServerValidation.set_fake_transport(fake)
	var res: Dictionary = await ServerValidation.purchase_expansion_remote(_req("salao"))
	assert_false(res.get("ok", true))
	assert_eq(res.get("reason"), "insufficient_balance")
	assert_eq(GameState.coins, 1000)
	assert_false(GameState.has_expansion("salao"))


# --- real button paths ---------------------------------------------------

func test_asset_manager_requires_confirmation_then_buys() -> void:
	var ui = load("res://scripts/ui/AssetManager.gd").new()
	add_child_autofree(ui)
	ui.select_category("expansion")
	ui.select_asset("expansion", "salao")
	assert_eq(ui._selected_id, "salao")
	await ui._on_upgrade()
	assert_eq(GameState.coins, 1000, "primeiro toque e so pre-visualizacao")
	assert_false(GameState.has_expansion("salao"))
	await ui._on_upgrade()
	assert_eq(GameState.coins, 700, "segundo toque confirma")
	assert_true(GameState.has_expansion("salao"))


func test_shop_two_touch_flow_builds_extension() -> void:
	var shop = load("res://scripts/ui/Shop.gd").new()
	add_child_autofree(shop)
	var expansion := Content.find_expansion("salao")
	var btn := Button.new()
	add_child_autofree(btn)
	shop._buy_expansion(expansion, btn)
	assert_eq(GameState.coins, 1000, "sem compra no primeiro toque")
	shop._buy_expansion(expansion, btn)
	assert_eq(GameState.coins, 700)
	assert_true(GameState.has_expansion("salao"))


# --- client/SQL alignment ----------------------------------------------

func test_sql_and_client_define_expansion_purchase() -> void:
	var sql := FileAccess.get_file_as_string("res://supabase_migration_v3.sql")
	var client := FileAccess.get_file_as_string("res://scripts/autoload/SupabaseClient.gd")
	assert_true(sql.contains("create table if not exists public.server_expansions"))
	assert_true(sql.contains("function public.server_purchase_expansion("))
	assert_true(sql.contains("p_op_id text,"))
	assert_true(sql.contains("p_expansion_id text,"))
	assert_true(sql.contains("p_claimed_cost int"))
	for guard in ["unknown_expansion", "already_owned", "level_too_low",
			"prerequisite_missing", "cost_mismatch", "insufficient_balance"]:
		assert_true(sql.contains(guard), "guard %s no SQL" % guard)
	assert_true(sql.contains("'{expansions}'"), "expansoes gravadas no save")
	assert_true(client.contains('call_rpc("server_purchase_expansion"'), "cliente usa RPC")
	assert_true(client.contains("purchase_expansion_rpc"), "wrapper do cliente")


func test_expansion_is_rejected_without_debug_mock_permission() -> void:
	# The local mock is only valid in editor/debug builds; this run is debug.
	assert_true(ServerValidation.local_mock_allowed())
	var text := FileAccess.get_file_as_string("res://scripts/autoload/ServerValidation.gd")
	assert_true(text.contains('"expansion", "server_validation_required"'),
		"release sem servidor nao compra ampliacao")


func test_shop_remote_buys_through_rpc_and_applies_server_state() -> void:
	var fake := FakeTransport.new()
	fake.responses["server_purchase_expansion"] = {
		"ok": true, "duplicate": false, "expansion_id": "salao",
		"coins": 640, "capacity": 6, "authoritative": true}
	ServerValidation.set_fake_transport(fake)
	var shop = load("res://scripts/ui/Shop.gd").new()
	add_child_autofree(shop)
	var expansion := Content.find_expansion("salao")
	var btn := Button.new()
	add_child_autofree(btn)
	await shop._buy_expansion(expansion, btn)
	assert_eq(fake.calls.size(), 0, "primeiro toque e so pre-visualizacao")
	assert_eq(GameState.coins, 1000)
	await shop._buy_expansion(expansion, btn)
	assert_eq(fake.calls.size(), 1, "REMOTE usa a RPC")
	assert_eq(fake.calls[0]["name"], "server_purchase_expansion")
	assert_eq(fake.calls[0]["payload"]["p_expansion_id"], "salao")
	assert_eq(fake.calls[0]["payload"]["p_claimed_cost"], 300)
	assert_eq(GameState.coins, 640, "saldo absoluto do servidor")
	assert_true(GameState.has_expansion("salao"), "aplicada apos ok")
	assert_eq(GameState.max_customers(), 6)
	assert_true(btn.disabled, "botao marcado como construido")


func test_shop_remote_rejection_marks_nothing() -> void:
	var fake := FakeTransport.new()
	fake.responses["server_purchase_expansion"] = {"ok": false, "reason": "insufficient_balance"}
	ServerValidation.set_fake_transport(fake)
	var shop = load("res://scripts/ui/Shop.gd").new()
	add_child_autofree(shop)
	var expansion := Content.find_expansion("salao")
	var btn := Button.new()
	add_child_autofree(btn)
	await shop._buy_expansion(expansion, btn)
	await shop._buy_expansion(expansion, btn)
	assert_eq(fake.calls.size(), 1)
	assert_eq(GameState.coins, 1000, "nada debitado")
	assert_false(GameState.has_expansion("salao"))
	assert_false(btn.disabled, "nao marca construida")


func test_shop_legacy_expand_uses_remote_when_configured() -> void:
	var fake := FakeTransport.new()
	fake.responses["server_purchase_expansion"] = {
		"ok": true, "duplicate": false, "expansion_id": "salao",
		"coins": 700, "capacity": 6, "authoritative": true}
	ServerValidation.set_fake_transport(fake)
	var shop = load("res://scripts/ui/Shop.gd").new()
	add_child_autofree(shop)
	var btn := Button.new()
	add_child_autofree(btn)
	await shop._expand(btn)
	assert_eq(fake.calls.size(), 1, "fluxo legado tambem usa a RPC")
	assert_eq(GameState.coins, 700)
	assert_true(GameState.has_expansion("salao"))
	assert_true(btn.disabled)


func test_sql_expansion_reserves_op_and_rejects_foreign_owner() -> void:
	var sql := FileAccess.get_file_as_string("res://supabase_migration_v3.sql")
	assert_true(sql.contains("v_inserted boolean := false"), "flag de reserva")
	assert_true(sql.contains("returning true into v_inserted"), "reserva com returning")
	assert_true(sql.contains("'expansion', 'op_owner_mismatch'"), "log de dono estranho")
	assert_true(sql.contains("'reason', 'op_owner_mismatch'"), "rejeita dono estranho")
	assert_true(sql.contains("update public.server_operations\n  set result = v_result\n  where op_id = p_op_id and user_id = v_uid and kind = 'expansion'"),
		"grava resultado na reserva")
