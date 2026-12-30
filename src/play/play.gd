extends Control
## Runs one visit to the stage: audio, clock, touch, HUD, laps, continues and the hand-over to results.

var main: Control
var args := {}
var bot := false  ## tests and demos: plays perfectly
var run: Run
var round_: Round
var clock := SongClock.new()
var stage := Stage.new()
var _music := AudioStreamPlayer.new()
var _trick_n := -1
var _errors := 0  # practice only
var _fingers := {}
var _from := {}   # finger -> where it went down, for swipes
var rival: Duel
var _lead := UI.label("", 14, 700, Color.WHITE, true)
var _tug: Control
var _state := "ready"  # playing, paused, counting, missed, over
var _bpm := 120.0
var _speed := 12.0
var _score := UI.number("0", 40, 800)
var _mult := UI.number("x1", 19, 800, UI.GOLD)
var _word := UI.label("", 44, 900, Color.WHITE, true)
var _combo := UI.label("", 21, 700, Color.WHITE, true)
var _lap := UI.label("", 14, 700, UI.SKY, true)
var _bar := Control.new()
var _bar_fill: Control
var _pins: Array[TextureRect] = []
var _shown := 0.0
var _progress := 0.0
var _stars := 0
var _end := 0.0
var _grace := 0.0  # song seconds of leeway after the device froze: a hitch must never cost the run
var _why := "missed_title"
var _helpers := UI.row(10)
var _gold := 0
var _tick := 0
var _hush := 0.0  # judgement words wait while the lap banner shows

func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT); mouse_filter = MOUSE_FILTER_IGNORE; Input.use_accumulated_input = false
	run = Run.new(args); Cloud.begin(args); add_child(stage)
	_music.bus = "Music"; add_child(_music); clock.player = _music; clock.offset = Save.data.settings.offset_ms / 1000.0
	if args.mode == "duel": rival = Duel.new(args)
	_hud(); DisplayServer.screen_set_keep_on(true); _next_lap()

func _exit_tree() -> void: Input.use_accumulated_input = true; DisplayServer.screen_set_keep_on(false)

func _hud() -> void:
	var gr := Gradient.new(); gr.set_color(0, Color(0.02, 0.01, 0.1, 0.62)); gr.set_color(1, Color(0.02, 0.01, 0.1, 0.0)); var gt := GradientTexture2D.new(); gt.gradient = gr; gt.fill_to = Vector2(0, 1); gt.width = 4; gt.height = 64
	var shade := TextureRect.new(); shade.texture = gt; shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; shade.mouse_filter = MOUSE_FILTER_IGNORE; shade.set_anchors_preset(PRESET_TOP_WIDE); shade.offset_bottom = 190; add_child(shade)  # keeps the score readable over bright skies
	_score.add_theme_constant_override("outline_size", 8); _score.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.2, 0.55))
	var v := UI.col(12); v.set_anchors_preset(PRESET_TOP_WIDE); v.offset_top = main.insets().x + 8 if main else 20.0; add_child(v)
	var r := UI.row(8); r.layout_direction = LAYOUT_DIRECTION_LTR; var pb := UI.button("", pause, {"icon": "pause", "style": Color(0.106, 0.082, 0.314, 0.9), "h": 48, "w": 56, "r": 15}); pb.focus_mode = FOCUS_NONE
	var mc := UI.card(Color(0.106, 0.082, 0.314, 0.9), 15, Vector2(6, 8)); mc.custom_minimum_size = Vector2(56, 48); mc.size_flags_vertical = SIZE_SHRINK_CENTER; mc.add_child(_mult); UI.add(r, [mc, UI.grow(_score), pb]); v.add_child(UI.pad(r, 16))
	_bar.custom_minimum_size.y = 14; _bar.layout_direction = LAYOUT_DIRECTION_LTR; _bar.mouse_filter = MOUSE_FILTER_IGNORE; v.add_child(UI.pad(_bar, 70)); v.add_child(_lap); _helpers.alignment = BoxContainer.ALIGNMENT_CENTER; v.add_child(_helpers); _show_helpers()
	if rival: v.add_child(UI.pad(_versus(), 46)); v.move_child(_helpers, -1)
	for x in [[Color(1, 1, 1, 0.25), Color(1, 1, 1, 0.25)], [Color("7a3cff"), Color("38a8ff")]]:
		var f := UI.fill(x[0], x[1], 3); f.anchor_right = 1.0; f.offset_bottom = 6; _bar.add_child(f); _bar_fill = f
	for l in [_word, _combo]: l.set_anchors_preset(PRESET_CENTER_TOP); l.anchor_top = 0.42 if l == _word else 0.495; l.anchor_bottom = l.anchor_top; l.grow_horizontal = GROW_DIRECTION_BOTH; l.add_theme_constant_override("outline_size", 12); l.add_theme_color_override("font_outline_color", Color(0.06, 0.12, 0.5, 0.8)); add_child(l)
	_word.custom_minimum_size = Vector2(340, 64); _word.pivot_offset = Vector2(170, 32)

