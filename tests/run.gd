extends Node
## godot --headless res://tests/run.tscn   -> exit code 0 when everything passes
var _fail := 0
var _n := 0
var _open := ""  # a script error aborts a test silently; each test clears this on its last line
func ok(c: bool, what: String) -> void:
	_n += 1
	if not c: _fail += 1; printerr("FAIL  ", what)

func _ready() -> void:
	Save.path = "user://test_save_%d.json" % OS.get_process_id()  # parallel runs must not share a file
	for p in ["", ".bak", ".tmp"]: DirAccess.remove_absolute(Save.path + p)
	Save.data = Save.fresh()
	var part: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else ""  # "rules" and "real" can run side by side; nothing = both
	for t in [] if part == "real" else ["judge", "scoring", "holds", "failing", "slips", "helpers", "missions", "gold", "doubles", "swipes", "grades", "duels", "season", "party", "wheel", "practice", "search", "shuffle", "marathon", "festival", "chests", "laps", "progress", "economy", "saving", "content", "text", "calibration", "challenges", "clock", "merge", "server_off", "countries"]:
		var before := _fail; _open = t; call("test_" + t); ok(_open == "", "%s stopped before its end" % t); print("ok    " if _fail == before else "FAIL  ", t)
	if part != "rules":
		for t in ["real_play", "real_duel"]:
			var before := _fail; _open = t; await call("test_" + t); ok(_open == "", "%s stopped before its end" % t); print("ok    " if _fail == before else "FAIL  ", t)
	for p in ["", ".bak", ".tmp"]: DirAccess.remove_absolute(Save.path + p)
	print("%d checks, %d failed" % [_n, _fail]); get_tree().quit(1 if _fail else 0)

func perfect(notes: Array, dt := 0.0) -> Round:
	var r := Round.new(notes); play(r, dt); return r
func play(r: Round, dt := 0.0, until := 1 << 30) -> void:
	for i in mini(until, r.size()): r.advance(r.t[i] + dt - 0.001); r.tap(r.lane[i], r.t[i] + dt); r.swipe_to(r.lane[i], r.swipe[i])
	if until >= r.size(): r.advance(1e6)
func line(n: int) -> Array: return range(n).map(func(i): return [1.0 + i * 0.5, i % 4, 0])
## A visit that clears `full` laps, then plays `part` of the next one and misses.
func visit(job: Dictionary, full: int, part := 0.0) -> Run:
	var run := Run.new(job)
	for i in full: play(run.next_lap())
	var r := run.next_lap(); play(r, 0.0, ceili(r.size() * part)); r.advance(1e6); return run
func level_job(l: Dictionary) -> Dictionary: return l.merged({"mode": "level"})

func test_judge() -> void:
	for x in [[0.0, 0], [0.05, 0], [-0.05, 0], [0.09, 1], [-0.15, 2], [0.2, 3]]: ok(Rules.judge(x[0]) == x[1], "judge %s" % x[0])
	var r := Round.new([[1.0, 2, 0]])
	ok(r.tap(1, 1.0) == -1, "wrong lane is ignored"); ok(r.tap(2, 0.7) == -1, "far too early is ignored"); ok(r.tap(2, 1.01) == 0, "right lane hits"); ok(r.tap(2, 1.02) == -1, "a note is hit once")
	var late := Round.new([[1.0, 2, 0]]); ok(late.tap(2, 1.2) == -1 and not late.failed, "a tap never counts as a miss")
	var m := Round.new([[1.0, 0, 0]], true); ok(m.lane[0] == 3, "mirror flips lanes")
	var fast := Round.new([[1.0, 0, 0]], false, 1.5); fast.tap(0, 1.08); ok(fast.counts[0] == 1, "timing windows are real seconds at any speed")
	_open = ""
func test_scoring() -> void:
	var p := perfect(line(80)); ok(p.score() == 1000000 and p.best_combo == 80 and p.accuracy() == 1.0, "all perfect is one million")
	var g := perfect(line(80), 0.08); ok(g.counts[1] == 80 and g.score() == 750000, "all great is 750,000")
	for x in [[0.33, 0], [0.34, 1], [0.67, 2], [1.0, 3], [1.49, 3], [1.5, 4], [2.0, 5], [7.0, 5]]: ok(Rules.stars(x[0]) == x[1], "stars at %s laps" % x[0])
	_open = ""
func test_holds() -> void:
	var r := Round.new([[1.0, 0, 2.0]]); r.tap(0, 1.0); ok(r.state[0] == Round.HOLDING, "hold starts"); r.release(0, 2.0); var half := r.score(); ok(half > 500000 and half < 800000, "half a hold is partial")
	var f := Round.new([[1.0, 0, 2.0]]); f.tap(0, 1.0); f.advance(3.01); ok(f.score() == 1000000 and f.finished(), "full hold")
	var e := Round.new([[1.0, 0, 2.0]]); e.tap(0, 1.0); e.release(0, 2.9); ok(e.score() == 1000000, "a slightly early release is forgiven")
	_open = ""
func test_failing() -> void:
	var r := Round.new(line(40)); play(r, 0.0, 10); ok(not r.failed, "no miss, no end"); r.advance(r.t[10] + 0.1); ok(not r.failed, "a late tile still counts"); r.advance(r.t[10] + 0.2)
	ok(r.failed and r.missed == 10 and r.counts[3] == 1, "one missed tile ends it"); ok(r.tap(r.lane[11], r.t[11]) == -1, "nothing can be hit afterwards"); r.advance(1e6); ok(r.counts[3] == 1, "later tiles are not counted as missed")
	var at := r.revive(); ok(at == r.t[10] and not r.failed and r.counts[3] == 0, "continue returns to the missed tile"); play_from(r, 10); ok(r.finished() and r.progress() == 1.0, "and the lap can be finished")
	var h := Round.new([[1.0, 0, 4.0], [2.0, 1, 0]]); h.tap(0, 1.0); h.advance(2.3); h.revive(); ok(h.tap(1, 2.0) == 1 and h.finished(), "a held tile is settled by a continue")
	_open = ""
func play_from(r: Round, i: int) -> void:
	for k in range(i, r.size()): r.advance(r.t[k] - 0.001); r.tap(r.lane[k], r.t[k])
	r.advance(1e6)
