class_name Settings
## Settings dialog and the tap-along timing calibration.

static func open(main: Control) -> void:
	var s: Dictionary = Save.data.settings; var v := UI.col(14); v.add_child(UI.label(main.tr("settings"), 22, 800, Color.WHITE, true))
	var lang := UI.row(8)
	for l in [["ar", "العربية"], ["en", "English"], ["fr", "Français"]]:
		lang.add_child(UI.grow(UI.button(l[1], func(): s.locale = l[0]; Save.touch(); main.set_locale(l[0]); main.close_dialog(); main.reload(), {"style": "main" if TranslationServer.get_locale() == l[0] else "soft", "h": 46, "size": 14, "r": 14})))
	v.add_child(lang)
	v.add_child(_slider(main.tr("music_vol"), s, "music", 0, 1, 0.05, func(x): return "%d%%" % roundi(x * 100)))
	v.add_child(_slider(main.tr("sfx_vol"), s, "sfx", 0, 1, 0.05, func(x): return "%d%%" % roundi(x * 100)))
	v.add_child(_slider(main.tr("tile_speed"), s, "speed", 0.7, 1.6, 0.1, func(x): return "x%.1f" % x))
	var sw := CheckButton.new(); sw.button_pressed = s.haptics; sw.custom_minimum_size = Vector2(60, 44); sw.toggled.connect(func(on): s.haptics = on; Save.touch(); Sound.buzz(30))
	v.add_child(UI.add(UI.row(), [UI.fit(UI.label(main.tr("haptics"), 15, 600)), sw]))
	var li := CheckButton.new(); li.button_pressed = s.lite; li.custom_minimum_size = Vector2(60, 44); li.toggled.connect(func(on): s.lite = on; Save.touch())
	v.add_child(UI.add(UI.row(), [UI.add(UI.grow(UI.col(0)), [UI.label(main.tr("lite"), 15, 600), UI.wrap(UI.label(main.tr("lite_help"), 12, 500, UI.MUTE))]), li]))
	v.add_child(UI.add(UI.row(8), [UI.add(UI.grow(UI.col(0)), [UI.label(main.tr("timing"), 15, 600), UI.wrap(UI.label(main.tr("timing_now") % int(s.offset_ms), 12, 500, UI.MUTE))]), UI.button(main.tr("calibrate"), func(): calibrate(main), {"style": "soft", "h": 46, "w": 92, "size": 14, "r": 14})]))
	v.add_child(UI.add(UI.row(10), [UI.grow(UI.button(main.tr("help"), func(): Help.open(main, main.tr("close"), func(): pass), {"style": "soft", "size": 15})), UI.grow(UI.button(main.tr("close"), main.close_dialog))])); v.add_child(legal()); v.add_child(UI.wrap(UI.label(main.tr("credits"), 12, 500, UI.MUTE, true))); main.dialog(v)

## The public pages, in the player's language.
static func page_url(page: String) -> String:
	var l := TranslationServer.get_locale().left(2); return "https://whsto.com/%sapps/whsto-tiles/%s/" % ["" if l == "ar" else l + "/", page]
static func legal() -> Control:
	var r := UI.row(10)
	for p in ["privacy", "terms"]: r.add_child(UI.grow(UI.button(TranslationServer.translate(p), OS.shell_open.bind(page_url(p)), {"style": "soft", "h": 44, "size": 13, "r": 14})))
	return r

static func _slider(t: String, s: Dictionary, k: String, a: float, b: float, step: float, show: Callable) -> Control:
	var n := UI.number(show.call(s[k]), 14, 700, UI.SKY); var h := HSlider.new(); h.min_value = a; h.max_value = b; h.step = step; h.value = s[k]; h.custom_minimum_size.y = 34
	h.add_theme_stylebox_override("slider", UI.box(Color("0b0923"), 5, Vector2(5, 5)))
	for x in ["grabber_area", "grabber_area_highlight"]: h.add_theme_stylebox_override(x, UI.box(Color("4f8dff"), 5, Vector2(5, 5)))
	h.value_changed.connect(func(x): s[k] = x; n.text = show.call(x); Sound.apply(); Save.touch())
	return UI.add(UI.col(0), [UI.add(UI.row(), [UI.fit(UI.label(t, 15, 600)), n]), h])

## Steady beat with a known period; the median tap error becomes the offset.
static func median_offset(taps: Array, period: float) -> Dictionary:
	var e := taps.map(func(t): return t - roundf(t / period) * period); e.sort()
	var m: float = e[e.size() / 2]; var spread: float = e[int(e.size() * 0.8)] - e[int(e.size() * 0.2)]
	return {"ms": roundi(m * 1000), "ok": spread < 0.09}

static func calibrate(main: Control) -> void:
	var p := AudioStreamPlayer.new(); p.stream = load("res://audio/sfx/metronome.wav"); p.bus = "Music"; main.add_child(p); var clock := SongClock.new(); clock.player = p; var taps := []
	var help := UI.wrap(UI.label(main.tr("cal_help"), 19, 700, Color.WHITE, true)); var count := UI.label(main.tr("cal_n") % 0, 16, 600, UI.SKY, true)
	var pad := UI.button("", func(): pass, {"icon": "music", "isize": 64, "h": 190, "r": 30}); var foot := UI.row(10)
	var reset := UI.button(main.tr("reset"), func(): Save.data.settings.offset_ms = 0; Save.touch(); main.close_dialog(); Settings.open(main), {"style": "soft"}); UI.add(foot, [UI.grow(reset), UI.grow(UI.button(main.tr("close"), main.close_dialog, {"style": "soft"}))])
	pad.button_down.connect(func():
		if not p.playing or taps.size() >= 12: return
		clock.sync(); taps.append(clock.now()); count.text = main.tr("cal_n") % taps.size()
		if taps.size() == 12:
			p.stop(); var r := median_offset(taps.slice(2), 0.6)
			if r.ok: Save.data.settings.offset_ms = r.ms; Save.touch(); count.text = main.tr("cal_done") % r.ms; Sound.play("win")
			else: count.text = main.tr("cal_bad"); taps.clear(); clock.start())
	var box := UI.add(UI.col(16), [help, pad, count, foot]); main.dialog(box, false); box.tree_exited.connect(p.queue_free); clock.start()