## The duel bar: blue is the player's share, pink is the robot's.
func _versus() -> Control:
	var back := UI.fill(UI.PINK, UI.PINK, 5); _tug = UI.fill(Color("38a8ff"), Color("7ad0ff"), 5); var bar := Control.new(); bar.custom_minimum_size.y = 11; bar.layout_direction = LAYOUT_DIRECTION_LTR; bar.mouse_filter = MOUSE_FILTER_IGNORE
	for f in [back, _tug]: f.set_anchors_preset(PRESET_FULL_RECT); bar.add_child(f)
	_tug.anchor_right = 0.5; bar.size_flags_vertical = SIZE_SHRINK_CENTER; _lead.add_theme_constant_override("outline_size", 6); _lead.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.2, 0.7))
	var r := UI.add(UI.row(8), [UI.icon("user", 20, Color("7ad0ff")), UI.grow(bar), UI.icon("robot", 22, UI.PINK)]); r.layout_direction = LAYOUT_DIRECTION_LTR; return UI.add(UI.col(3), [r, _lead])
var _robot_down := false
func _show_versus(now: float, dt: float) -> void:
	var me := run.score(); var it := rival.score(now); _tug.anchor_right = lerpf(_tug.anchor_right, clampf(0.5 + (me - it) / 160000.0, 0.06, 0.94), 1.0 - exp(-8.0 * dt))
	_lead.text = tr("lead_you" if me >= it else "lead_robot") % UI.num(absi(me - it)); _lead.modulate = Color("9fdcff") if me >= it else Color("ffb3c8")
	if not _robot_down and now > rival.fell_at + 0.2: _robot_down = true; _announce(tr("robot_fell"), tr("robot_fell_help") % UI.num(rival.final), 1.6); Sound.play("win"); stage.flash()

func _next_lap() -> void:
	round_ = run.next_lap(); _bpm = Library.song(run.song()).bpm
	if run.lap == 0 or run.marathon(): _music.stream = Library.audio(run.song())
	round_.judged.connect(_on_judged); round_.hold_ended.connect(_on_hold_ended); round_.slipped.connect(_on_slip); _why = "missed_title"; stage.hue = fposmod(run.lap * 0.17, 1.0); stage.fever = 0.0
	_end = round_.t[-1] + round_.hold[-1] + 1.0; _speed = Rules.APPROACH[run.difficulty()] * args.speed * Save.data.settings.speed; stage.speed = _speed; stage.reset(); _progress = 0.0
	for p in _pins: p.queue_free()
	_pins.clear()
	var starry := run.lap < (5 if run.marathon() else 2)
	for at in [1.0] if run.marathon() else Rules.STAR_AT.map(func(s): return s - run.lap).filter(func(s): return s > 0.0 and s <= 1.0) if run.lap < 2 else [1.0]:
		var p := UI.icon("star" if starry else "crown", 20, Color("c9c5ee")); p.anchor_left = at; p.anchor_right = at; p.offset_left = -10; p.offset_right = 10; p.offset_top = -7; p.offset_bottom = 13; p.set_meta("at", at); _bar.add_child(p); _pins.append(p)
	_lap.text = tr("song_n") % [run.lap + 1, tr(run.song())] if run.marathon() else "" if run.lap == 0 else tr("lap_n") % (run.lap + 1) + " • x%.2f" % run.rate()
	if run.marathon():
		_announce(tr(run.song()), tr(run.difficulty()), 1.7)
		if run.lap > 0: Sound.play("win")
	elif run.lap > 0: _announce(tr("lap_n") % (run.lap + 1) if run.lap == 1 else tr("crown_lap"), tr("harder"), 1.7); Sound.play("win")
	if run.practice(): _show_errors()
	clock.rate = run.rate(); _state = "playing"; clock.start()

