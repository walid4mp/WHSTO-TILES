class_name Party
## Surprise party: an ordinary song whose stage plays a new trick every few seconds.
## The tricks only change what is seen, never the timing or the rules.

const TRICKS := ["ghost", "wave", "turbo", "tilt", "disco", "fog", "rain"]
const FIRST := 7.0    ## song seconds before the first trick
const EVERY := 13.0
const LASTS := 10.0
const LEAD := 1.0     ## eases in and out

static func job() -> Dictionary:
	var open := Library.songs.filter(func(s): return Game.song_open(s))
	return {"mode": "party", "id": "", "song": open.pick_random().id, "difficulty": "medium", "speed": 1.0, "mirror": false, "coins": 0, "seed": randi()}

## Every trick turns up before any of them returns.
static func trick(job_seed: int, lap: int, n: int) -> String:
	var g := RandomNumberGenerator.new(); g.seed = job_seed + lap * 1000 + n / TRICKS.size(); var bag := TRICKS.duplicate()
	for i in range(bag.size() - 1, 0, -1): var k := g.randi_range(0, i); var x: String = bag[i]; bag[i] = bag[k]; bag[k] = x
	return bag[n % TRICKS.size()]
## [trick, strength 0..1, number]; no trick = ["", 0, -1].
static func at(job_seed: int, lap: int, now: float) -> Array:
	var n := floori((now - FIRST) / EVERY); var into := now - FIRST - n * EVERY
	if n < 0 or into > LASTS: return ["", 0.0, -1]
	return [trick(job_seed, lap, n), clampf(minf(into, LASTS - into) / LEAD, 0.0, 1.0), n]
## Coin rain: every other plain tile of its seconds is golden.
static func rain(r: Round, job_seed: int, lap: int) -> void:
	for i in r.size(): if i % 2 == 0 and r.hold[i] == 0.0 and r.swipe[i] == 0 and at(job_seed, lap, r.t[i])[0] == "rain": r.gold[i] = 1
