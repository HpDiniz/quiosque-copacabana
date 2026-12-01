extends Node
# RankingManager: fetch ranking, my position, refresh, server-validated score.

var ranking: Array = []
var my_rank: Dictionary = {}
var refresh_timer: Timer

func _ready() -> void:
	refresh_timer = Timer.new()
	refresh_timer.wait_time = 300.0
	refresh_timer.autostart = true
	refresh_timer.timeout.connect(refresh)
	add_child(refresh_timer)

func refresh() -> void:
	if ServerValidation.is_remote():
		ranking = await ServerValidation.fetch_ranking_remote(50, 0)
		my_rank = await ServerValidation.fetch_my_rank_remote()
	else:
		ranking = ServerValidation.fetch_ranking(50, 0)
		my_rank = ServerValidation.fetch_my_rank()

func get_top(n: int) -> Array:
	return ranking.slice(0, n)

func submit_score(score: int, elapsed_seconds: float = 0.0) -> Dictionary:
	var op := "score_%s_%d" % [GameState.player_id, Time.get_ticks_usec()]
	var req := {
		"op_id": op,
		"score": score,
		"elapsed_seconds": elapsed_seconds,
	}
	var res: Dictionary
	if ServerValidation.is_remote():
		res = await ServerValidation.submit_score_remote(req)
	else:
		res = ServerValidation.submit_score(req)
	await refresh()
	return res