func test_slips() -> void:
	var r := Round.new([[1.0, 0, 0], [3.0, 1, 0], [5.0, 2, 1.0], [8.0, 3, 0]]); r.tap(0, 1.0)
	ok(not r.slip(0, 1.1), "a bouncing finger is not a mistake"); ok(not r.slip(1, 2.6), "a tile about to arrive is not empty"); ok(r.slip(2, 2.0) and r.slips == 1 and not r.failed, "the first empty tap only warns")
	ok(not r.slip(3, 2.1), "two fingers at once count once"); ok(r.slip(3, 2.5) and r.failed and r.missed == -1 and r.failed_at == 2.5, "the second ends the show")
	ok(r.revive() == 2.5 and not r.failed and r.slips == 0 and r.counts[3] == 0, "continue starts from there with a clean slate"); r.tap(1, 3.0); r.tap(2, 5.0); ok(not r.slip(2, 5.5), "a held lane is not empty"); r.release(2, 6.0); r.tap(3, 8.0); ok(r.finished() and r.score() == 1000000, "and the lap can still be perfect")
	var e := Round.new([[4.0, 0, 0]]); ok(not e.slip(2, 1.0), "taps before the song starts are free"); ok(e.slip(2, 3.2), "but not once it is near")
	var f := Round.new([[4.0, 0, 0]], false, 1.5); ok(not f.slip(0, 3.2), "tiles in the lane are never empty")
	for s in Library.songs: for d in Rules.DIFFICULTIES:
		var c := Round.new(Library.chart(s.id, d)); for i in c.size(): c.advance(c.t[i] - 0.001); if c.tap(c.lane[i], c.t[i]) < 0: c.slip(c.lane[i], c.t[i])
		ok(c.slips == 0 and not c.failed, "%s %s: clean play is never warned" % [s.id, d])
	_open = ""
func test_helpers() -> void:
	var r := Round.new(line(10)); r.reach = 0.035; ok(r.tap(0, 1.19) == 0 and r.counts[2] == 1, "wide touch gives leeway, worth a Good"); r.advance(1.69); ok(not r.failed, "a late tile waits longer"); r.advance(1.71); ok(r.failed, "but not forever")
	r.forgive(); ok(not r.failed and r.counts[3] == 0 and r.results[1] == Rules.GOOD, "a shield covers a missed tile"); for i in range(2, 10): r.advance(r.t[i] - 0.001); r.tap(r.lane[i], r.t[i])
	ok(r.finished() and r.counts[0] + r.counts[1] + r.counts[2] == 10, "and the lap goes on"); ok(r.score() < 1000000, "without the points")
	Save.data = Save.fresh(); Save.data.coins = 0; ok(Game.use_shield() and not Game.use_shield(), "one shield to start with"); ok(not Game.buy_helper("shield_1") and Game.shields() == 0, "helpers cost coins")
	Save.data.coins = 1000; ok(Game.buy_helper("shield_3") and Game.shields() == 3 and Save.data.coins == 600, "shields add up"); ok(Game.wide_left() == 0 and Game.buy_helper("wide_15") and absi(Game.wide_left() - 900) <= 1, "wide touch runs for 15 minutes"); Game.add_wide(5); ok(absi(Game.wide_left() - 1200) <= 1, "more time adds on")
	Save.data.boost.wide_until = 5; ok(Game.wide_left() == 0, "and it ends"); ok(not Game.buy_helper("nothing"), "unknown helper")
	_open = ""
func test_missions() -> void:
	Save.data = Save.fresh(); ok(Missions.of_day(20000) == Missions.of_day(20000), "same missions all day"); var seen := {}
	for d in range(20000, 20060):
		var m := Missions.of_day(d); ok(m.size() == 3 and m[0][0] != m[1][0] and m[1][0] != m[2][0] and m[0][0] != m[2][0], "three different missions"); for x in m: seen[x[0]] = 1
	ok(seen.size() == Missions.POOL.size(), "every mission turns up"); var day: int = range(20000, 20060).filter(func(d): return not Missions.of_day(d).any(func(m): return m[0] in ["duels", "parties"]))[0]; var three := Missions.of_day(day); ok(Missions.claim(three[0], day).is_empty(), "nothing to claim yet")
	var j := {"mode": "free", "id": "", "song": "night_pulse", "difficulty": "beginner", "speed": 1.0, "mirror": false, "coins": 0}
	for i in 6: Missions.record(visit(j, 2, 0.1), day)
	ok(Missions.done_count(day) == 3 and Missions.waiting(day), "playing completes them"); var c0: int = Save.data.coins; var s0 := Game.shields(); var sum := 0
	for m in three: sum += m[2]; ok(Missions.claim(m, day).coins == m[2] and Missions.claim(m, day).is_empty(), "a mission pays once")
	ok(Save.data.coins == c0 + sum and Game.shields() == s0 + 1, "all three give a shield"); ok(Missions.done_count(day + 1) == 0, "new day, new missions"); Missions.state(day); ok(int(Save.data.missions.day) == day + 1, "turning the clock back does not renew them")
	_open = ""
func test_gold() -> void:
	for s in Library.songs: for d in Rules.DIFFICULTIES:
		var r := Round.new(Library.chart(s.id, d)); r.mark_gold(8); var n := 0; var long := false
		for i in r.size(): n += r.gold[i]; long = long or (r.gold[i] and r.hold[i] > 0.0)
		ok(n == 8 and not long, "%s %s has 8 golden tiles, none long (%d)" % [s.id, d, n])
	var j := {"mode": "free", "id": "", "song": "night_pulse", "difficulty": "beginner", "speed": 1.0, "mirror": false, "coins": 0}
	ok(visit(j, 1, 0.0).gold() == 8 and visit(j, 0, 0.0).gold() == 0, "golden tiles count once hit"); Save.data = Save.fresh(); var c0: int = Save.data.coins; var o := Game.finish(j, visit(j, 0, 0.3))
	ok(o.stars == 0 and o.gold > 0 and Save.data.coins == c0 + o.gold * Rules.GOLD_COINS, "their coins are kept even without a star")
	_open = ""
func test_doubles() -> void:
	for s in Library.songs:
		var last := -1
		for d in Rules.DIFFICULTIES:
			var r := Round.new(Library.chart(s.id, d)); var n := 0; var fair := true
			for i in r.size():
				if r.pair[i] > i: n += 1; fair = fair and r.pair[r.pair[i]] == i and r.lane[i] != r.lane[r.pair[i]] and absf(r.hold[i] - r.hold[r.pair[i]]) < 0.001 and (i + 2 >= r.size() or r.t[i + 2] - r.t[i] > 0.1)
			ok(fair, "%s %s: doubles are two lanes, never three" % [s.id, d]); ok((n == 0) if d == "beginner" else n >= last, "%s %s has %d doubles" % [s.id, d, n]); last = n
		ok(last > 5, s.id + " has doubles for experts")
	var r := Round.new([[1.0, 0, 0], [1.0, 2, 0], [2.0, 1, 0]]); ok(r.pair[0] == 1 and r.pair[1] == 0 and r.pair[2] == -1, "tiles at the same moment form a pair")
	r.tap(0, 1.0); ok(not r.both(0) and r.doubles_hit() == 0, "one half is not a double"); r.tap(2, 1.05); ok(r.both(0) and r.both(1) and r.doubles_hit() == 1, "both halves are"); ok(r.slips == 0, "two fingers are no mistake")
	var m := Round.new([[1.0, 0, 0], [1.0, 2, 0], [2.0, 1, 0]]); m.advance(1.3); ok(m.failed, "missing a double ends it"); m.forgive(); m.advance(1.4); ok(not m.failed and m.counts[3] == 0 and m.counts[2] == 2, "one shield covers both halves"); m.tap(1, 2.0); ok(m.finished(), "and the lap can finish")
	var c := Round.new([[1.0, 0, 0], [1.0, 2, 0]]); c.tap(0, 1.0); c.advance(1.3); ok(c.failed and c.revive() == 1.0, "half a double is a miss"); c.tap(2, 1.0); ok(c.finished() and c.counts[0] == 2, "a continue asks only for the missing half")
	var h: Array = range(9).map(func(i): return [1.0 + i, 0, 0]) + [[10.0, 0, 1.0], [10.0, 2, 1.0]]
	ok(perfect(h).score() == 1000000, "holding two long tiles is worth the same whichever finger was first")
	for it in Library.shop: if it.has("air"): ok(Stage.AIR.has(it.air), "weather of " + it.id)
	_open = ""
