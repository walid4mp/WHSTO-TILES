class_name Round
extends RefCounted
## One lap of one chart; the first missed tile ends it. Fed with taps, releases and the clock; knows nothing about drawing.

signal judged(index: int, result: int, dt: float)
signal slipped(count: int)
signal hold_ended(index: int, complete: bool)

enum { WAITING, HOLDING, DONE, ARMED }  ## ARMED: a swipe tile was touched and waits for the swipe
var t := PackedFloat64Array()
var lane := PackedInt32Array()
var hold := PackedFloat64Array()
var state := PackedByteArray()
var results := PackedByteArray()
var pair := PackedInt32Array()  ## the other half of a double tile, or -1
var swipe := PackedInt32Array()  ## -1 = swipe left, 1 = swipe right, 0 = an ordinary tile
var swiped := 0
var plus := 0  ## hits in the heart of the window
var gold := PackedByteArray()  ## 1 = a golden tile, worth coins
var counts := [0, 0, 0, 0]
var combo := 0
var best_combo := 0
var failed := false
var missed := -1
var revived := 0
var rate := 1.0  ## playback speed; timing windows stay the same in real seconds
var raw := 0.0
var raw_max := 0.0
var reach := 0.0  ## extra seconds of leeway from the wide-touch helper
var slips := 0
var failed_at := 0.0
var _next := 0
var _last_hit := [-9.0, -9.0, -9.0, -9.0]
var _last_slip := -9.0
var _armed := [-1, -1, -1, -1]
var _armed_at := [0.0, 0.0, 0.0, 0.0]
var _armed_dt := [0.0, 0.0, 0.0, 0.0]
var _holding := [-1, -1, -1, -1]
var _worth := [1.0, 1.0, 1.0, 1.0]  # multiplier when the hold began, so the order of two fingers never matters

func _init(notes: Array, mirror := false, speed := 1.0, start_combo := 0) -> void:
	rate = speed; combo = start_combo; best_combo = combo
	var c := combo
	for n in notes:
		t.append(n[0]); lane.append(3 - int(n[1]) if mirror else int(n[1])); hold.append(n[2])
		c += 1
		raw_max += (100.0 + Rules.hold_points(n[2])) * Rules.multiplier(c)
	state.resize(t.size()); results.resize(t.size()); results.fill(255); gold.resize(t.size()); swipe.resize(t.size()); pair.resize(t.size()); pair.fill(-1)
	for i in t.size() - 1: if absf(t[i + 1] - t[i]) < 0.001: pair[i] = i + 1; pair[i + 1] = i

## Spreads the golden tiles evenly over the lap; long tiles are never golden.
func mark_gold(n: int) -> void:
	for k in n:
		var i := int((k + 0.5) * size() / n)
		while i < size() and (hold[i] > 0.0 or gold[i]): i += 1
		if i < size(): gold[i] = 1
## Turns some ordinary tiles with room around them into swipe tiles. Call after mark_gold.
func mark_swipes(n: int) -> void:
	var fit := _roomy(0.2, 0.36)
	if fit.size() < 3: fit = _roomy(0.15, 0.17).filter(func(i): return hold[i + 1] == 0.0); n /= 2  # very fast songs: fewer, for the other hand to follow
	for k in mini(n, fit.size()):
		var i: int = fit[int((k + 0.5) * fit.size() / mini(n, fit.size()))]; swipe[i] = 1 if lane[i] == 0 else -1 if lane[i] == 3 else 1 if i % 2 else -1
func _roomy(before: float, after: float) -> Array:
	return range(3, size() - 1).filter(func(i): return hold[i] == 0.0 and pair[i] < 0 and not gold[i] and t[i] - t[i - 1] >= before * rate and t[i + 1] - t[i] >= after * rate)
## The finger that touched a swipe tile moved. Either way the tile is hit; the wrong way or no swipe is only Good.
func swipe_to(l: int, dir: int) -> bool:
	var i: int = _armed[l]
	if i < 0 or dir != swipe[i]: return false
	swiped += 1; _settle(l, mini(Rules.GOOD, Rules.judge(_armed_dt[l]))); return true
func _settle(l: int, r := Rules.GOOD) -> void:
	var i: int = _armed[l]
	if i >= 0: _armed[l] = -1; _judge(i, r, _armed_dt[l])
## True once both halves were hit.
func both(i: int) -> bool: return pair[i] >= 0 and results[i] < Rules.MISS and results[pair[i]] < Rules.MISS
func doubles_hit() -> int:
	var n := 0
	for i in size(): if pair[i] > i and both(i): n += 1
	return n
func gold_hit() -> int:
	var n := 0
	for i in size(): if gold[i] and results[i] < Rules.MISS: n += 1
	return n

