class_name Wheel
## One free spin a day, and one more for watching an ad. Never paid for, and the odds are shown.

const SLICES := [["coins", 50, 22], ["shields", 1, 15], ["coins", 100, 20], ["wide", 15, 12], ["coins", 150, 14], ["shields", 2, 6], ["coins", 300, 9], ["coins", 1000, 2]]  # kind, amount, percent

static func ready(day := Game.today()) -> bool: return day > int(Save.data.wheel.day)
static func by_ad(day := Game.today()) -> bool: return not ready(day) and day > int(Save.data.wheel.ad)
static func pick(roll: float) -> int:
	for i in SLICES.size():
		roll -= SLICES[i][2]
		if roll < 0.0: return i
	return 0
## Pays at once, so closing the game while the wheel turns loses nothing. Returns the slice, or -1.
static func spin(ad := false, day := Game.today(), roll := randf() * 100.0) -> int:
	if not (by_ad(day) if ad else ready(day)): return -1
	Save.data.wheel["ad" if ad else "day"] = day; var i := pick(roll); var s: Array = SLICES[i]
	if s[0] == "shields": Save.data.boost.shields = Game.shields() + s[1]
	if s[0] == "wide": Game.add_wide(s[1])
	Game.add_coins(s[1] if s[0] == "coins" else 0); return i
