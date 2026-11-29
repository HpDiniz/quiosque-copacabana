extends Node
# SocialManager: friends, requests, visits, help, ranking (cache + signals).

signal friend_request_received(req: Dictionary)
signal friend_accepted(friend_id: String)
signal visit_started(visit_id: String, host_id: String)
signal help_received(host_id: String, action_type: String)

var friends: Array = []
var pending_incoming: Array = []
var pending_outgoing: Array = []

func search_players(q: String) -> Array:
	# remote: SupabaseClient.search_players; local: empty
	return []

func send_friend_request(to_id: String) -> void:
	pass

func accept_friend_request(req_id: String) -> void:
	pass

func reject_friend_request(req_id: String) -> void:
	pass

func remove_friend(friend_id: String) -> void:
	friends = friends.filter(func(f): return f.get("id","") != friend_id)

func list_friends() -> Array:
	return friends

func list_pending(incoming: bool) -> Array:
	return pending_incoming if incoming else pending_outgoing

func start_visit(host_id: String) -> String:
	var vid := "visit_%d" % Time.get_ticks_msec()
	visit_started.emit(vid, host_id)
	return vid

func end_visit(visit_id: String) -> void:
	pass

func fetch_visited_kiosk(host_id: String) -> Dictionary:
	return {}

func help_friend(host_id: String, action_type: String) -> Dictionary:
	return {"allowed": true, "cooldown_remaining_sec": 0, "effect": {}}

func fetch_ranking(limit: int, offset: int) -> Array:
	return []

func fetch_my_rank() -> Dictionary:
	return {"rank": 0, "score": 0}
