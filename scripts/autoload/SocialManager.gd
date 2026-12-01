extends Node
# SocialManager: friends, requests, visits, help, ranking (cache + signals).
# Visits/help are validated by ServerValidation (local mock or remote RPC).

signal friend_request_received(req: Dictionary)
signal friend_accepted(friend_id: String)
signal visit_started(visit_id: String, host_id: String)
signal help_received(host_id: String, action_type: String)

var friends: Array = []
var pending_incoming: Array = []
var pending_outgoing: Array = []
var active_visit_id: String = ""
var active_host_id: String = ""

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
	var op := "visit_%s_%d" % [host_id, Time.get_ticks_usec()]
	var res: Dictionary
	if ServerValidation.is_remote():
		res = await ServerValidation.start_visit_remote(host_id, op)
	else:
		res = ServerValidation.start_visit(host_id, op)
	if not bool(res.get("ok", false)):
		return ""
	active_visit_id = str(res.get("visit_id", ""))
	active_host_id = host_id
	visit_started.emit(active_visit_id, host_id)
	return active_visit_id

func end_visit(visit_id: String) -> void:
	var res: Dictionary
	if ServerValidation.is_remote():
		var op := "visit_end_%s_%d" % [visit_id, Time.get_ticks_usec()]
		res = await ServerValidation.end_visit_remote(visit_id, op)
	else:
		res = ServerValidation.end_visit(visit_id)
	if bool(res.get("ok", false)):
		active_visit_id = ""
		active_host_id = ""

func fetch_visited_kiosk(host_id: String) -> Dictionary:
	return {}

func help_friend(host_id: String, action_type: String) -> Dictionary:
	var op := "help_%s_%s_%d" % [host_id, action_type, Time.get_ticks_usec()]
	var res: Dictionary
	if ServerValidation.is_remote():
		res = await ServerValidation.help_friend_remote(host_id, action_type, op)
	else:
		res = ServerValidation.help_friend(host_id, action_type, op)
	if bool(res.get("allowed", false)):
		help_received.emit(host_id, action_type)
	return res

func fetch_ranking(limit: int, offset: int) -> Array:
	if ServerValidation.is_remote():
		return await ServerValidation.fetch_ranking_remote(limit, offset)
	return ServerValidation.fetch_ranking(limit, offset)

func fetch_my_rank() -> Dictionary:
	if ServerValidation.is_remote():
		return await ServerValidation.fetch_my_rank_remote()
	return ServerValidation.fetch_my_rank()