func size() -> int: return t.size()
func finished() -> bool: return counts[0] + counts[1] + counts[2] + counts[3] == size() and _holding.max() == -1
func score() -> int: return roundi(raw / maxf(raw_max, 1.0) * 1000000.0)
func progress() -> float: return float(counts[0] + counts[1] + counts[2]) / maxi(1, size())
func accuracy() -> float:
	var n := 0; var w := 0.0
	for i in 4: n += counts[i]; w += counts[i] * Rules.WEIGHT[i]
	return w / n if n else 0.0

## Returns the note index that the tap hit, or -1 when nothing was near.
func tap(l: int, now: float) -> int:
	if failed: return -1
	var i := _next
	while i < size() and t[i] - now <= _window():
		if lane[i] == l and state[i] == WAITING and now - t[i] <= _window():  # a tap is never itself a miss
			var dt := now - t[i]
			_last_hit[l] = now
			if swipe[i]: state[i] = ARMED; _armed[l] = i; _armed_at[l] = now; _armed_dt[l] = dt / rate
			else: _judge(i, mini(Rules.GOOD, Rules.judge(dt / rate)), dt / rate)
			return i
		i += 1
	return -1

func _window() -> float: return (Rules.WINDOW[2] + reach) * rate

## A tap that hit nothing. Only a clear mistake counts: not a tile about to arrive, a bounce of the
## finger after a hit, a lane being held, two fingers at once, or the quiet before the first tile.
func slip(l: int, now: float) -> bool:
	if failed or finished() or now < t[0] - rate or _holding[l] >= 0 or _armed[l] >= 0 or now - _last_hit[l] < 0.3 * rate or now - _last_slip < 0.3 * rate: return false
	var i := _next
	while i < size() and t[i] - now <= 0.6 * rate:
		if lane[i] == l and state[i] == WAITING: return false
		i += 1
	slips += 1; _last_slip = now
	if slips >= Rules.SLIPS: failed = true; missed = -1; failed_at = now
	slipped.emit(slips); return true

func release(l: int, now: float) -> void:
	_settle(l)
	var i: int = _holding[l]
	if i >= 0: _end_hold(i, now)

func advance(now: float) -> void:
	if failed: return
	for l in 4:
		if _armed[l] >= 0 and now > _armed_at[l] + Rules.SWIPE_TIME * rate: _settle(l)
		var i: int = _holding[l]
		if i >= 0 and now >= t[i] + hold[i]: _end_hold(i, now)
	var j := _next
	while j < size() and now - t[j] > _window():
		if state[j] == WAITING: _judge(j, Rules.MISS, (now - t[j]) / rate); return
		j += 1
	while _next < size() and state[_next] != WAITING: _next += 1

func _judge(i: int, r: int, dt: float) -> void:
	counts[r] += 1; results[i] = r
	if r == Rules.MISS:
		combo = 0; state[i] = DONE; failed = true; missed = i; failed_at = t[i]
	else:
		if r == Rules.PERFECT and absf(dt) <= Rules.PLUS: plus += 1
		combo += 1; best_combo = maxi(best_combo, combo)
		raw += 100.0 * Rules.WEIGHT[r] * Rules.multiplier(combo)
		if hold[i] > 0.0: state[i] = HOLDING; _holding[lane[i]] = i; _worth[lane[i]] = Rules.multiplier(combo)
		else: state[i] = DONE
	judged.emit(i, r, dt)

func _end_hold(i: int, now: float) -> void:
	var done := clampf((now - t[i]) / hold[i], 0.0, 1.0) if now < INF else 1.0
	var complete := now >= t[i] + hold[i] - 0.18 * rate  # letting go slightly early still counts
	raw += Rules.hold_points(hold[i]) * (1.0 if complete else done) * _worth[lane[i]]
	state[i] = DONE; _holding[lane[i]] = -1; _last_hit[lane[i]] = now if now < INF else t[i] + hold[i]
	hold_ended.emit(i, complete)

## Undoes the miss so the player can go on. Returns the song time of the tile to come back to.
func revive() -> float:
	for l in 4:
		_settle(l)
		if _holding[l] >= 0: _end_hold(_holding[l], INF)
	if missed >= 0: counts[Rules.MISS] -= 1; results[missed] = 255; state[missed] = WAITING; _next = mini(_next, missed)
	failed = false; revived += 1; missed = -1; slips = 0; _last_slip = -9.0; return failed_at

## A shield takes the hit: the tile counts as played, without points, and the music never stops.
func forgive() -> void:
	if missed >= 0:
		counts[Rules.MISS] -= 1; counts[Rules.GOOD] += 1; results[missed] = Rules.GOOD; var o := pair[missed]
		if o >= 0 and state[o] == WAITING: state[o] = DONE; results[o] = Rules.GOOD; counts[Rules.GOOD] += 1  # one shield covers a whole double
	failed = false; revived += 1; missed = -1; slips = 0
