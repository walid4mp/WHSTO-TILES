extends Node
## Screenshots every screen: godot res://tests/shots.tscn -- <out dir> [locale]   (size: --resolution WxH)
func _ready() -> void:
	var a := OS.get_cmdline_user_args(); var out: String = a[0]; var loc: String = a[1] if a.size() > 1 else "ar"
	Save.path = "user://shots.json"; Save.data = Save.fresh(); Save.data.settings.locale = loc; Save.data.name = "سامي"; Save.data.coins = 12480; Save.data.xp = 9000
	for i in 107: Save.data.levels[Library.levels[i].id] = {"stars": 5 if i % 4 else 3, "score": 800000}
	var main: Control = load("res://scenes/main.tscn").instantiate(); add_child(main); await wait(0.8); await snap(out + "/home.png")
	var j := {"mode": "level", "song": "night_pulse", "difficulty": "advanced", "speed": 1.0, "mirror": false, "coins": 40, "id": "oran_08"}
	Ads.attach(FakeAds.new()); main.play(j); await wait(0.4); var pl: Control = main.screen; pl.bot = true; pl.clock.player.seek(38.0)
	for i in pl.round_.size(): if pl.round_.t[i] < 37.9: pl.tap(pl.round_.lane[i], pl.round_.t[i]); pl.round_.advance(pl.round_.t[i] + pl.round_.hold[i])
	await wait(2.2); await snap(out + "/play.png")
	for i in pl.round_.size(): if pl.round_.state[i] == Round.WAITING: pl.round_.advance(pl.round_.t[i] - 0.05); pl.round_.tap(pl.round_.lane[i], pl.round_.t[i] + (0.08 if i % 7 == 0 else 0.01)); pl.round_.advance(pl.round_.t[i] + pl.round_.hold[i] + 0.02)
	pl.round_.advance(999.0); pl._end = 0.0; await wait(1.3); await snap(out + "/play2.png"); await wait(1.5); pl.bot = false; await wait(2.6); await snap(out + "/missed.png")
	main.close_dialog(); pl.run.revive(); play(pl.round_, 1.0); pl.run.next_lap(); play(pl.run.now(), 1.0); pl.run.next_lap(); play(pl.run.now(), 0.4); pl._finish(); await wait(2.8); await snap(out + "/results.png")
	for s in ["songs", "tour", "shop", "me"]: preload("res://src/ui/songs.gd").picked = "drum_market"; main.show_screen(s); await wait(0.7); await snap(out + "/%s.png" % s)
	main.show_screen("home"); await wait(0.5); Settings.open(main); await wait(0.4); await snap(out + "/settings.png"); get_tree().quit()
func wait(s: float) -> void: await get_tree().create_timer(s).timeout
func snap(p: String) -> void: await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png(p)
func play(r: Round, part: float) -> void:
	for i in ceili(r.size() * part): if r.state[i] == Round.WAITING: r.advance(r.t[i] - 0.05); r.tap(r.lane[i], r.t[i] + 0.01); r.advance(r.t[i] + r.hold[i] + 0.02)
	r.advance(999.0)
