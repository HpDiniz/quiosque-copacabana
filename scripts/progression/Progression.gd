extends Node
# Progression helpers (static-ish, uses Content).

const MAX_LEVEL := 50

static func xp_for_level(l: int) -> int:
	# cumulative xp needed to reach level l
	if l <= 1: return 0
	return int(100 * pow(l - 1, 1.6))

static func level_for_xp(xp: int) -> int:
	var l := 1
	while l < MAX_LEVEL and xp >= xp_for_level(l + 1):
		l += 1
	return l
