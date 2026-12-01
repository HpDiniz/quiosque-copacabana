extends RefCounted
# OfflineRules — pure rules for offline production and clock reconciliation.
# No node access, no I/O: safe to unit test and to mirror on the server.

const MAX_OFFLINE_SECONDS := 7200.0      # 2 h of offline progress per claim
const MAX_OFFLINE_CLAIMS := 8            # hard cap of operations per reconnect
const CLOCK_BACKWARD_TOLERANCE := 5.0    # a wall clock that moves back is suspicious
const CLOCK_FORWARD_MARGIN := 60.0       # forward jumps beyond the cap are capped


static func clamp_elapsed(seconds: float) -> float:
	return clampf(seconds, 0.0, MAX_OFFLINE_SECONDS)


# Reconcile the elapsed time of an in-flight production operation.
# `mono_delta` is Time.get_ticks_msec() based, valid only while the process
# stayed alive; `started_unix` is the wall clock persisted with the operation.
# Returns { elapsed, anomaly, wall_delta, capped }.
static func reconcile_elapsed(now_unix: float, started_unix: float,
		mono_delta: float, same_session: bool) -> Dictionary:
	var wall_delta := now_unix - started_unix
	var anomaly := ""
	var elapsed := 0.0

	if same_session and mono_delta >= 0.0:
		# Monotonic time is the source of truth while the app stays open.
		elapsed = mono_delta
		if wall_delta + CLOCK_BACKWARD_TOLERANCE < mono_delta:
			anomaly = "clock_backward"
	elif wall_delta < 0.0:
		# The wall clock moved back past the start: no offline progress.
		elapsed = 0.0
		anomaly = "clock_backward"
	else:
		elapsed = wall_delta

	var capped := false
	if elapsed > MAX_OFFLINE_SECONDS:
		elapsed = MAX_OFFLINE_SECONDS
		capped = true
		if anomaly == "":
			anomaly = "clock_forward_capped"
	if wall_delta > MAX_OFFLINE_SECONDS + CLOCK_FORWARD_MARGIN and anomaly == "":
		anomaly = "clock_forward_capped"

	return {
		"elapsed": clampf(elapsed, 0.0, MAX_OFFLINE_SECONDS),
		"wall_delta": wall_delta,
		"capped": capped,
		"anomaly": anomaly,
	}


static func can_queue(queue_size: int) -> bool:
	return queue_size < MAX_OFFLINE_CLAIMS


static func op_id_is_valid(op_id: String) -> bool:
	if op_id.length() < 8 or op_id.length() > 128:
		return false
	for c in op_id:
		var ok := (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") \
			or (c >= "0" and c <= "9") or c == "_" or c == "-"
		if not ok:
			return false
	return true


static func unique_op_id(kind: String, owner: String, seq: int, nonce: int) -> String:
	var clean_owner := ""
	for c in owner:
		if (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9") or c == "-":
			clean_owner += c
	if clean_owner == "":
		clean_owner = "local"
	var base := "%s_%s_%d_%d_%d" % [kind, clean_owner, seq, nonce, Time.get_ticks_usec()]
	return base.left(120)
