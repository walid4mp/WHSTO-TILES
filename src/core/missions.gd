class_name Missions
## Three small goals a day, the same three all day. Finishing all of them also gives a shield.

const POOL := [["plays", 4, 90, "music"], ["perfects", 200, 100, "check"], ["stars", 8, 110, "star"], ["combo", 80, 100, "play"], ["laps", 1, 120, "redo"], ["score", 2000000, 120, "cup"], ["holds", 25, 90, "bolt"], ["gold", 20, 100, "coin"], ["doubles", 30, 110, "double"], ["swipes", 15, 110, "swipe"], ["plus", 120, 110, "check"], ["duels", 1, 100, "duel"], ["parties", 1, 90, "party"]]

static func of_day(day: int) -> Array:
	var left := POOL.duplicate(); var out := []; var h := absi(hash("missions:%d" % day))
	for k in 3: out.append(left.pop_at(h % left.size())); h /= 7
	return out
static func state(day: int) -> Dictionary:
	var m: Dictionary = Save.data.missions
	if int(m.day) < day: m = {"day": day, "progress": {}, "claimed": []}; Save.data.missions = m
	return m
static func progress(m: Array, day: int) -> int: return mini(m[1], int(state(day).progress.get(m[0], 0)))
static func claimed(m: Array, day: int) -> bool: return m[0] in state(day).claimed
static func done_count(day: int) -> int: return of_day(day).filter(func(m): return progress(m, day) >= m[1]).size()
static func waiting(day: int) -> bool: return of_day(day).any(func(m): return progress(m, day) >= m[1] and not claimed(m, day))

static func duel_won(day: int) -> void: _one("duels", day)
static func party(day: int) -> void: _one("parties", day)
static func _one(k: String, day: int) -> void: var p: Dictionary = state(day).progress; p[k] = int(p.get(k, 0)) + 1
static func record(r: Run, day: int) -> void:
	var p: Dictionary = state(day).progress; var holds := 0
	for lap in r.laps: for i in lap.size(): if lap.hold[i] > 0.0 and lap.results[i] < Rules.MISS: holds += 1
	for x in [["plays", 1], ["perfects", r.counts()[0]], ["stars", r.stars()], ["score", r.score()], ["laps", 1 if r.progress() >= 1.0 else 0], ["holds", holds], ["gold", r.gold()], ["doubles", r.doubles()], ["swipes", r.swipes()], ["plus", r.plus()]]: p[x[0]] = int(p.get(x[0], 0)) + x[1]
	p.combo = maxi(int(p.get("combo", 0)), r.best_combo())

## Returns {coins, shield}; empty when there is nothing to claim.
static func claim(m: Array, day: int) -> Dictionary:
	if claimed(m, day) or progress(m, day) < m[1]: return {}
	state(day).claimed.append(m[0]); var all: bool = state(day).claimed.size() == 3
	if all: Save.data.boost.shields += 1
	Season.add(25); Game.add_coins(m[2]); return {"coins": m[2], "shield": all}
