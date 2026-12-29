class_name Duel
extends RefCounted
## A duel over one lap against a robot. The robot really plays the same tiles under the same rules,
## with timing errors that shrink as the league rises; its show is worked out before the song starts.

const LEAGUES := [["bronze", 0, "beginner"], ["silver", 200, "medium"], ["gold_league", 500, "medium"], ["platinum", 900, "advanced"], ["diamond", 1400, "advanced"], ["legend", 2000, "expert"]]
const COLORS := ["e39a5c", "cfd8ea", "ffc933", "7df0ff", "8fa4ff", "ff7ab0"]
const WIN := 30
const LOSS := 20
const TOP := 2200.0

var final := 0
var fell_at := INF  ## song time of the tile it missed, INF when it plays to the end
var _t := PackedFloat64Array()
var _score := PackedInt32Array()

static func league(trophies: int) -> int:
	var n := 0
	for i in LEAGUES.size(): if trophies >= LEAGUES[i][1]: n = i
	return n
static func coins(l: int) -> int: return 40 + 20 * l
## Trophies after a duel. A league once reached is never lost.
static func after(trophies: int, won: bool) -> int:
	return trophies + WIN if won else maxi(LEAGUES[league(trophies)][1], trophies - LOSS)

static func job() -> Dictionary:
	var t := int(Save.data.duel.trophies); var open := Library.songs.filter(func(s): return Game.song_open(s)); var last: String = Save.data.duel.get("song", ""); var fresh := open.filter(func(s): return s.id != last)
	return {"mode": "duel", "id": "", "song": (fresh if not fresh.is_empty() else open).pick_random().id, "difficulty": LEAGUES[league(t)][2], "speed": 1.0, "mirror": false, "coins": 0, "skill": clampf(t / TOP + randf_range(-0.08, 0.12), 0.0, 1.0), "seed": randi()}

func _init(j: Dictionary) -> void:
	var g := RandomNumberGenerator.new(); g.seed = int(j.seed); var skill: float = j.skill; var r := Round.new(Library.chart(j.song, j.difficulty)); var n := r.size()
	var fall := g.randi_range(n / 4, n - 2) if g.randf() < lerpf(0.75, 0.15, skill) else -1; var sigma := lerpf(0.085, 0.022, skill)
	if fall > 0 and r.pair[fall] >= 0: fall = mini(fall, r.pair[fall])
	for i in n:
		if i == fall: fell_at = r.t[i]; break
		r.advance(r.t[i] - 0.001); r.tap(r.lane[i], r.t[i] + clampf(g.randfn(0.0, sigma), -0.15, 0.15)); _t.append(r.t[i]); _score.append(r.score())
	if fall < 0: r.advance(1e6)
	final = r.score()

func score(now: float) -> int:
	var i := _t.bsearch(now, false)
	return final if i >= _t.size() else 0 if i == 0 else _score[i - 1]
