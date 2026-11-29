extends Node
# RankingManager: fetch ranking, my position, refresh.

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
	ranking = SupabaseClient.fetch_ranking(50, 0) if false else []
	my_rank = SupabaseClient.fetch_my_rank() if false else {}

func get_top(n: int) -> Array:
	return ranking.slice(0, n)
