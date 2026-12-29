class_name Round
extends RefCounted
## One play of one chart. Fed with taps, releases and the clock; knows nothing about drawing.

signal judged(index: int, result: int, dt: float)
signal hold_ended(index: int, complete: bool)

enum { WAITING, HOLDING, DONE }
var t := PackedFloat64Array()
var lane := PackedInt32Array()
var hold := PackedFloat64Array()
var state := PackedByteArray()
var results := PackedByteArray()
var counts := [0, 0, 0, 0]
var combo := 0
var best_combo := 0
var energy := 100.0
var failed := false
var raw := 0.0
var raw_max := 0.0
var miss_cost := 1.0
var _next := 0
var _holding := [-1, -1, -1, -1]

func _init(notes: Array, difficulty := "advanced", mirror := false) -> void:
	miss_cost = Rules.MISS_COST[difficulty]
	var c := 0
	for n in notes:
		t.append(n[0]); lane.append(3 - int(n[1]) if mirror else int(n[1])); hold.append(n[2])
		c += 1
		raw_max += (100.0 + Rules.hold_points(n[2])) * Rules.multiplier(c)
	state.resize(t.size()); results.resize(t.size()); results.fill(255)

func size() -> int: return t.size()
func finished() -> bool: return counts[0] + counts[1] + counts[2] + counts[3] == size() and _holding.max() == -1
func score() -> int: return roundi(raw / maxf(raw_max, 1.0) * 1000000.0)
func accuracy() -> float:
	var n := 0; var w := 0.0
	for i in 4: n += counts[i]; w += counts[i] * Rules.WEIGHT[i]
	return w / n if n else 0.0

## Returns the note index that the tap hit, or -1 when nothing was near.
func tap(l: int, now: float) -> int:
	var i := _next
	while i < size() and t[i] - now <= Rules.WINDOW[2]:
		if lane[i] == l and state[i] == WAITING:
			var dt := now - t[i]
			_judge(i, Rules.judge(dt), dt)
			return i
		i += 1
	return -1

func release(l: int, now: float) -> void:
	var i: int = _holding[l]
	if i >= 0: _end_hold(i, now)

func advance(now: float) -> void:
	for l in 4:
		var i: int = _holding[l]
		if i >= 0 and now >= t[i] + hold[i]: _end_hold(i, now)
	var j := _next
	while j < size() and now - t[j] > Rules.WINDOW[2]:
		if state[j] == WAITING: _judge(j, Rules.MISS, now - t[j])
		j += 1
	while _next < size() and state[_next] != WAITING: _next += 1

func _judge(i: int, r: int, dt: float) -> void:
	counts[r] += 1; results[i] = r
	if r == Rules.MISS:
		combo = 0; state[i] = DONE; energy += Rules.ENERGY[r] * miss_cost
	else:
		combo += 1; best_combo = maxi(best_combo, combo); energy += Rules.ENERGY[r]
		raw += 100.0 * Rules.WEIGHT[r] * Rules.multiplier(combo)
		if hold[i] > 0.0: state[i] = HOLDING; _holding[lane[i]] = i
		else: state[i] = DONE
	energy = clampf(energy, 0.0, 100.0)
	if energy <= 0.0: failed = true
	judged.emit(i, r, dt)

func _end_hold(i: int, now: float) -> void:
	var done := clampf((now - t[i]) / hold[i], 0.0, 1.0)
	var complete := now >= t[i] + hold[i] - 0.18  # letting go slightly early still counts
	raw += Rules.hold_points(hold[i]) * (1.0 if complete else done) * Rules.multiplier(combo)
	state[i] = DONE; _holding[lane[i]] = -1
	hold_ended.emit(i, complete)