func _announce(big: String, small: String, sec: float) -> void:
	_hush = sec; _word.text = big; _word.modulate = UI.GOLD; _combo.text = small

func beat_at(now: float) -> float: return exp(-fposmod((now - 2.0) * _bpm / 60.0, 1.0) * 4.5)

func _process(dt: float) -> void:
	if _state != "playing": _tick = Time.get_ticks_usec(); return
	clock.sync(); var now := clock.now()
	var tick := Time.get_ticks_usec(); var gap := (tick - _tick) / 1000000.0; _tick = tick  # `dt` is capped by the engine, so measure freezes ourselves
	_grace = maxf(0.0, _grace - gap * 0.5)
	if gap > 0.07: _grace = maxf(_grace, minf(0.6, gap + 0.05) * run.rate())
	if stage.wide != (Game.wide_left() > 0): _show_helpers()
	round_.reach = 0.035 if stage.wide else 0.0
	if bot: _bot(now)
	round_.advance(now - _grace)
	if args.mode == "party": _surprise(now)
	var pace := _speed * (1.35 if stage.trick == "turbo" else 1.0); stage.speed = move_toward(stage.speed, pace, dt * _speed * (0.35 if args.mode == "party" else 0.05)); stage.render(round_, now, beat_at(now), dt)
	_shown = lerpf(_shown, run.score(), 1.0 - exp(-16.0 * dt)); _score.text = UI.num(roundi(_shown)); _progress = lerpf(_progress, round_.progress(), 1.0 - exp(-10.0 * dt)); _bar_fill.anchor_right = maxf(0.02, _progress)
	if rival: _show_versus(now, dt)
	if _hush > 0.0:
		_hush -= dt
		if _hush <= 0.0: _combo.text = ""; _word.modulate.a = 0.0
	else: _word.modulate.a = move_toward(_word.modulate.a, 0.0, dt * 1.7)
	if round_.failed and run.practice(): _errors += 1; round_.forgive(); _show_errors()
	elif round_.failed and Game.use_shield(): _shielded()
	elif round_.failed: _missed()
	elif now >= _end or (not _music.playing and round_.finished()):
		if rival: _finish()
		elif run.practice(): _practiced()
		else: _next_lap()

func _surprise(now: float) -> void:
	var p := Party.at(int(args.seed), run.lap, now); stage.trick = p[0]; stage.strength = p[1]
	if p[2] >= 0 and p[2] != _trick_n: _announce(tr("trick_" + p[0]), tr("trick_%s_help" % p[0]), 1.6); Sound.play("coin"); stage.flash()
	_trick_n = p[2]

func _bot(now: float) -> void:
	for i in range(round_._next, round_.size()):
		if round_.t[i] > now: break
		if round_.state[i] == Round.WAITING and tap(round_.lane[i], now) and round_.swipe[i]: _swipe(round_.lane[i], round_.swipe[i])

## `near`: the neighbour lane to try when the wide-touch helper is on.
func touch(l: int, near: int, now: float) -> int:
	if tap(l, now): return l
	if stage.wide and near >= 0 and tap(near, now): return near
	round_.slip(l, now); return l

func tap(l: int, now: float) -> bool:
	stage.press(l); var i := round_.tap(l, now)
	if _grace > 0.0:  # after a freeze, accept a tile from any moment the player could not see
		for k in [0.33, 0.66, 1.0]: if i < 0: i = round_.tap(l, now - _grace * k)
	if i >= 0 and round_.state[i] == Round.HOLDING: stage.hold_on[l] = true
	return i >= 0

func _swipe(l: int, dir: int) -> void:
	if round_.swipe_to(l, dir): stage.flick(l, dir)

const SWIPE_PART := 0.055  ## of the screen's width: about a third of a centimetre on a phone
func _moved(index: int, at: Vector2) -> void:
	if not _fingers.has(index): return
	var d: Vector2 = at - _from[index]
	if absf(d.x) >= size.x * SWIPE_PART and absf(d.x) > absf(d.y) * 0.6: _swipe(_fingers[index], signi(int(signf(d.x))))

func _input(e: InputEvent) -> void:
	if _state != "playing": return
	if e is InputEventScreenDrag: _moved(e.index, e.position); return
	if not e is InputEventScreenTouch: return
	if e.pressed:
		if e.position.y < _bar.global_position.y + 24: return  # HUD
		_from[e.index] = e.position; _fingers[e.index] = touch(stage.lane_at(e.position), stage.lane_near(e.position), clock.now())
	elif _fingers.has(e.index):
		_moved(e.index, e.position); var l: int = _fingers[e.index]; _fingers.erase(e.index)
		if not l in _fingers.values(): round_.release(l, clock.now())