func swipey(rate := 1.0) -> Round:
	var r := Round.new([[1.0, 1, 0], [2.0, 0, 0], [3.0, 3, 0]], false, rate); r.swipe[1] = 1; return r
func test_swipes() -> void:
	for s in Library.songs: for d in Rules.DIFFICULTIES:
		var r := Round.new(Library.chart(s.id, d)); r.mark_gold(Rules.GOLD_TILES); r.mark_swipes(Rules.SWIPES[d]); var n := 0; var fair := true
		for i in r.size():
			if r.swipe[i]: n += 1; fair = fair and r.hold[i] == 0.0 and r.pair[i] < 0 and not r.gold[i] and r.t[i + 1] - r.t[i] >= 0.16 and not (r.lane[i] == 0 and r.swipe[i] < 0) and not (r.lane[i] == 3 and r.swipe[i] > 0)
		ok(fair, "%s %s: swipes have room and point inwards" % [s.id, d]); ok((n == 0) if d == "beginner" else n >= 3 and n <= Rules.SWIPES[d], "%s %s has %d swipes" % [s.id, d, n])
		play(r); ok(r.score() == 1000000 and r.finished() and r.swiped == n, "%s %s with swipes can be perfect" % [s.id, d])
	var a := swipey(); a.tap(1, 1.0); ok(a.tap(0, 2.0) == 1 and a.state[1] == Round.ARMED and a.counts[0] == 1, "touching a swipe tile is not enough"); ok(not a.swipe_to(0, -1) and a.state[1] == Round.ARMED, "the wrong way does not count"); ok(a.swipe_to(0, 1) and a.counts[0] == 2 and a.swiped == 1, "the right way does"); ok(not a.swipe_to(0, 1), "only once"); a.tap(3, 3.0); ok(a.score() == 1000000, "and keeps full marks")
	var b := swipey(); b.tap(1, 1.0); b.tap(0, 2.0); b.advance(2.2); ok(b.counts[2] == 0, "there is time to swipe"); b.advance(2.4); ok(b.counts[2] == 1 and not b.failed and b.swiped == 0, "no swipe is only Good, never the end")
	var c := swipey(); c.tap(1, 1.0); c.tap(0, 2.0); c.release(0, 2.1); ok(c.counts[2] == 1, "lifting without a swipe is Good"); c.advance(3.5); ok(c.failed and c.missed == 2, "untouched tiles still end it"); c.revive(); c.tap(3, 3.0); ok(c.finished(), "and it can be finished")
	var e := swipey(); e.tap(1, 1.0); e.tap(0, 2.1); e.swipe_to(0, 1); ok(e.counts[1] + e.counts[2] == 1 and e.counts[0] == 1, "the touch decides the timing"); ok(not e.slip(0, 2.15), "no warning there")
	_open = ""
func test_grades() -> void:
	var r := perfect(line(20), 0.01); ok(r.plus == 20, "the heart of the window is Perfect+"); ok(perfect(line(20), 0.04).plus == 0 and perfect(line(20), 0.04).counts[0] == 20, "the rest is Perfect")
	ok(Rules.grade(1.0, 0.8) == "SS" and Rules.grade(1.0, 0.1) == "S" and Rules.grade(0.9, 1.0) == "A" and Rules.grade(0.8, 0) == "B" and Rules.grade(0.4, 0) == "C", "grades")
	Save.data = Save.fresh(); var j := {"mode": "free", "id": "", "song": "night_pulse", "difficulty": "medium", "speed": 1.0, "mirror": false, "coins": 0}
	ok(Game.finish(j, visit(j, 0, 0.5)).grade == "", "no grade before the song was finished"); ok(Game.finish(j, visit(j, 1)).grade == "SS" and Game.best("night_pulse", "medium").grade == "SS", "the best grade is kept"); var bad := Run.new(j); play(bad.next_lap(), 0.09); play(bad.next_lap(), 0.09); bad.next_lap().advance(1e6); ok(Game.finish(j, bad).grade != "SS" and Game.best("night_pulse", "medium").grade == "SS", "a worse one does not replace it")
	_open = ""
func test_duels() -> void:
	Save.data = Save.fresh(); var last := -1.0
	for skill in [0.0, 0.5, 1.0]:
		var sum := 0.0; var falls := 0
		for k in 120:
			var j := {"mode": "duel", "id": "", "song": Library.songs[k % Library.songs.size()].id, "difficulty": "medium", "speed": 1.0, "mirror": false, "coins": 0, "skill": skill, "seed": k}; var d := Duel.new(j); sum += d.final; falls += int(d.fell_at < INF)
			if k < 6: ok(d.score(0.0) == 0 and d.score(1e6) == d.final and d.score(30.0) <= d.score(50.0) and d.final <= 1000000, "the robot's score only grows"); ok(Duel.new(j).final == d.final, "the same duel plays the same")
		ok(sum > last, "a better robot scores more"); last = sum; print("      robot %.1f: average %s, falls %d%%" % [skill, UI.num(int(sum / 120)), falls * 100 / 120])
	ok(Duel.after(0, false) == 0 and Duel.after(205, false) == 200 and Duel.after(260, false) == 240 and Duel.after(190, true) == 220, "trophies"); for i in Duel.LEAGUES.size(): ok(Duel.league(Duel.LEAGUES[i][1]) == i and Duel.LEAGUES[i][2] in Rules.DIFFICULTIES, "league %d" % i)
	var job := Duel.job(); ok(Game.song_open(Library.song(job.song)) and job.difficulty == "beginner", "a duel uses an open song"); var run := Run.new(job); play(run.next_lap())
	var o := Game.finish(job, run, 500000); ok(o.duel.won and o.duel.trophies == 30 and int(Save.data.duel.wins) == 1 and int(Save.data.duel.streak) == 1, "a win"); o = Game.finish(job, run, 1000000); ok(not o.duel.won and o.duel.trophies == 10 and o.duel.coins == 0 and int(Save.data.duel.streak) == 0, "a draw is not a win")
	Save.data.duel.trophies = 190; o = Game.finish(job, run, 1); ok(o.duel.league_up and o.duel.league == 1 and o.duel.coins == Duel.coins(1) + Game.LEAGUE_COINS, "promotion pays"); Save.data.duel.trophies = 200; ok(not Game.finish(job, run, 1).duel.league_up, "only once"); ok(Duel.job().song != job.song, "the next duel has another song")
	_open = ""
