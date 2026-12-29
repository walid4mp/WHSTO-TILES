extends Node
## godot --headless res://tests/run.tscn   -> exit code 0 when everything passes
var _fail := 0
var _n := 0
func ok(c: bool, what: String) -> void:
	_n += 1
	if not c: _fail += 1; printerr("FAIL  ", what)

func _ready() -> void:
	Save.path = "user://test_save_%d.json" % OS.get_process_id()  # parallel runs must not share a file
	for p in ["", ".bak", ".tmp"]: DirAccess.remove_absolute(Save.path + p)
	Save.data = Save.fresh()
	for t in ["judge", "scoring", "holds", "failing", "progress", "economy", "saving", "content", "text", "calibration", "challenges", "clock"]:
		var before := _fail; call("test_" + t); print("ok    " if _fail == before else "FAIL  ", t)
	await test_real_play()
	for p in ["", ".bak", ".tmp"]: DirAccess.remove_absolute(Save.path + p)
	print("%d checks, %d failed" % [_n, _fail]); get_tree().quit(1 if _fail else 0)

func perfect(notes: Array, dt := 0.0) -> Round:
	var r := Round.new(notes)
	for i in r.size(): r.advance(r.t[i] + dt - 0.001); r.tap(r.lane[i], r.t[i] + dt)
	r.advance(1e6); return r

func test_judge() -> void:
	for x in [[0.0, 0], [0.05, 0], [-0.05, 0], [0.09, 1], [-0.15, 2], [0.2, 3]]: ok(Rules.judge(x[0]) == x[1], "judge %s" % x[0])
	var r := Round.new([[1.0, 2, 0]])
	ok(r.tap(1, 1.0) == -1, "wrong lane is ignored"); ok(r.tap(2, 0.7) == -1, "far too early is ignored"); ok(r.tap(2, 1.01) == 0, "right lane hits"); ok(r.tap(2, 1.02) == -1, "a note is hit once")
	var m := Round.new([[1.0, 0, 0]], "advanced", true); ok(m.lane[0] == 3, "mirror flips lanes")
func test_scoring() -> void:
	var notes := []; for i in 80: notes.append([1.0 + i * 0.5, i % 4, 0])
	var p := perfect(notes); ok(p.score() == 1000000 and p.best_combo == 80 and p.accuracy() == 1.0, "all perfect is one million")
	var g := perfect(notes, 0.08); ok(g.counts[1] == 80 and g.score() == 750000, "all great is 750,000"); ok(Rules.stars(g.score()) == 2, "all great is two stars")
	var idle := Round.new(notes, "beginner"); idle.advance(1e6); ok(idle.counts[3] == 80 and idle.score() == 0 and idle.finished(), "no input scores zero")
func test_holds() -> void:
	var r := Round.new([[1.0, 0, 2.0]]); r.tap(0, 1.0); ok(r.state[0] == Round.HOLDING, "hold starts"); r.release(0, 2.0); var half := r.score(); ok(half > 500000 and half < 800000, "half a hold is partial")
	var f := Round.new([[1.0, 0, 2.0]]); f.tap(0, 1.0); f.advance(3.01); ok(f.score() == 1000000 and f.finished(), "full hold")
	var e := Round.new([[1.0, 0, 2.0]]); e.tap(0, 1.0); e.release(0, 2.9); ok(e.score() == 1000000, "a slightly early release is forgiven")
func test_failing() -> void:
	var notes := []; for i in 40: notes.append([1.0 + i, i % 4, 0])
	var r := Round.new(notes, "expert"); r.advance(9.0); ok(not r.failed, "seven misses survive"); r.advance(16.0); ok(r.failed, "a dozen misses end the show")
func test_progress() -> void:
	ok(Rules.level_of(0).level == 1 and Rules.level_of(200).level == 2 and Rules.level_of(199).level == 1, "level thresholds")
	Save.data = Save.fresh(); var a: Dictionary = Library.levels[0]; var b: Dictionary = Library.levels[1]
	ok(Game.level_open(a) and not Game.level_open(b), "only the first level is open"); ok(not Game.city_open(Library.cities[1]), "second city is closed")
	var job := a.duplicate(); job.mode = "level"; var r := perfect(Library.chart(a.song, a.difficulty)); var c0: int = Save.data.coins; var o := Game.finish(job, r)
	ok(o.stars == 3 and o.record and Game.level_open(b) and Game.total_stars() == 3, "clearing opens the next level"); ok(Save.data.coins == c0 + o.coins and o.coins == 50 + 60 + int(a.coins), "first clear pays stars and level reward")
	var again := Game.finish(job, r); ok(again.coins == 50 and not again.record, "replay pays only for the score")
	var bad := Round.new(Library.chart(a.song, a.difficulty)); bad.advance(1e6); var x := Game.finish(job, bad); ok(not x.won and x.stars == 0 and x.coins == 0 and Game.level_stars(a.id) == 3, "a bad run never lowers the best")
	for l in Library.in_city("algiers"): Save.data.levels[l.id] = {"stars": 2, "score": 700000}
	ok(Game.city_open(Library.cities[1]) and Game.current_level().number == 21, "stars open the next city")
	for n in range(1, Library.cities.size()): ok(int(Library.cities[n].stars) <= 60 * n, "city %d is reachable" % n)