func _on_judged(i: int, r: int, dt: float) -> void:
	_mult.text = "x%d" % Rules.multiplier(round_.combo)
	if round_.combo == 50 and _hush <= 0.0: _announce(tr("fever"), "x4", 1.1); stage.flash()
	stage.fever = 1.0 if round_.combo >= 50 else 0.0
	if round_.combo > 0 and round_.combo % 100 == 0 and r != Rules.MISS: _announce(str(round_.combo), tr("in_a_row"), 1.1); stage.celebrate(); Sound.play("win")
	if r == Rules.MISS: Sound.play("miss"); Sound.buzz(120); return
	stage.hit(round_.lane[i], r); Sound.play("tap", 1.0 if r == 0 else 0.86); Sound.buzz()
	if round_.gold[i]: _gold += Rules.GOLD_COINS; Sound.play("coin"); _show_helpers()
	if _hush <= 0.0:
		_word.text = tr(["perfect", "great", "good"][r]); _word.modulate = [Color.WHITE, Color("d9c8ff"), Color("cfe9ff")][r]
		_word.scale = Vector2.ONE * 1.18; create_tween().tween_property(_word, "scale", Vector2.ONE, 0.13); _combo.text = tr("combo") % round_.combo if round_.combo > 2 else ""
		if r == Rules.PERFECT and absf(dt) <= Rules.PLUS: _word.text = tr("plus"); _word.modulate = Color("ffe58a")
		if round_.swipe[i] and r == Rules.GOOD and absf(dt) <= Rules.WINDOW[1]: _word.text = tr("swipe_it"); _word.modulate = Color("ffb0d0")
	if round_.both(i):
		stage.flash_pair(round_.lane[i], round_.lane[round_.pair[i]]); Sound.buzz(26)
		if _hush <= 0.0: _word.text = tr("double"); _word.modulate = Color("7df0ff")
	for p in _pins: if round_.progress() >= p.get_meta("at") - 0.0001: p.modulate = UI.GOLD
	if run.stars() > _stars:  # every star makes the tiles come faster
		_stars = run.stars(); _speed *= 1.06; stage.flash(); Sound.play("win")

func _on_hold_ended(i: int, full: bool) -> void:
	stage.hold_on[round_.lane[i]] = false
	if full: stage.hit(round_.lane[i], 0); Sound.buzz(10)

func _on_slip(n: int) -> void:
	Sound.play("miss"); Sound.buzz(90)
	if n < Rules.SLIPS: _announce(tr("slip"), tr("slip_warn"), 1.3); _word.modulate = Color("ff9db8")
	else: _why = "slip_title"

func _show_errors() -> void: _lap.text = tr("practice") + " • x%.1f • " % float(args.rate) + tr("mistakes") % _errors
## The end of a practice run: what to do next, nothing saved.
func _practiced() -> void:
	_state = "over"; clock.pause(true); _word.modulate.a = 0; _combo.text = ""; Sound.play("win"); var next: float = Run.PRACTICE[mini(Run.PRACTICE.find(float(args.rate)) + 1, Run.PRACTICE.size() - 1)]
	var v := UI.col(12); UI.add(v, [UI.label(tr("practice_clean" if _errors == 0 else "practice_done"), 24, 800, UI.GOLD if _errors == 0 else Color.WHITE, true), UI.label(tr(run.song()) + " • x%.1f" % float(args.rate), 15, 500, UI.MUTE, true), UI.label(tr("mistakes") % _errors, 20, 700, UI.SKY, true)])
	if next > float(args.rate): v.add_child(UI.button(tr("faster") + " x%.1f" % next, func(): main.close_dialog(); main.play(args.merged({"rate": next}, true)), {"icon": "bolt", "h": 60, "size": 18}))
	v.add_child(UI.button(tr("play_real"), func(): main.close_dialog(); main.play(args.merged({"mode": "free"}, true)), {"icon": "play", "h": 60 if next <= float(args.rate) else 52, "size": 18 if next <= float(args.rate) else 16, "style": "main" if next <= float(args.rate) else "soft"}))
	UI.add(v, [UI.button(tr("restart"), func(): main.close_dialog(); main.play(args), {"icon": "redo", "style": "soft", "h": 52}), UI.button(tr("close"), func(): main.close_dialog(); main.show_screen("songs"), {"style": "soft", "h": 48})]); main.dialog(v, false)