func test_season() -> void:
	Save.data = Save.fresh(); ok(Season.points() == 0 and Season.waiting() == 0 and Season.claim(1).is_empty(), "a season starts empty"); Season.add(250); ok(Season.tier() == 2 and Season.waiting() == 2, "points open tiers"); var c0: int = Save.data.coins
	ok(Season.claim(1).coins == 50 and int(Save.data.coins) == c0 + 50 and Season.claim(1).is_empty() and Season.claim(3).is_empty(), "each reward once, in reach only")
	Save.flush(); Save.load_file(); ok(Season.claimed(1) and not Season.claimed(2), "claims survive a restart"); Season.add(99999); ok(Season.tier() == 30, "thirty tiers"); for n in range(2, 31): ok(not Season.claim(n).is_empty(), "tier %d gives something" % n)
	for k in Season.PRIZES: ok(Game.owns(Season.PRIZES[k]) and Library.item(Season.PRIZES[k]).season == k and Season.reward(k).coins == Season.OWNED_COINS, "season item %d" % k)
	Save.data = Save.fresh(); Save.data.coins = 99999; ok(not Game.buy("prism") and not Game.owns("prism"), "season items are not sold"); Season.add(300); var n := Season.number(); Season.state(n + 1); ok(int(Save.data.season.points) == 0, "a new season starts over"); Season.state(n); ok(int(Save.data.season.id) == n + 1, "turning the clock back changes nothing")
	ok(Season.ends() > Time.get_unix_time_from_system() and Season.number(1798500000) == Season.FIRST, "dates"); var j := {"mode": "free", "id": "", "song": "night_pulse", "difficulty": "beginner", "speed": 1.0, "mirror": false, "coins": 0}; ok(Game.finish(j, visit(j, 2)).season == 40, "five stars are 40 points")
	_open = ""
## A whole duel on the real screen, with swipes made by real touch events.
func finger(p: Control, at: Vector2, down: bool, i := 0) -> void:
	var e := InputEventScreenTouch.new(); e.index = i; e.position = at; e.pressed = down; p._input(e)
func test_real_duel() -> void:
	Save.data = Save.fresh(); Save.data.seen_help = true; Save.data.settings.locale = "ar"; var main: Control = load("res://scenes/main.tscn").instantiate(); add_child(main); await get_tree().create_timer(0.4).timeout
	main.show_screen("season"); await get_tree().create_timer(0.3).timeout; ok(main.current == "season" and main._nav.visible, "season opens"); main.show_screen("home"); await get_tree().create_timer(0.3).timeout; main.screen._open_duel(); ok(find_text(main._dialog, tr("start")) != null, "duel dialog"); main.close_dialog()
	main.play({"mode": "duel", "id": "", "song": "night_pulse", "difficulty": "expert", "speed": 1.0, "mirror": false, "coins": 0, "skill": 0.2, "seed": 4}); await get_tree().create_timer(0.4).timeout; var p: Control = main.screen; var done := 0; var vp := get_viewport().get_visible_rect().size; var limit := Time.get_ticks_msec() + 20000
	var first := range(p.round_.size()).filter(func(i): return p.round_.swipe[i] != 0)[0] as int
	for i in first: p.round_.advance(p.round_.t[i] - 0.001); p.tap(p.round_.lane[i], p.round_.t[i])
	p.clock.player.seek(p.round_.t[first] - 1.0)
	while p.clock.now() < p.round_.t[first] and Time.get_ticks_msec() < limit: await get_tree().process_frame
	var x: float = p.stage._cam.unproject_position(Vector3((p.round_.lane[first] - 1.5) * Stage.LANE, 0, 0)).x; var at := Vector2(x, vp.y * 0.8); finger(p, at, true); ok(p.round_.state[first] == Round.ARMED, "a touch arms the swipe tile")
	var g := InputEventScreenDrag.new(); g.position = at + Vector2(vp.x * 0.03 * p.round_.swipe[first], 0); p._input(g); ok(p.round_.state[first] == Round.ARMED, "a trembling finger is no swipe"); g.position = at + Vector2(vp.x * 0.1 * p.round_.swipe[first], 0); p._input(g); ok(p.round_.swiped == 1 and p.round_.state[first] == Round.DONE, "the swipe counts"); finger(p, g.position, false)
	p.bot = true; await get_tree().create_timer(1.0).timeout; ok(p._state == "playing" and p._lead.text != "", "the duel goes on"); for i in range(p.round_._next, p.round_.size()): p.round_.advance(p.round_.t[i] - 0.001); p.round_.tap(p.round_.lane[i], p.round_.t[i]); p.round_.swipe_to(p.round_.lane[i], p.round_.swipe[i])
	p.round_.advance(1e6); p._end = 0.0; await get_tree().create_timer(0.7).timeout; ok(main.current == "results" and find_text(main.screen, tr("duel_again")) != null and int(Save.data.duel.trophies) == 30, "it ends after one lap, with trophies"); main.queue_free(); await get_tree().process_frame
	_open = ""
func test_party() -> void:
	Save.data = Save.fresh(); var seen := {}; for n in 7: seen[Party.trick(5, 0, n)] = 1
	ok(seen.size() == Party.TRICKS.size(), "every trick before a repeat"); ok(Party.at(5, 0, 3.0)[0] == "" and Party.at(5, 0, 12.0)[0] != "" and Party.at(5, 0, 12.0) == Party.at(5, 0, 12.0) and Party.at(5, 0, 18.5)[0] == "", "tricks come and go"); ok(Party.at(5, 0, 7.5)[1] == 0.5, "they ease in")
	var j := Party.job(); ok(Game.song_open(Library.song(j.song)), "an open song"); j.song = "night_pulse"; j.seed = 5; var run := Run.new(j); var r := run.next_lap(); ok(r.gold_hit() == 0 and range(r.size()).filter(func(i): return r.gold[i] == 1).size() > Rules.GOLD_TILES + 4, "coin rain"); play(r); ok(r.score() == 1000000, "tricks never touch the rules")
	run.next_lap().advance(1e6); var o := Game.finish(j, run); ok(o.won and int(Save.data.party.score) == 1000000 and Save.data.songs.is_empty(), "the party keeps its own record")
	_open = ""
func test_practice() -> void:
	Save.data = Save.fresh(); for x in Run.PRACTICE:
		var run := Run.new({"mode": "practice", "song": "stadium", "difficulty": "expert", "mirror": false, "rate": x}); var r := run.next_lap()
		ok(is_equal_approx(r.rate, x) and range(r.size()).all(func(i): return r.gold[i] == 0), "practice sets the pace and has no gold"); var n := 0; var now := 0.0
		while now < r.t[-1] + 3.0: r.advance(now); now += 0.05; if r.failed: n += 1; r.forgive()
		ok(r.finished() and n > r.size() / 2, "a song played without touching anything still ends")
	_open = ""