func test_economy() -> void:
	Save.data = Save.fresh(); Save.data.coins = 500; ok(not Game.buy("gold") and Save.data.coins == 500, "cannot overspend"); ok(Game.buy("violet") and Save.data.coins == 200 and Game.equipped("tile").id == "violet", "buy equips"); ok(not Game.buy("violet"), "cannot buy twice")
	Game.equip("gold"); ok(Game.equipped("tile").id == "violet", "cannot use what you do not own")
	ok(Game.claim_gift(100) == 50 and Game.claim_gift(100) == 0, "one gift a day"); ok(Game.claim_gift(101) == 80, "streak grows"); ok(Game.claim_gift(103) == 50, "a missed day resets"); ok(Game.claim_gift(90) == 0, "turning the clock back gives nothing")
	var first: Array = Game.ACHIEVEMENTS[2]; ok(Game.claim(first) == 0, "locked achievement"); Save.data.stats.plays = 25; ok(Game.claim(first) == 200 and Game.claim(first) == 0, "achievement pays once")
func test_saving() -> void:
	Save.data = Save.fresh(); Save.data.coins = 777; Save._dirty = true; Save.flush(); Save.data.coins = 888; Save._dirty = true; Save.flush(); Save.load_file(); ok(int(Save.data.coins) == 888, "round trip")
	var f := FileAccess.open(Save.path, FileAccess.WRITE); f.store_string("{\"version\":1,\"coi"); f.close(); Save.load_file(); ok(int(Save.data.coins) == 777, "broken file falls back to the backup")
	f = FileAccess.open(Save.path, FileAccess.WRITE); f.store_string("{\"version\":1,\"coins\":5}"); f.close(); Save.load_file(); ok(int(Save.data.coins) == 5 and Save.data.settings.has("offset_ms"), "older saves gain new fields")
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
	for it in Library.shop: ok(it.kind in ["tile", "stage", "fx"], "shop " + it.id)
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
func test_calibration() -> void:
	var t := []; for i in 10: t.append(i * 0.6 + 0.08 + (0.01 if i % 2 else -0.01))
	var r := Settings.median_offset(t, 0.6); ok(r.ok and absi(r.ms - 80) <= 11, "finds an 80 ms delay"); var w := []; for i in 10: w.append(i * 0.43)
	ok(not Settings.median_offset(w, 0.6).ok, "rejects uneven taps")
func test_challenges() -> void:
	var a := Library.challenge("daily", 1.8e9); ok(a == Library.challenge("daily", a.ends - 1), "same challenge all day"); ok(a.id != Library.challenge("daily", a.ends).id, "changes at midnight UTC")
	var w := Library.challenge("weekly", 1.8e9); ok(Time.get_datetime_dict_from_unix_time(w.ends).weekday == Time.WEEKDAY_MONDAY, "week ends on Monday")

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

## The whole game loop with real audio: menu -> play -> pause -> resume -> touch.
func test_real_play() -> void:
	var before := _fail; Save.data = Save.fresh(); Save.data.settings.locale = "ar"; var main: Control = load("res://scenes/main.tscn").instantiate(); add_child(main); await get_tree().create_timer(0.4).timeout
	for s in ["songs", "tour", "shop", "me", "home"]: main.show_screen(s); await get_tree().create_timer(0.3).timeout; ok(main.current == s, "opens " + s)
	main.play({"mode": "free", "id": "", "song": "night_pulse", "difficulty": "medium", "speed": 1.0, "mirror": false, "coins": 0}); await get_tree().create_timer(0.4).timeout
	var p: Control = main.screen; p.bot = true; var last := -99.0; var back := 0; var drift := 0.0; var gaps := [1.0, 1.0, 1.0]; await get_tree().create_timer(0.6).timeout; var end := Time.get_ticks_msec() + 5000  # skip device start-up, inside the silent lead-in
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame; var n: float = p.clock.now(); if n < last: back += 1
		last = n; gaps.pop_front(); gaps.append(absf(n - p.clock._heard()))
		if gaps[0] < 1.0: drift = maxf(drift, gaps.min())  # lasting for 3 frames; single raw readings can be torn
	ok(back == 0, "song time never runs backwards (%d)" % back); ok(drift < 0.045, "clock stays with the audio (%.3f s)" % drift); ok(p.round_.counts[0] > 3 and p.round_.counts[3] == 0, "bot hits every tile in real time")
	p.pause(); await get_tree().create_timer(0.2).timeout; var at: float = p._music.get_playback_position(); await get_tree().create_timer(0.4).timeout; ok(absf(p._music.get_playback_position() - at) < 0.03, "pause stops the music")
	p._resume(); await get_tree().create_timer(2.3).timeout; ok(p._state == "playing" and p._music.get_playback_position() > at, "resume continues"); p.bot = false
	var vp := get_viewport().get_visible_rect().size
	for l in 4:
		var on: Vector2 = p.stage._cam.unproject_position(Vector3((l - 1.5) * Stage.LANE, 0, -3)); ok(p.stage.lane_at(on) == l, "touch on the runway, lane %d" % l); ok(p.stage.lane_at(Vector2(p.stage._cam.unproject_position(Vector3((l - 1.5) * Stage.LANE, 0, 0)).x, vp.y * 0.95)) == l, "touch at the bottom, lane %d" % l)
	print("ok    " if _fail == before else "FAIL  ", "real_play (clock drift %.1f ms)" % (drift * 1000)); main.queue_free()
