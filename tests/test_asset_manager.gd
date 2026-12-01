extends GutTest
# P2 — Asset Manager: domain rules (GameState) and real UI path.

const AssetManagerScript = preload("res://scripts/ui/AssetManager.gd")

var _snapshot: Dictionary
var _save_backup: String = ""
var _save_existed: bool = false


func before_all() -> void:
	_save_existed = FileAccess.file_exists(GameState.SAVE_PATH)
	if _save_existed:
		var f := FileAccess.open(GameState.SAVE_PATH, FileAccess.READ)
		if f:
			_save_backup = f.get_as_text()
			f.close()


func after_all() -> void:
	if _save_existed:
		var f := FileAccess.open(GameState.SAVE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(_save_backup)
			f.close()
	elif FileAccess.file_exists(GameState.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GameState.SAVE_PATH))
	AudioManager.shutdown()


func before_each() -> void:
	_snapshot = GameState.get_state_dict().duplicate(true)
	GameState.coins = 1000
	GameState.xp = 0
	GameState.level = 1
	GameState.inventory = {"agua_coco": 2, "acai": 1}
	GameState.unlocked_products = ["agua_coco", "acai"]
	GameState.unlocked_stations = ["balcao"]
	GameState.stations = {"balcao": {"level": 1, "queue": []}}
	GameState.purchased_upgrades = []
	GameState.equipped_assets = {}


func after_each() -> void:
	GameState.apply_state(_snapshot.duplicate(true))
	AudioManager.shutdown()


func _spawn() -> Node:
	var ui = AssetManagerScript.new()
	add_child_autofree(ui)
	await get_tree().process_frame
	return ui


# --- domain (single source of truth) -------------------------------------

func test_station_upgrade_debits_and_levels() -> void:
	GameState.coins = 1000
	var cost := GameState.station_upgrade_cost("balcao")
	assert_gt(cost, 0, "custo de melhoria definido")
	assert_true(GameState.upgrade_station("balcao"), "melhoria aplicada")
	assert_eq(GameState.coins, 1000 - cost, "saldo debitado")
	assert_eq(GameState.station_level("balcao"), 2, "nivel incrementado")


func test_station_upgrade_blocked_without_coins() -> void:
	GameState.coins = 0
	assert_false(GameState.can_upgrade_station("balcao"))
	assert_false(GameState.upgrade_station("balcao"), "sem saldo nao melhora")
	assert_eq(GameState.coins, 0)
	assert_eq(GameState.station_level("balcao"), 1)


func test_upgrade_purchase_and_equip_rules() -> void:
	GameState.coins = 1000
	assert_false(GameState.has_upgrade("velocidade"))
	assert_true(GameState.purchase_upgrade("velocidade"))
	assert_true(GameState.has_upgrade("velocidade"))
	assert_false(GameState.purchase_upgrade("velocidade"), "nao compra duas vezes")
	assert_true(GameState.equip_asset("upgrade", "velocidade"))
	assert_true(GameState.is_asset_equipped("upgrade", "velocidade"))
	assert_false(GameState.equip_asset("equipment", "cozinha9"), "equipamento inexistente")


func test_use_inventory_consumes_and_rewards_xp() -> void:
	GameState.xp = 0
	var before := int(GameState.inventory.get("agua_coco", 0))
	assert_true(GameState.use_inventory_item("agua_coco"))
	assert_eq(int(GameState.inventory.get("agua_coco", 0)), before - 1)
	assert_gt(GameState.xp, 0, "uso concede XP")


func test_equipped_state_survives_save_restore() -> void:
	GameState.coins = 1000
	assert_true(GameState.equip_asset("equipment", "balcao"))
	assert_true(GameState.purchase_upgrade("velocidade"))
	var saved := GameState.get_state_dict()
	GameState.equipped_assets = {}
	GameState.purchased_upgrades = []
	GameState.apply_state(saved)
	assert_true(GameState.is_asset_equipped("equipment", "balcao"))
	assert_true(GameState.has_upgrade("velocidade"))


# --- UI ----------------------------------------------------------------

func test_open_and_close_modal() -> void:
	var ui = await _spawn()
	ui.open_manager()
	await get_tree().process_frame
	assert_true(ui.visible, "modal abre")
	assert_not_null(ui.find_child("AssetList", true, false), "lista existe")
	ui.cancel_and_close()
	await get_tree().process_frame
	assert_false(ui.visible, "cancelar fecha")