func test_search() -> void:
	Save.data = Save.fresh(); var ids := func(q: String, g := "all", o := "") -> Array: return Library.search(q, g, o).map(func(s): return s.id)
	ok(ids.call("").size() == Library.songs.size(), "no words, every song"); ok(ids.call("STADIUM") == ["stadium"], "case"); ok("algiers_sun" in ids.call("شمس العاصمه"), "Arabic, with a loose ending"); ok("sugar_plum" in ids.call("fee dragee"), "French without accents")
	ok(ids.call("bach").has("toccata") and ids.call("zzz").is_empty(), "artists, and nothing"); ok(ids.call("", "piano").all(func(i): return Library.song(i).genre == "piano"), "genre"); ok(Library.search("", "all", "newest")[0].cover == Library.songs.map(func(s): return s.cover).max(), "newest first")
	Save.data.songs["stadium/medium"] = {"score": 5, "stars": 1}; ok(not "stadium" in ids.call("", "all", "new_to_me"), "songs already played are left out"); _open = ""
func test_shuffle() -> void:
	Save.data = Save.fresh(); Save.data.owned.append("stage_pirate"); ok(Game.stage_now().id == "stage_blue", "the chosen stage"); Save.data.settings.shuffle = true; var seen := {}; for i in 200: seen[Game.stage_now().id] = 1
	ok(seen.size() == 2 and seen.has("stage_pirate"), "only owned stages"); Game.equip("stage_pirate"); ok(not Save.data.settings.shuffle and Game.stage_now().id == "stage_pirate", "choosing a stage stops the shuffle"); _open = ""
func test_wheel() -> void:
	Save.data = Save.fresh(); ok(Wheel.SLICES.reduce(func(a, s): return a + s[2], 0) == 100, "the odds add up"); var c: int = Save.data.coins; ok(Wheel.ready(20000) and not Wheel.by_ad(20000) and Wheel.spin(true, 20000) == -1, "the free spin comes first")
	ok(Wheel.spin(false, 20000, 0.0) == 0 and int(Save.data.coins) == c + 50 and Wheel.spin(false, 20000) == -1, "one free spin a day"); ok(Wheel.spin(true, 20000, 99.9) == 7 and int(Save.data.coins) == c + 1050 and not Wheel.by_ad(20000), "one more for an ad"); ok(Wheel.ready(20001) and not Wheel.ready(19999), "tomorrow again, not yesterday")
	var s := Game.shields(); Wheel.spin(false, 20001, 23.0); ok(Game.shields() == s + 1, "shields"); Wheel.spin(false, 20002, 58.0); ok(Game.wide_left() > 800, "wide touch"); var n := 0; for k in 10000: n += int(Wheel.pick(k / 100.0) == 7)
	ok(n == 200, "the big prize is 2 in 100"); _open = ""
func test_marathon() -> void:
	Save.data = Save.fresh(); var j := Game.marathon_job(); ok(j.playlist.size() >= 2 and j.playlist.all(func(x): return Game.song_open(Library.song(x))), "a marathon plays open songs only")
	j.playlist = ["night_pulse", "stadium", "night_pulse"]; j.song = "night_pulse"; var r := visit(j, 3, 0.5); ok(r.song() == "night_pulse" and r.laps[1].size() == Library.chart("stadium", "beginner").size(), "every lap is another song"); ok(r.difficulty() == "medium" and r.rate() > 1.05, "harder every two songs")
	ok(r.songs_done() == 3 and r.stars() == 3 and r.crowns() == 0, "a star for each song"); var o := Game.finish(j, r); ok(o.won and o.record and int(Save.data.marathon.songs) == 3 and int(Save.data.marathon.score) == o.score, "the best marathon is kept"); ok(Save.data.songs.is_empty(), "and stays out of the song records")
	Game.finish(j, visit(j, 1, 0.2)); ok(int(Save.data.marathon.songs) == 3, "a shorter one never lowers it"); ok(visit(j, 7, 0.1).stars() == 5 and visit(j, 7, 0.1).crowns() == 2, "crowns after five songs"); var none := Game.finish(j, visit(j, 0, 0.9)); ok(none.stars == 0 and none.xp >= 0, "no star before the first song ends")
	_open = ""
func test_festival() -> void:
	var seen := {}
	for k in 12:
		var f := Library.festival(1.8e9 + k * Library.FESTIVAL_SECONDS); seen[f.theme] = 1; ok(f.stages.size() == 5 and f.stages.all(func(s): return Library.song(s.song).genre == f.theme), "festival of " + f.theme); ok(f == Library.festival(f.ends - 1) and f.id != Library.festival(f.ends).id, "lasts three days")
	ok(seen.size() == Library.THEMES.size(), "every kind of music gets a turn")
	Save.data = Save.fresh(); var f := Library.festival(1.8e9); ok(Game.festival_open(f.id, 0) and not Game.festival_open(f.id, 1), "stages open in order"); var c0: int = Save.data.coins; var o := Game.finish(f.stages[0], visit(f.stages[0], 2, 0.0))
	ok(o.stars == 5 and Game.festival_open(f.id, 1) and Game.festival_stars(f.id) == 5 and o.coins - o.gold * 3 == o.score / 20000 + 100 + 60, "a stage pays and opens the next"); ok(Save.data.coins == c0 + o.coins and Game.total_stars() == 0, "festival stars stay in the festival")
	ok(not Game.claim_festival(f.id), "the chest needs 15 stars"); for i in [1, 2]: Game.finish(f.stages[i], visit(f.stages[i], 2, 0.0))
	var s0 := Game.shields(); ok(Game.claim_festival(f.id) and not Game.claim_festival(f.id) and Game.shields() == s0 + 2, "and opens once"); var g := Library.festival(f.ends); ok(Game.festival_stars(g.id) == 0 and not Game.festival_state(g.id).claimed, "a new festival starts from zero")
	Save._dirty = true; Save.flush(); Save.load_file(); ok(Save.data.festival.id == g.id, "festival survives a restart")
	_open = ""
func test_chests() -> void:
	Save.data = Save.fresh(); ok(Game.open_chest().is_empty(), "no stars, no chest"); for i in 13: Save.data.levels[Library.levels[i].id] = {"stars": 5, "score": 1}
	ok(Game.chests_waiting() == 3, "65 stars are three chests"); var c0: int = Save.data.coins; var s0 := Game.shields(); var sum := 0
	for i in 3: sum += Game.open_chest().coins
	ok(sum == 360 and Save.data.coins == c0 + sum and Game.shields() == s0 + 1 and Game.open_chest().is_empty(), "each opens once, the third holds a shield")
	Game.toggle_favorite("stadium"); ok(Game.is_favorite("stadium"), "favorite on"); Game.toggle_favorite("stadium"); ok(not Game.is_favorite("stadium"), "favorite off")
	_open = ""
