class_name Run
extends RefCounted
## One visit to the stage: the song goes round again and again, faster and harder each time,
## until a tile is missed. Laps 1 and 2 hold the five stars; every full lap after that is a crown.

const CONTINUES := 3
var job := {}
var laps: Array[Round] = []
var lap := -1
var continues := 0

func _init(j: Dictionary) -> void: job = j

static func difficulty_at(base: String, n: int) -> String: return Rules.DIFFICULTIES[mini(3, Rules.DIFFICULTIES.find(base) + n)]
## One semitone up per lap, so the music stays in tune while it speeds up.
static func rate_at(n: int) -> float: return pow(2.0, mini(n, 8) / 12.0)
## A marathon plays another song each lap, so it gets harder at half the pace.
func marathon() -> bool: return job.mode == "marathon"
func song() -> String: return job.playlist[lap % job.playlist.size()] if marathon() else job.song
func step() -> int: return lap / 2 if marathon() else lap
func difficulty() -> String: return difficulty_at(job.difficulty, step())
func rate() -> float: return float(job.rate) if practice() else rate_at(step())
## Slow, without failing, rewards or records.
func practice() -> bool: return job.mode == "practice"
const PRACTICE := [0.6, 0.8, 1.0]
func songs_done() -> int: return floori(progress() + 0.0001)
func now() -> Round: return laps[lap]

func next_lap() -> Round:
	lap += 1; var combo := laps[-1].combo if lap > 0 else 0
	laps.append(Round.new(Library.chart(song(), difficulty()), bool(job.mirror) != (lap % 2 == 1), rate(), combo)); laps[-1].mark_gold(0 if practice() else Rules.GOLD_TILES); laps[-1].mark_swipes(Rules.SWIPES[difficulty()])
	if job.mode == "party": Party.rain(laps[-1], int(job.seed), lap)
	return laps[-1]

func progress() -> float: return lap + now().progress()  ## 1.5 = halfway through the second lap
func stars() -> int: return mini(5, songs_done()) if marathon() else Rules.stars(progress())
func crowns() -> int: return maxi(0, songs_done() - (5 if marathon() else 2))
func doubles() -> int: return laps.reduce(func(a, r): return a + r.doubles_hit(), 0)
func plus() -> int: return laps.reduce(func(a, r): return a + r.plus, 0)
func swipes() -> int: return laps.reduce(func(a, r): return a + r.swiped, 0)
## Empty until the song was played through once.
func grade() -> String: return Rules.grade(accuracy(), float(plus()) / maxi(1, hits())) if songs_done() > 0 else ""
func gold() -> int: return laps.reduce(func(a, r): return a + r.gold_hit(), 0)
func can_continue() -> bool: return now().failed and continues < CONTINUES
func revive() -> float: continues += 1; return now().revive()

func score() -> int: return laps.reduce(func(a, r): return a + r.score(), 0)
func counts() -> Array:
	var c := [0, 0, 0, 0]
	for r in laps: for i in 4: c[i] += r.counts[i]
	return c
func hits() -> int: var c := counts(); return c[0] + c[1] + c[2] + c[3]
func accuracy() -> float:
	var c := counts(); var w := 0.0
	for i in 4: w += c[i] * Rules.WEIGHT[i]
	return w / maxf(1, hits())
func best_combo() -> int: return laps.reduce(func(a, r): return maxi(a, r.best_combo), 0)
