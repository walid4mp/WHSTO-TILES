class_name Rules
## Pure game rules: timing windows, rewards, XP curve. No nodes, so tests and a server can mirror it.

enum { PERFECT, GREAT, GOOD, MISS }
const WINDOW := [0.055, 0.100, 0.165]
const WEIGHT := [1.0, 0.75, 0.4, 0.0]
const ENERGY := [2.0, 1.0, 0.0, -9.0]
const STAR_AT := [400000, 650000, 850000]
const DIFFICULTIES := ["beginner", "medium", "advanced", "expert"]
const APPROACH := {"beginner": 10.0, "medium": 12.5, "advanced": 15.5, "expert": 18.5}
const MISS_COST := {"beginner": 0.6, "medium": 0.85, "advanced": 1.0, "expert": 1.0}

static func judge(dt: float) -> int:
	for i in 3:
		if absf(dt) <= WINDOW[i]: return i
	return MISS

static func multiplier(combo: int) -> int:
	return 4 if combo >= 50 else 3 if combo >= 25 else 2 if combo >= 10 else 1

static func hold_points(length: float) -> float:
	return length * 200.0

static func stars(score: int) -> int:
	var n := 0
	for s in STAR_AT:
		if score >= s: n += 1
	return n

static func xp_to_next(level: int) -> int:
	return 200 + 60 * (level - 1)

static func level_of(xp: int) -> Dictionary:
	var l := 1
	while xp >= xp_to_next(l):
		xp -= xp_to_next(l); l += 1
	return {"level": l, "into": xp, "need": xp_to_next(l)}

static func rewards(score: int, star_count: int, best_stars: int, level_coins: int) -> Dictionary:
	var fresh := maxi(0, star_count - best_stars)
	return {"xp": score / 5000 + star_count * 30, "coins": (score / 20000 if star_count > 0 else 0) + fresh * 20 + (level_coins if best_stars == 0 and star_count > 0 else 0)}