func test_laps() -> void:
	ok(Run.difficulty_at("beginner", 0) == "beginner" and Run.difficulty_at("beginner", 1) == "medium" and Run.difficulty_at("beginner", 9) == "expert", "laps get denser"); ok(Run.rate_at(0) == 1.0 and Run.rate_at(1) > 1.05 and Run.rate_at(5) > Run.rate_at(4) and Run.rate_at(50) < 1.6, "laps get faster, within reason")
	var j := {"mode": "free", "id": "", "song": "night_pulse", "difficulty": "beginner", "speed": 1.0, "mirror": false, "coins": 0}
	for x in [[0, 0.1, 0, 0], [0, 0.4, 1, 0], [0, 0.7, 2, 0], [1, 0.1, 3, 0], [1, 0.6, 4, 0], [2, 0.1, 5, 0], [3, 0.5, 5, 1], [4, 0.0, 5, 2]]: var v := visit(j, x[0], x[1]); ok(v.stars() == x[2] and v.crowns() == x[3], "%d laps and %s: %d stars, %d crowns" % x); ok(v.now().failed, "the visit ends on a miss")
	var c := visit(j, 0, 0.2); for i in Run.CONTINUES: ok(c.can_continue(), "continue %d" % i); c.revive(); c.now().advance(1e6)
	ok(not c.can_continue(), "continues run out"); ok(visit(j, 2, 0.1).best_combo() > visit(j, 1, 0.0).best_combo(), "combo carries over laps")
	_open = ""
func test_progress() -> void:
	ok(Rules.level_of(0).level == 1 and Rules.level_of(200).level == 2 and Rules.level_of(199).level == 1, "level thresholds")
	Save.data = Save.fresh(); var a: Dictionary = Library.levels[0]; var b: Dictionary = Library.levels[1]
	ok(Game.level_open(a) and not Game.level_open(b), "only the first level is open"); ok(not Game.city_open(Library.cities[1]), "second city is closed")
	var job := level_job(a); var lost := Game.finish(job, visit(job, 0, 0.2)); ok(not lost.won and lost.coins == lost.gold * 3 and not Game.level_open(b), "no star, no progress")
	var c0: int = Save.data.coins; var o := Game.finish(job, visit(job, 1, 0.1))
	ok(o.stars == 3 and o.record and Game.level_open(b) and Game.total_stars() == 3, "stars open the next level"); ok(Save.data.coins == c0 + o.coins and o.coins - o.gold * 3 == o.score / 20000 + 60 + int(a.coins), "first clear pays stars and level reward")
	var again := Game.finish(job, visit(job, 1, 0.1)); ok(again.coins - again.gold * 3 == again.score / 20000 and not again.record, "replay pays only for the score")
	var top := Game.finish(job, visit(job, 4, 0.1)); ok(top.stars == 5 and top.crowns == 2 and top.coins - top.gold * 3 == top.score / 20000 + 40 + 100, "new stars and crowns pay once"); ok(int(Game.best(a.song, a.difficulty).crowns) == 2, "crowns are kept")
	Game.finish(job, visit(job, 0, 0.4)); ok(Game.level_stars(a.id) == 5 and int(Game.best(a.song, a.difficulty).crowns) == 2, "a shorter run never lowers the best")
	Save.data.levels = {}
	for l in Library.in_city("algiers"): Save.data.levels[l.id] = {"stars": 2, "score": 700000}
	ok(Game.city_open(Library.cities[1]) and Game.current_level().number == 21, "stars open the next city")
	for n in range(1, Library.cities.size()): ok(int(Library.cities[n].stars) <= 60 * n, "city %d is reachable with three stars a level" % n)
	Save.data = Save.fresh(); Save.data.songs["night_pulse/medium"] = {"score": 900000, "stars": 3, "accuracy": 0.9, "combo": 50}; var up := {"mode": "free", "id": "", "song": "night_pulse", "difficulty": "medium", "speed": 1.0, "mirror": false, "coins": 0}
	Game.finish(up, visit(up, 1, 0.6)); ok(Game.best("night_pulse", "medium").stars == 4, "records from 0.1 saves upgrade")
	_open = ""
func test_economy() -> void:
	Save.data = Save.fresh(); Save.data.coins = 500; ok(not Game.buy("gold") and Save.data.coins == 500, "cannot overspend"); ok(Game.buy("violet") and Save.data.coins == 200 and Game.equipped("tile").id == "violet", "buy equips"); ok(not Game.buy("violet"), "cannot buy twice")
	Game.equip("gold"); ok(Game.equipped("tile").id == "violet", "cannot use what you do not own")
	ok(Game.claim_gift(100) == 50 and Game.claim_gift(100) == 0, "one gift a day"); ok(Game.claim_gift(101) == 80, "streak grows"); ok(Game.claim_gift(103) == 50, "a missed day resets"); ok(Game.claim_gift(90) == 0, "turning the clock back gives nothing")
	for i in 9: Game.take_ad_coins(200)
	ok(Game.ad_coins_left(200) == 0 and int(Save.data.ad_coins.taken) == 5, "ad coins have a daily limit"); ok(Game.ad_coins_left(201) == 5 and Game.ad_coins_left(199) == 0, "limit renews tomorrow, not by turning the clock back")
	var first: Array = Game.ACHIEVEMENTS[2]; ok(Game.claim(first) == 0, "locked achievement"); Save.data.stats.plays = 25; ok(Game.claim(first) == 200 and Game.claim(first) == 0, "achievement pays once")
	_open = ""
func test_saving() -> void:
	Save.data = Save.fresh(); Save.data.coins = 777; Save._dirty = true; Save.flush(); Save.data.coins = 888; Save._dirty = true; Save.flush(); Save.load_file(); ok(int(Save.data.coins) == 888, "round trip")
	var f := FileAccess.open(Save.path, FileAccess.WRITE); f.store_string("{\"version\":1,\"coi"); f.close(); Save.load_file(); ok(int(Save.data.coins) == 777, "broken file falls back to the backup")
	f = FileAccess.open(Save.path, FileAccess.WRITE); f.store_string("{\"version\":1,\"coins\":5}"); f.close(); Save.load_file(); ok(int(Save.data.coins) == 5 and Save.data.settings.has("offset_ms"), "older saves gain new fields")
	_open = ""
func test_content() -> void:
	ok(Library.levels.size() >= 100, "at least 100 levels"); var ids := {}
	for l in Library.levels: ids[l.id] = 1; ok(not Library.song(l.song).is_empty() and l.difficulty in Rules.DIFFICULTIES, "level " + l.id)
	ok(ids.size() == Library.levels.size(), "level ids are unique")
	for s in Library.songs:
		ok(Library.audio(s.id) != null and absf(Library.audio(s.id).get_length() - s.length) < 0.1, s.id + " audio length"); var last := 0
		for d in Rules.DIFFICULTIES:
			var c := Library.chart(s.id, d); var free := [0.0, 0.0, 0.0, 0.0]; var pt := 0.0; var good := true
			for n in c:
				good = good and n[0] >= pt and n[0] >= 1.5 and n[0] + n[2] < s.length and n[0] >= free[n[1]] - 0.001; pt = n[0]; free[n[1]] = n[0] + n[2] + 0.1
			ok(good, "%s %s chart is playable" % [s.id, d]); ok(c.size() >= last, "%s %s is not easier than the one before" % [s.id, d]); last = c.size()
			ok(perfect(c).score() == 1000000, "%s %s can be cleared perfectly" % [s.id, d])
	for it in Library.shop: ok(it.kind in ["tile", "stage", "fx", "avatar"] and (it.kind == "stage" or ResourceLoader.exists("res://art/%s.png" % it.icon)) and (it.kind != "stage" or ResourceLoader.exists("res://art/%s_thumb.webp" % it.get("art", "backdrop"))), "shop " + it.id)
	_open = ""
