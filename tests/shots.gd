extends Node
## Screenshots every screen: godot res://tests/shots.tscn -- <out dir> [locale]   (size: --resolution WxH)
func _ready() -> void:
	var a := OS.get_cmdline_user_args(); var out: String = a[0]; var loc: String = a[1] if a.size() > 1 else "ar"
	var part: String = a[2] if a.size() > 2 else ""; Save.path = "user://shots%s.json" % part; Save.data = Save.fresh(); Save.data.settings.locale = loc; Save.data.name = "سامي"; Save.data.coins = 12480; Save.data.xp = 9000; Save.data.seen_help = true; Save.data.festival = {"id": Library.festival().id, "stars": {"0": 5, "1": 3}, "claimed": false}; Save.data.marathon = {"score": 4210000, "songs": 4}; Save.data.favorites = ["sahara_rave"]
	for i in 107: Save.data.levels[Library.levels[i].id] = {"stars": 5 if i % 4 else 3, "score": 800000}
	var main: Control = load("res://scenes/main.tscn").instantiate(); add_child(main); await wait(0.8); await snap(out + "/home.png")
	var j := {"mode": "level", "song": "night_pulse", "difficulty": "advanced", "speed": 1.0, "mirror": false, "coins": 40, "id": "oran_08"}
	Ads.attach(FakeAds.new())
	if part == "2": await more(main, out, j); get_tree().quit(); return
	if part in ["4", "5"]: await stages(main, out, j, part); get_tree().quit(); return
	if part == "7": await fun(main, out); get_tree().quit(); return
	if part == "a": await library(main, out); get_tree().quit(); return
	if part in ["8", "9", "b", "c"]: await stages(main, out, j, part); get_tree().quit(); return
	if part == "6": await rivals(main, out); get_tree().quit(); return
	if part == "3": await extras(main, out); get_tree().quit(); return
	main.play(j); await wait(0.4); var pl: Control = main.screen; pl.bot = true; pl.clock.player.seek(38.0)
	for i in pl.round_.size(): if pl.round_.t[i] < 37.9: pl.round_.advance(pl.round_.t[i] - 0.01); pl.tap(pl.round_.lane[i], pl.round_.t[i])
	await wait(2.2); await snap(out + "/play.png")
	for i in pl.round_.size(): if pl.round_.state[i] == Round.WAITING: pl.round_.advance(pl.round_.t[i] - 0.05); pl.round_.tap(pl.round_.lane[i], pl.round_.t[i] + (0.08 if i % 7 == 0 else 0.01))
	pl.round_.advance(999.0); pl._end = 0.0; await wait(1.3); await snap(out + "/play2.png"); await wait(1.5); pl.bot = false; await wait(2.6); await snap(out + "/missed.png")
	main.close_dialog(); pl.run.revive(); play(pl.round_, 1.0); pl.run.next_lap(); play(pl.run.now(), 1.0); pl.run.next_lap(); play(pl.run.now(), 0.4); pl._finish(); await wait(2.8); await snap(out + "/results.png")
	Game.add_wide(12); for s in ["songs", "tour", "shop", "me"]: preload("res://src/ui/songs.gd").picked = "sahara_rave"; main.show_screen(s); await wait(0.7); await snap(out + "/%s.png" % s)
	main.show_screen("home"); await wait(0.5); Settings.open(main); await wait(0.4); await snap(out + "/settings.png"); get_tree().quit()
## More parts, so they can run at once: shop tabs, missions and the painted stages.
func more(main: Control, out: String, j: Dictionary) -> void:
	for t in ["tile", "stage", "fx", "avatar"]: preload("res://src/ui/shop.gd").tab = t; main.show_screen("shop"); await wait(0.6); await snap(out + "/shop_%s.png" % t)
	main.show_screen("home"); await wait(0.5); main.screen._open_missions(); await wait(0.4); await snap(out + "/missions.png"); main.close_dialog()
	await stages(main, out, j, "2")
func stages(main: Control, out: String, j: Dictionary, part: String) -> void:
	for t in ["stage_sunset", "stage_sahara", "stage_space"] if part == "2" else ["stage_neon", "stage_ocean", "stage_aurora", "stage_volcano"] if part == "4" else ["stage_pirate", "stage_haunted", "stage_disco", "stage_opera"] if part == "b" else ["stage_algiers", "stage_giza", "stage_moonbase", "stage_clouds"] if part == "c" else ["stage_sakura", "stage_timgad", "stage_football", "stage_funfair"] if part == "8" else ["stage_fireworks", "stage_dragon", "stage_ice", "stage_island"] if part == "9" else ["stage_candy", "stage_casbah", "stage_jungle", "stage_cyber"]:
		Save.data.owned.append(t); Save.data.equipped.stage = t; main.play(j.merged({"song": "kalinka", "difficulty": "expert"}, true)); await wait(0.4); var q: Control = main.screen; q.bot = true; await wait(5.0); if t == "stage_sahara": for l in 4: q.round_.slip(l, q.clock.now())
		q.round_.combo = 60; await wait(0.3 if t == "stage_sahara" else 0.7); await snap(out + "/%s.png" % t); q.bot = false; q.pause(); q._leave(); await wait(0.5)