func _shielded() -> void:
	round_.forgive(); _why = "missed_title"; Sound.play("win"); Sound.buzz(60); stage.flash(); _announce(tr("shield_used"), tr("shields_left") % Game.shields(), 1.3); _show_helpers()

func _show_helpers() -> void:
	stage.wide = Game.wide_left() > 0
	for c in _helpers.get_children(): c.queue_free()
	if Game.shields() > 0 and not run.practice(): UI.add(_helpers, [UI.icon("shield", 20, UI.SKY), UI.number(str(Game.shields()), 14)])
	if _gold > 0: UI.add(_helpers, [UI.icon("coin", 20), UI.number("+%d" % _gold, 14, 700, UI.GOLD)])
	if stage.wide: _helpers.add_child(UI.icon("wide", 22, UI.GOLD))

func pause() -> void:
	if _state != "playing": return
	_state = "paused"; clock.pause(true); _let_go()
	main.dialog(UI.add(UI.col(12), [UI.label(tr("paused"), 26, 800, Color.WHITE, true), UI.label(tr(run.song()), 15, 500, UI.MUTE, true), UI.gap(4), UI.button(tr("resume"), func(): main.close_dialog(); _count_in(), {"icon": "play", "h": 62, "size": 20}), UI.button(tr("restart"), func(): main.close_dialog(); main.play(args), {"icon": "redo", "style": "soft"}), UI.button(tr("quit"), _leave, {"style": "soft"})]), false)

func _let_go() -> void:
	for l in 4: round_.release(l, clock.now()); stage.hold_on[l] = false
	_fingers.clear()

## Quitting keeps whatever was earned.
func _leave() -> void:
	main.close_dialog()
	if (run.stars() > 0 and not run.practice()) or rival: _finish()
	else: main.show_screen({"level": "tour", "free": "songs", "practice": "songs", "challenge": "home", "festival": "home", "marathon": "home", "duel": "home", "party": "home"}[args.mode])

func _count_in() -> void:
	_state = "counting"; _combo.text = tr("get_ready"); _hush = 0.0
	for k in [3, 2, 1]:
		_word.text = str(k); _word.modulate = Color.WHITE; Sound.play("click"); await get_tree().create_timer(0.6).timeout
		if not is_inside_tree(): return
	_word.modulate.a = 0; _combo.text = ""; _state = "playing"; clock.pause(false)

func _missed() -> void:
	_state = "missed"; clock.pause(true); _fingers.clear(); _word.modulate.a = 0; _combo.text = ""
	stage.render(round_, clock.now(), 0.0, 0.0); await get_tree().create_timer(0.7).timeout  # let the missed tile be seen
	if not is_inside_tree(): return
	if not Ads.offered() or not run.can_continue(): _finish(); return
	var v := UI.col(14); UI.add(v, [UI.label(tr(_why), 23, 800, Color.WHITE, true), UI.stars(run.stars(), 34, Color("4a4390"), 4), UI.number(UI.num(run.score()), 32, 800, UI.SKY),
		UI.wrap(UI.label(tr("continue_help"), 14, 500, UI.MUTE, true)), UI.ad_button(tr("continue_ad"), _revive, {"h": 64, "size": 18}), UI.label(tr("continues_left") % (Run.CONTINUES - run.continues), 13, 500, UI.MUTE, true),
		UI.button(tr("end_run"), func(): main.close_dialog(); _finish(), {"style": "soft"})]); main.dialog(v, false)

func _revive() -> void:
	main.close_dialog(); var at := maxf(0.0, run.revive() - 1.6 * run.rate()); stage.reset(); _music.stream_paused = false; clock.start(at); clock.sync(); var now := clock.now(); clock.pause(true)
	stage.render(round_, now, 0.0, 0.0); _count_in()

func back() -> void:
	if _state == "playing": pause()

func _finish() -> void:
	if _state == "over": return
	Cloud.submit(run); _state = "over"; main.show_screen("results", {"job": args, "run": run, "out": Game.finish(args, run, rival.final if rival else 0)})

func _notification(w: int) -> void:
	if w in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT] and is_inside_tree() and not bot: pause()