func test_text() -> void:
	var f := FileAccess.open("res://i18n/text.csv", FileAccess.READ); var head := f.get_csv_line(); ok(Array(head) == ["keys", "ar", "en", "fr"], "languages"); var keys := {}
	while not f.eof_reached():
		var l := f.get_csv_line()
		if l.size() < 4: continue
		keys[l[0]] = 1; ok(l[1] != "" and l[2] != "" and l[3] != "", "translated: " + l[0]); ok(l[1].count("%") == l[2].count("%") and l[2].count("%") == l[3].count("%"), "placeholders: " + l[0])
	for g in [Library.songs, Library.cities, Library.shop]: for x in g: ok(keys.has(x.id), "name for " + x.id)
	for a in Game.ACHIEVEMENTS: ok(keys.has(a[0]), "name for " + a[0])
	var re := RegEx.create_from_string("\\btr\\(\"([^\"]+)\"\\)")
	for d in ["ui", "play"]: for p in DirAccess.get_files_at("res://src/" + d): if p.ends_with(".gd"): for m in re.search_all(FileAccess.get_file_as_string("res://src/%s/%s" % [d, p])): ok(keys.has(m.get_string(1)), "text key " + m.get_string(1))
	_open = ""
func test_calibration() -> void:
	var t := []; for i in 10: t.append(i * 0.6 + 0.08 + (0.01 if i % 2 else -0.01))
	var r := Settings.median_offset(t, 0.6); ok(r.ok and absi(r.ms - 80) <= 11, "finds an 80 ms delay"); var w := []; for i in 10: w.append(i * 0.43)
	ok(not Settings.median_offset(w, 0.6).ok, "rejects uneven taps")
	_open = ""
func test_challenges() -> void:
	var a := Library.challenge("daily", 1.8e9); ok(a == Library.challenge("daily", a.ends - 1), "same challenge all day"); ok(a.id != Library.challenge("daily", a.ends).id, "changes at midnight UTC")
	var w := Library.challenge("weekly", 1.8e9); ok(Time.get_datetime_dict_from_unix_time(w.ends).weekday == Time.WEEKDAY_MONDAY, "week ends on Monday")
	_open = ""
class FakeClock extends SongClock:
	var t := 0.0
	var glitch := 0.0
	func _ticks() -> float: return t
	func _heard() -> float: return t + 0.02 + glitch
	func step(g := 0.0) -> float: t += 1.0 / 60; glitch = g; sync(); return now() - t
func test_clock() -> void:
	var c := FakeClock.new(); c.player = AudioStreamPlayer.new(); add_child(c.player); c.player.stream = Library.audio("night_pulse"); c.player.play()
	for i in 30: c.step()
	ok(absf(c.step(0.09) - 0.02) < 0.001 and absf(c.step(-0.09) - 0.02) < 0.001, "one torn audio reading does not move the tiles")
	var before := c.now(); var smooth := true
	for i in 20: c.step(-0.3); smooth = smooth and c.now() >= before; before = c.now()
	ok(smooth, "a real stall never rewinds"); ok(absf(c.step(-0.3) + 0.28) < 0.001, "after a stall the clock rejoins the audio"); c.player.queue_free()
	_open = ""
## The whole game loop with real audio: menu -> play -> pause -> resume -> touch.
func test_real_play() -> void:
	var before := _fail; Save.data = Save.fresh(); Save.data.seen_help = true; Save.data.settings.locale = "ar"; var main: Control = load("res://scenes/main.tscn").instantiate(); add_child(main); await get_tree().create_timer(0.4).timeout
	for s in ["songs", "tour", "shop", "me", "home"]: main.show_screen(s); await get_tree().create_timer(0.3).timeout; ok(main.current == s, "opens " + s); ok(main._nav.visible and find_text(main._nav, tr("shop")) != null and main._body.get_theme_constant("margin_bottom") >= 60, "navigation bar on " + s)
	main.play({"mode": "free", "id": "", "song": "night_pulse", "difficulty": "medium", "speed": 1.0, "mirror": false, "coins": 0}); await get_tree().create_timer(0.4).timeout
	var p: Control = main.screen; p.bot = true; ok(not Ads.offered(), "no ad offers without an ad service"); var last := -99.0; var back := 0; var drift := 0.0; var gaps := [1.0, 1.0, 1.0]; await get_tree().create_timer(0.6).timeout; var end := Time.get_ticks_msec() + 5000  # skip device start-up, inside the silent lead-in
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame; var n: float = p.clock.now(); if n < last: back += 1
		last = n; gaps.pop_front(); gaps.append(absf(n - p.clock._heard()))
		if gaps[0] < 1.0: drift = maxf(drift, gaps.min())  # lasting for 3 frames; single raw readings can be torn
	ok(back == 0, "song time never runs backwards (%d)" % back); ok(drift < 0.045, "clock stays with the audio (%.3f s)" % drift); ok(p.round_.counts[0] > 3 and p.round_.counts[3] == 0, "bot hits every tile in real time")
	p.pause(); await get_tree().create_timer(0.2).timeout; var at: float = p._music.get_playback_position(); await get_tree().create_timer(0.4).timeout; ok(absf(p._music.get_playback_position() - at) < 0.03, "pause stops the music")
	main.close_dialog(); p._count_in(); await get_tree().create_timer(2.3).timeout; ok(p._state == "playing" and p._music.get_playback_position() > at, "resume continues"); p.bot = false
	var vp := get_viewport().get_visible_rect().size
	for l in 4:
		var on: Vector2 = p.stage._cam.unproject_position(Vector3((l - 1.5) * Stage.LANE, 0, -3)); ok(p.stage.lane_at(on) == l, "touch on the runway, lane %d" % l); ok(p.stage.lane_at(Vector2(p.stage._cam.unproject_position(Vector3((l - 1.5) * Stage.LANE, 0, 0)).x, vp.y * 0.95)) == l, "touch at the bottom, lane %d" % l)
	p.bot = false; p.round_.tap(0, 0); var nx: int = p.round_._next; while p.clock.now() < p.round_.t[nx] - 0.25: await get_tree().process_frame
	OS.delay_msec(450); await get_tree().process_frame; await get_tree().process_frame; p.bot = true; await get_tree().create_timer(0.3).timeout; ok(p._state == "playing" and p.round_.counts[3] == 0, "a frozen frame does not cost the run"); p.bot = false
	Save.data.boost.shields = 0
	# miss -> ad skipped -> ad watched -> back at the same tile -> next lap -> results
	var ads := FakeAds.new(); Ads.attach(ads); await get_tree().process_frame; ads.earn = false
	var limit := Time.get_ticks_msec() + 9000
	while p._state != "missed" and Time.get_ticks_msec() < limit: await get_tree().process_frame
	ok(p._state == "missed", "a missed tile stops the show"); await get_tree().create_timer(0.9).timeout; ok(main._dialog != null and p._music.stream_paused, "continue is offered")
	var tile: int = p.round_.missed; var b := find_text(main._dialog, tr("continue_ad")); b.pressed.emit(); await get_tree().create_timer(0.1).timeout; ok(ads.shown == 1 and p.round_.failed, "closing the ad early gives nothing")
	ads.earn = true; b.pressed.emit(); await get_tree().create_timer(0.3).timeout; ok(ads.shown == 2 and not p.round_.failed and main._dialog == null, "watching it continues"); p.bot = true
	await get_tree().create_timer(4.2).timeout; ok(p._state == "playing" and p.round_.results[tile] == 0, "the missed tile comes back and can be hit"); ok(not AudioServer.is_bus_mute(0), "sound is back after the ad")
	for i in p.round_.size(): if p.round_.state[i] == Round.WAITING: p.round_.advance(p.round_.t[i] - 0.01); p.round_.tap(p.round_.lane[i], p.round_.t[i])
	p.round_.advance(1e6); p._end = 0.0; await get_tree().create_timer(3.5).timeout; ok(p.run.lap == 1 and p._state == "playing" and absf(p._music.pitch_scale - Run.rate_at(1)) < 0.001, "the next lap starts, faster"); ok(p.run.stars() == 3 and p.round_.counts[0] > 0 and p.round_.counts[3] == 0, "bot keeps time at the higher speed")
	n_drift(p); Save.data.boost.shields = 1; var warned := false; var stop := Time.get_ticks_msec() + 8000
	while Game.shields() > 0 and Time.get_ticks_msec() < stop:
		for l in 4: if not p.round_.failed: p.touch(l, -1, p.clock.now())
		warned = warned or p.round_.slips == 1; await get_tree().process_frame
	ok(warned and Game.shields() == 0 and p._state == "playing" and not p._music.stream_paused, "two empty taps use up the shield and the song goes on"); stop = Time.get_ticks_msec() + 8000
	while p._state == "playing" and Time.get_ticks_msec() < stop:
		for l in 4: if not p.round_.failed: p.touch(l, -1, p.clock.now())
		await get_tree().process_frame
	ok(p._state == "missed" and p._why == "slip_title", "without a shield two empty taps end the show"); await get_tree().create_timer(1.0).timeout; main.close_dialog()
	p.pause(); p._leave(); await get_tree().create_timer(0.6).timeout; ok(main.current == "results" and Game.best("night_pulse", "medium").stars == 3, "quitting keeps earned stars")
	var c0: int = Save.data.coins; var dbl := find_text(main.screen, tr("double_coins") % main.screen.args.out.coins); ok(dbl != null, "double coins is offered")
	if dbl: dbl.pressed.emit(); await get_tree().create_timer(0.2).timeout; ok(Save.data.coins == c0 + main.screen.args.out.coins and not dbl.is_visible_in_tree(), "doubling pays once")
	Ads._plugin = null; Ads.ready_now = false
	print("ok    " if _fail == before else "FAIL  ", "real_play (clock drift %.1f ms)" % (drift * 1000)); main.queue_free()
	_open = ""