func rivals(main: Control, out: String) -> void:
	Save.data.duel.merge({"trophies": 640, "league": 2, "wins": 23, "plays": 31, "streak": 4}, true); Season.add(1130); for n in 9: Season.claim(n + 1)
	main.reload(); await wait(0.6); await snap(out + "/home2.png"); main.screen._open_duel(); await wait(0.4); await snap(out + "/duel.png"); main.close_dialog(); main.show_screen("season"); await wait(0.7); await snap(out + "/season.png")
	Save.data.owned.append("prism"); Save.data.equipped.tile = "prism"; Save.data.owned.append("stage_champion"); Save.data.equipped.stage = "stage_champion"
	main.play({"mode": "duel", "id": "", "song": "stadium", "difficulty": "advanced", "speed": 1.0, "mirror": false, "coins": 0, "skill": 0.6, "seed": 3}); await wait(0.4); var p: Control = main.screen; p.bot = true; var i: int = range(p.round_.size()).filter(func(k): return p.round_.swipe[k] != 0)[1]
	for k in i - 2: p.round_.advance(p.round_.t[k] - 0.01); p.round_.tap(p.round_.lane[k], p.round_.t[k]); p.round_.swipe_to(p.round_.lane[k], p.round_.swipe[k])
	p.clock.player.seek(p.round_.t[i] - 1.1); await wait(0.5); await snap(out + "/duel_play.png"); play(p.round_, 1.0); p._end = 0.0; await wait(2.0); await snap(out + "/duel_end.png")
func library(main: Control, out: String) -> void:
	var Songs := preload("res://src/ui/songs.gd"); Songs.picked = "algiers_sun"; main.show_screen("songs"); await wait(0.7); await snap(out + "/songs2.png"); main.screen._practice(Library.song("algiers_sun")); await wait(0.4); await snap(out + "/practice.png"); main.close_dialog()
	Songs.listing = true; Songs.order = "newest"; main.reload(); await wait(0.6); await snap(out + "/list.png"); Songs.words = "نور"; Songs.words = "ليالي"; main.reload(); await wait(0.6); await snap(out + "/search.png"); Songs.listing = false; Songs.words = ""
	preload("res://src/ui/shop.gd").tab = "stage"; Save.data.settings.shuffle = true; main.show_screen("shop"); await wait(0.7); await snap(out + "/shuffle.png")
	main.play({"mode": "practice", "id": "", "song": "sax_nights", "difficulty": "medium", "speed": 1.0, "mirror": false, "coins": 0, "rate": 0.8}); await wait(7.5); await snap(out + "/practice_play.png"); main.screen._end = 0.0; await wait(1.0); await snap(out + "/practice_end.png")
func fun(main: Control, out: String) -> void:
	main.screen._open_party(); await wait(0.4); await snap(out + "/party.png"); main.close_dialog(); main.show_screen("shop"); await wait(0.6); await snap(out + "/shop_wheel.png"); WheelView.open(main); await wait(0.4); await snap(out + "/wheel.png"); var bs := main.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree()); bs[-2].pressed.emit(); await wait(3.8); await snap(out + "/wheel_won.png"); main.close_dialog()
	for name in ["ghost", "wave", "turbo", "tilt", "fog"]:
		var sd := range(200).filter(func(k): return Party.trick(k, 0, 0) == name)[0] as int
		main.play({"mode": "party", "id": "", "song": "pop_star", "difficulty": "advanced", "speed": 1.0, "mirror": false, "coins": 0, "seed": sd}); await wait(0.4); var p: Control = main.screen; p.bot = true; var at := Party.FIRST + 1.0
		for i in p.round_.size(): if p.round_.t[i] < at - 0.1: p.round_.advance(p.round_.t[i] - 0.01); p.round_.tap(p.round_.lane[i], p.round_.t[i]); p.round_.swipe_to(p.round_.lane[i], p.round_.swipe[i])
		p.clock.player.seek(at); await wait(2.6); await snap(out + "/trick_%s.png" % name); p.bot = false; p.pause(); p._leave(); await wait(0.5)
	main.play({"mode": "free", "id": "", "song": "night_drift", "difficulty": "advanced", "speed": 1.0, "mirror": false, "coins": 0}); await wait(0.4); var q: Control = main.screen; q.bot = true; await wait(3.0); q.round_.combo = 200; q._on_judged(0, 0, 0.0); await wait(0.45); await snap(out + "/celebrate.png")
func extras(main: Control, out: String) -> void:
	Festival.open(main); await wait(0.4); await snap(out + "/festival.png"); main.screen._open_marathon(); await wait(0.4); await snap(out + "/marathon.png"); Help.open(main, tr("start"), func(): pass); await wait(0.4); await snap(out + "/help.png"); main.close_dialog()
	main.play(Game.marathon_job()); await wait(0.4); var m: Control = main.screen; m.bot = true; await wait(5.5); await snap(out + "/marathon_play.png"); play(m.run.now(), 1.0); m.run.next_lap(); play(m.run.now(), 0.3); m._finish(); await wait(1.6); await snap(out + "/marathon_end.png")
## Nothing is drawn while waiting, only the last frames before a capture; without a GPU that is most of the time.
func wait(s: float) -> void:
	RenderingServer.render_loop_enabled = false; await get_tree().create_timer(s).timeout; RenderingServer.render_loop_enabled = true
	for i in 4: await get_tree().process_frame
func snap(p: String) -> void: await get_tree().process_frame; RenderingServer.force_draw(); get_viewport().get_texture().get_image().save_png(p)
func play(r: Round, part: float) -> void:
	for i in ceili(r.size() * part): if r.state[i] == Round.WAITING: r.advance(r.t[i] - 0.05); r.tap(r.lane[i], r.t[i] + 0.01); r.swipe_to(r.lane[i], r.swipe[i])
	r.advance(999.0)
