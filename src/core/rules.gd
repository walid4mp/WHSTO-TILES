class_name Rules
## Pure game rules: timing windows, rewards, XP curve. No nodes, so tests and a server can mirror it.

enum { PERFECT, GREAT, GOOD, MISS }
const WINDOW := [0.055, 0.100, 0.165]
const SLIPS := 2  ## taps on an empty spot that end the show; the one before is a warning
const PLUS := 0.025  ## the heart of a perfect hit, shown as Perfect+
const SWIPES := {"beginner": 0, "medium": 4, "advanced": 8, "expert": 12}  ## swipe tiles in a lap
const SWIPE_TIME := 0.32  ## seconds to swipe after touching the tile
const WEIGHT := [1.0, 0.75, 0.4, 0.0]
## Where the stars sit, in laps of the song: three in the first lap, two in the second.
const STAR_AT := [1.0 / 3.0, 2.0 / 3.0, 1.0, 1.5, 2.0]
const DIFFICULTIES := ["beginner", "medium", "advanced", "expert"]
const GOLD_TILES := 8   ## golden tiles in a lap
const GOLD_COINS := 3   ## coins for each one hit
const APPROACH := {"beginner": 10.0, "medium": 12.5, "advanced": 15.5, "expert": 18.5}

## dt is in real seconds.
static func judge(dt: float) -> int:
	for i in 3:
		if absf(dt) <= WINDOW[i]: return i
	return MISS

## SS, S, A, B or C from the accuracy and the share of Perfect+ hits.
static func grade(accuracy: float, plus: float) -> String:
	return "SS" if accuracy >= 0.985 and plus >= 0.5 else "S" if accuracy >= 0.95 else "A" if accuracy >= 0.88 else "B" if accuracy >= 0.75 else "C"
const GRADES := ["", "C", "B", "A", "S", "SS"]

static func multiplier(combo: int) -> int:
	return 4 if combo >= 50 else 3 if combo >= 25 else 2 if combo >= 10 else 1

static func hold_points(length: float) -> float:
	return length * 200.0

static func stars(progress: float) -> int:
	return STAR_AT.filter(func(a): return progress >= a - 0.0001).size()

static func xp_to_next(level: int) -> int:
	return 200 + 60 * (level - 1)

static func level_of(xp: int) -> Dictionary:
	var l := 1
	while xp >= xp_to_next(l):
		xp -= xp_to_next(l); l += 1
	return {"level": l, "into": xp, "need": xp_to_next(l)}

static func rewards(score: int, star_count: int, best_stars: int, new_crowns: int, level_coins: int) -> Dictionary:
	var fresh := maxi(0, star_count - best_stars)
	return {"xp": score / 5000 + star_count * 30, "coins": (score / 20000 if star_count > 0 else 0) + fresh * 20 + new_crowns * 50 + (level_coins if best_stars == 0 and star_count > 0 else 0)}