func test_lists_real_state_and_details() -> void:
	var ui = await _spawn()
	ui.open_manager()
	await get_tree().process_frame
	ui.select_category("stock")
	await get_tree().process_frame
	ui.select_asset("stock", "agua_coco")
	await get_tree().process_frame
	var item = ui._find_item(ui._items_for("stock"), "agua_coco")
	assert_eq(int(item.get("quantity", -1)), 2, "quantidade real do inventario")
	var detail = ui.find_child("DetailTitle", true, false)
	assert_eq(detail.text, "Água de Coco")
	assert_eq(ui.find_child("LevelLabel", true, false).text, "Nível 1", "nivel real no topo")
	assert_eq(ui.find_child("XpLabel", true, false).text, "XP 0", "xp real no topo")
	var preview_panel = ui.find_child("PreviewPanel", true, false)
	assert_not_null(preview_panel, "previa com painel turquesa")
	assert_eq(preview_panel.custom_minimum_size, Vector2(400, 400), "previa 400x400")


func test_card_and_use_button_path() -> void:
	var ui = await _spawn()
	ui.open_manager()
	ui.select_category("stock")
	await get_tree().process_frame
	var card = ui.find_child("Card_stock_acai", true, false)
	assert_not_null(card, "cartao de estoque existe")
	card.pressed.emit()
	await get_tree().process_frame
	var use = ui.find_child("UseButton", true, false)
	assert_false(use.disabled, "usar habilitado com estoque")
	use.pressed.emit()
	await get_tree().process_frame
	assert_eq(int(GameState.inventory.get("acai", 0)), 0, "usar consumiu 1")


func test_equip_apply_path_via_buttons() -> void:
	var ui = await _spawn()
	ui.open_manager()
	ui.select_asset("equipment", "balcao")
	await get_tree().process_frame
	ui.find_child("UseButton", true, false).pressed.emit()
	await get_tree().process_frame
	assert_eq(str(ui.pending_equip().get("id", "")), "balcao")
	var panel = ui.find_child("UpgradePanel", true, false)
	assert_not_null(panel, "painel de melhoria separado")
	assert_true(panel.visible, "painel visivel para equipamento")
	assert_eq(ui.find_child("UpgradeLevelLabel", true, false).text, "Nível atual: 1")
	ui.find_child("ApplyButton", true, false).pressed.emit()
	await get_tree().process_frame
	assert_true(GameState.is_asset_equipped("equipment", "balcao"))
	assert_false(ui.visible, "aplicar fecha")


func test_close_button_cancels_pending_equip() -> void:
	var ui = await _spawn()
	ui.open_manager()
	ui.select_asset("equipment", "balcao")
	await get_tree().process_frame
	ui.find_child("UseButton", true, false).pressed.emit()
	await get_tree().process_frame
	assert_false(ui.pending_equip().is_empty(), "equipar prepara alteracao")
	ui.find_child("CloseButton", true, false).pressed.emit()
	await get_tree().process_frame
	assert_true(ui.pending_equip().is_empty(), "X descarta alteracao pendente")
	assert_false(ui.visible, "X fecha")
	assert_false(GameState.is_asset_equipped("equipment", "balcao"), "X nao aplica")


func test_upgrade_button_disabled_without_coins() -> void:
	GameState.coins = 0
	var ui = await _spawn()
	ui.open_manager()
	ui.select_asset("upgrade", "velocidade")
	await get_tree().process_frame
	var upgrade = ui.find_child("UpgradeButton", true, false)
	assert_true(upgrade.disabled, "sem moedas desabilita melhoria")


func test_main_button_opens_asset_manager() -> void:
	var main = load("res://scenes/Main.tscn").instantiate()
	add_child_autofree(main)
	await get_tree().process_frame
	var btn = main.find_child("BtnAssets", true, false)
	assert_not_null(btn, "botao Gerenciar no menu")
	btn.pressed.emit()
	await get_tree().process_frame
	var dlg = main.dialog_instances.get("AssetManager")
	assert_not_null(dlg, "dialogo instanciado pelo botao real")
	assert_true(dlg.visible, "modal visivel pelo caminho real")
	assert_true(String(dlg.scene_file_path).ends_with("AssetManager.tscn"), "cena propria da spec usada")
