extends GutTest
# P4a — Player avatar: reusable scene, expressions, Profile usage and persistence.

const AvatarScene = preload("res://scenes/player/PlayerAvatar.tscn")
const AvatarScript = preload("res://scripts/player/PlayerAvatar.gd")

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
	GameState.avatar_variant = "local"
	GameState.avatar_state = "neutral"
	GameState.coins = 100
	GameState.xp = 0
	GameState.level = 1


func after_each() -> void:
	GameState.apply_state(_snapshot.duplicate(true))
	AudioManager.shutdown()


func _spawn_avatar() -> Control:
	var avatar = AvatarScene.instantiate()
	add_child_autofree(avatar)
	await get_tree().process_frame
	return avatar


# --- scene and frames -----------------------------------------------------

func test_avatar_scene_has_six_frames_of_32x32() -> void:
	var avatar = await _spawn_avatar()
	assert_eq(avatar.VARIANTS.size(), 2, "duas variantes reaproveitadas")
	assert_eq(avatar.EXPRESSIONS.size(), 3, "tres expressoes")
	assert_eq(avatar.FRAME_SIZE, 32, "base 32x32")
	assert_eq(avatar.frame_rect().size, Vector2(32, 32), "quadro 32x32")
	for vi in avatar.VARIANTS.size():
		for ei in avatar.EXPRESSIONS.size():
			avatar.variant = avatar.VARIANTS[vi]
			avatar.expression = avatar.EXPRESSIONS[ei]
			assert_eq(avatar.frame_index(), vi * 3 + ei, "indice do quadro")
			assert_eq(avatar.frame_rect().position.x, (vi * 3 + ei) * 32, "recorte alinhado")


func test_avatar_is_crisp_64x64_by_default() -> void:
	var avatar = await _spawn_avatar()
	assert_eq(avatar.display_size, 64, "64x64 no perfil")
	assert_eq(avatar.custom_minimum_size, Vector2(64, 64))
	var sprite = avatar.get_node("Sprite") as TextureRect
	assert_eq(sprite.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST, "pixel-crisp sem filtro")
	assert_eq((sprite.texture as AtlasTexture).atlas.get_size(), Vector2(192, 32), "folha 192x32")


# --- expressions and real state transitions --------------------------------

func test_three_expressions_switch_and_emit() -> void:
	var avatar = await _spawn_avatar()
	var seen: Array = []
	GameState.avatar_changed.connect(func(v, e): seen.append(e))
	for state in ["happy", "thinking", "neutral"]:
		assert_true(GameState.set_avatar_state(state), "estado %s aceito" % state)
		assert_eq(avatar.expression, state, "avatar reflete %s" % state)
	assert_eq(seen, ["happy", "thinking", "neutral"], "sinais de estado emitidos")


func test_unknown_state_and_variant_are_rejected() -> void:
	assert_false(GameState.set_avatar_state("angry"), "estado invalido rejeitado")
	assert_false(GameState.set_avatar_variant("alien"), "variante invalida rejeitada")
	assert_eq(GameState.avatar_state, "neutral")
	assert_eq(GameState.avatar_variant, "local")


func test_variant_selection_switches_frames() -> void:
	var avatar = await _spawn_avatar()
	assert_true(GameState.set_avatar_variant("tourist"), "turista aceito")
	assert_eq(avatar.variant, "tourist", "avatar usa a variante")
	assert_eq(avatar.frame_index(), 3, "quadro do turista neutro")
	assert_true(GameState.set_avatar_variant("local"))
	assert_eq(avatar.frame_index(), 0, "volta ao local neutro")


func test_sale_celebrates_and_timer_returns_to_neutral() -> void:
	GameState.celebrate_avatar(0.1)
	assert_eq(GameState.avatar_state, "happy", "venda deixa feliz")
	await get_tree().create_timer(0.25).timeout
	assert_eq(GameState.avatar_state, "neutral", "volta ao neutro sem clientes")


func test_real_game_events_drive_the_expressions() -> void:
	var main = load("res://scenes/Main.tscn").instantiate()
	add_child_autofree(main)
	await get_tree().process_frame
	assert_eq(GameState.avatar_state, "neutral", "comeca neutro")
	GameState.unlocked_products = ["agua_coco"]
	main._spawn_customer()
	await get_tree().process_frame
	assert_eq(GameState.avatar_state, "thinking", "cliente na fila deixa pensativo")
	main._on_customer_served()
	assert_eq(GameState.avatar_state, "happy", "venda deixa feliz")
	main._on_customer_left()
	assert_eq(GameState.avatar_state, "neutral", "cliente perdido volta ao neutro")


# --- real use in Profile and HUD -------------------------------------------

func test_profile_header_uses_avatar_64() -> void:
	var main = load("res://scenes/Main.tscn").instantiate()
	add_child_autofree(main)
	await get_tree().process_frame
	main._open_dialog("Profile")
	await get_tree().process_frame
	var dlg = main.dialog_instances.get("Profile")
	assert_not_null(dlg, "perfil aberto")
	var avatar = dlg.find_child("PlayerAvatar", true, false)
	assert_not_null(avatar, "avatar real no cabecalho do perfil")
	assert_eq(avatar.display_size, 64, "avatar 64x64 no perfil")
	var sprite = avatar.get_node("Sprite") as TextureRect
	assert_eq(sprite.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST, "pixel-crisp no perfil")


func test_hud_shows_small_avatar_without_duplicate_ui() -> void:
	var main = load("res://scenes/Main.tscn").instantiate()
	add_child_autofree(main)
	await get_tree().process_frame
	var hud_avatar = main.get_node("UI/HUD/Avatar")
	assert_not_null(hud_avatar, "avatar no canto da HUD")
	assert_eq(hud_avatar.display_size, 32, "versao compacta na HUD")
	assert_eq(main.get_node("UI/HUD").get_child_count(), 5, "HUD ganha um unico avatar")


# --- persistence -----------------------------------------------------------

func test_avatar_persists_across_save_and_restore() -> void:
	GameState.set_avatar_variant("tourist")
	GameState.set_avatar_state("thinking")
	SaveManager.force_save()
	# wipe in memory and reload from disk
	GameState.avatar_variant = "local"
	GameState.avatar_state = "neutral"
	GameState.load_local()
	assert_eq(GameState.avatar_variant, "tourist", "variante persistida")
	assert_eq(GameState.avatar_state, "thinking", "estado persistido")
	var avatar = await _spawn_avatar()
	assert_eq(avatar.variant, "tourist", "avatar restaurado usa a variante salva")
	assert_eq(avatar.expression, "thinking", "avatar restaurado usa a expressao salva")