func n_drift(p: Control) -> void: ok(absf(p.clock.now() - p.clock._heard()) < 0.1, "clock follows the faster song")
func find_text(n: Node, text: String) -> Button:
	if n is Label and n.text == text:
		while n and not n is Button: n = n.get_parent()
		return n
	for c in n.get_children(): var b := find_text(c, text); if b: return b
	return null

func test_merge() -> void:
	var a := Save.fresh(); var b := Save.fresh(); a.xp = 10; b.xp = 900; a.coins = 700; a.owned.append("x"); b.owned.append("y"); a.name = "Sami"
	a.songs = {"s/medium": {"score": 5, "stars": 2, "grade": "S"}}; b.songs = {"s/medium": {"score": 9, "stars": 1, "grade": "B"}, "t/medium": {"score": 1, "stars": 1, "grade": "C"}}
	a.missions = {"day": 5, "progress": {"play": 2}, "claimed": [0]}; b.missions = {"day": 5, "progress": {"play": 3}, "claimed": [1]}; a.gift = {"day": 3, "streak": 1}; b.gift = {"day": 4, "streak": 2}
	a.season = {"id": 9, "points": 50, "claimed": [1]}; b.season = {"id": 8, "points": 900, "claimed": [1, 2]}; a.duel.plays = 4; a.duel.trophies = 90; b.duel.plays = 9; b.duel.trophies = 60; a.festival = {"id": "festival_7", "stars": {"f": 1}, "claimed": false}; b.festival = {"id": "festival_12", "stars": {}, "claimed": false}
	var over_wire: Dictionary = JSON.parse_string(JSON.stringify(b)); var m := Merge.saves(a, over_wire)
	ok(m.xp == 900 and m.coins == 700 and "x" in m.owned and "y" in m.owned and m.owned.size() == a.owned.size() + 1 and m.name == "Sami", "the best of both")
	ok(m.songs["s/medium"].score == 9 and m.songs["s/medium"].stars == 2 and m.songs["s/medium"].grade == "S" and m.songs.has("t/medium"), "songs keep every best")
	ok(m.missions.progress.play == 3 and m.missions.claimed.size() == 2 and m.gift.day == 4 and m.gift.streak == 2, "the same day adds up, a later day wins")
	ok(m.season.id == 9 and m.season.points == 50 and m.duel.trophies == 60 and m.festival.id == "festival_12", "seasons, duels and festivals")
	ok(Merge.saves(Save.fresh(), over_wire).duel.trophies == 60 and Merge.saves(a, {}).xp == 10 and Merge.saves(a, {"xp": "many", "songs": [], "owned": 3}).xp == 10, "empty and broken saves change nothing")
	var twice := Merge.saves(m, JSON.parse_string(JSON.stringify(m))); ok(JSON.stringify(twice, "", true) == JSON.stringify(JSON.parse_string(JSON.stringify(m)), "", true) or twice.xp == m.xp and twice.songs.size() == m.songs.size(), "joining again changes nothing")
	_open = ""
func test_server_off() -> void:
	var c: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/server.json")); ok(c.has("url") and c.has("key") and c.email is bool and not "service_role" in str(c) and not "secret" in str(c.key), "only the public address and key ship with the game")
	Cloud.setup("", "")
	ok(not Cloud.on() and not Cloud.signed_in() and not Cloud.is_processing(), "without a server the account is off"); var main: Control = load("res://scenes/main.tscn").instantiate(); add_child(main)
	for s in ["home", "me"]:
		var x: Control = main.SCREENS[s].new(); x.main = main; main.add_child(x); var words := x.find_children("*", "Label", true, false).map(func(l): return l.text)
		ok(words.size() > 5 and not tr("account_off") in words and not tr("ranking") in words, "%s offers nothing that needs a server" % s); x.free()
	main.free(); _open = ""
func test_countries() -> void:
	var all := Countries.all(); ok(all.size() > 230 and all.all(func(r): return r.size() == 4 and r[0].length() == 2 and r.all(func(x): return x != "")), "country names"); ok(Countries.search("alger").any(func(r): return r[0] == "DZ") and Countries.search("الجزائر")[0][0] == "DZ" and Countries.search("zzzz").is_empty(), "country search"); _open = ""
