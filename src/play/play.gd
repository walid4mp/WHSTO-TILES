extends Control
## Runs one round: audio, clock, touch, HUD, pause and the hand-over to results.

var main: Control
var args := {}
var bot := false  ## tests and demos: plays perfectly
var round_: Round
var clock := SongClock.new()
var stage := Stage.new()
var _music := AudioStreamPlayer.new()
var _fingers := {}
var _state := "ready"
var _length := 1.0
var _bpm := 120.0
var _score := UI.number("0", 40, 800)
var _mult := UI.number("x1", 19, 800, UI.GOLD)
var _word := UI.label("", 44, 900, Color.WHITE, true)
var _combo := UI.label("", 21, 700, Color.WHITE, true)
var _bar := Control.new()
var _bar_fill: Control
var _energy_fill: Control
var _pins := []
var _shown := 0.0
var _end := 0.0

func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT); mouse_filter = MOUSE_FILTER_IGNORE; Input.use_accumulated_input = false
	var s := Library.song(args.song); _bpm = s.bpm; _length = s.length
	round_ = Round.new(Library.chart(args.song, args.difficulty), args.difficulty, args.mirror)
	round_.judged.connect(_on_judged); round_.hold_ended.connect(_on_hold_ended)
	stage.speed = Rules.APPROACH[args.difficulty] * args.speed * Save.data.settings.speed; add_child(stage)
	_music.stream = Library.audio(args.song); _music.bus = "Music"; add_child(_music); clock.player = _music; clock.offset = Save.data.settings.offset_ms / 1000.0; _music.finished.connect(func(): _finish())
	_end = round_.t[-1] + round_.hold[-1] + 1.2; _hud(); DisplayServer.screen_set_keep_on(true); _go()

func _exit_tree() -> void: Input.use_accumulated_input = true; DisplayServer.screen_set_keep_on(false)

func _hud() -> void:
	var v := UI.col(12); v.set_anchors_preset(PRESET_TOP_WIDE); v.offset_top = main.insets().x + 8 if main else 20.0; add_child(v)
	var r := UI.row(8); r.layout_direction = LAYOUT_DIRECTION_LTR; var pb := UI.button("", pause, {"icon": "pause", "style": Color(0.106, 0.082, 0.314, 0.9), "h": 48, "w": 56, "r": 15}); pb.focus_mode = FOCUS_NONE
	var mc := UI.card(Color(0.106, 0.082, 0.314, 0.9), 15, Vector2(6, 8)); mc.custom_minimum_size = Vector2(56, 48); mc.size_flags_vertical = SIZE_SHRINK_CENTER; mc.add_child(_mult); UI.add(r, [mc, UI.grow(_score), pb]); v.add_child(UI.pad(r, 16))
	_bar.custom_minimum_size.y = 16; _bar.layout_direction = LAYOUT_DIRECTION_LTR; _bar.mouse_filter = MOUSE_FILTER_IGNORE; v.add_child(UI.pad(_bar, 70)); var parts := []
	for x in [[Color(1, 1, 1, 0.25), Color(1, 1, 1, 0.25), 0, 6], [Color("7a3cff"), Color("38a8ff"), 0, 6], [Color("ff4d7f"), Color("ffc933"), 12, 15]]:
		var f := UI.fill(x[0], x[1], (x[3] - x[2]) / 2.0); f.anchor_right = 1.0; f.offset_top = x[2]; f.offset_bottom = x[3]; _bar.add_child(f); parts.append(f)
	_bar_fill = parts[1]; _energy_fill = parts[2]
	for i in 3:
		var p := UI.icon("star", 19, Color("c9c5ee")); p.anchor_left = Rules.STAR_AT[i] / 1000000.0; p.anchor_right = p.anchor_left; p.offset_left = -9.5; p.offset_right = 9.5; p.offset_top = -7; p.offset_bottom = 12; _bar.add_child(p); _pins.append(p)
	for l in [_word, _combo]: l.set_anchors_preset(PRESET_CENTER_TOP); l.anchor_top = 0.42 if l == _word else 0.495; l.anchor_bottom = l.anchor_top; l.grow_horizontal = GROW_DIRECTION_BOTH; l.add_theme_constant_override("outline_size", 12); l.add_theme_color_override("font_outline_color", Color(0.06, 0.12, 0.5, 0.8)); add_child(l)
	_word.custom_minimum_size = Vector2(300, 64); _word.pivot_offset = Vector2(150, 32)

func _go() -> void: _state = "playing"; clock.start()
func beat_at(now: float) -> float: return exp(-fposmod((now - 2.0) * _bpm / 60.0, 1.0) * 4.5)

func _process(dt: float) -> void:
	if _state != "playing": return
	clock.sync(); var now := clock.now()
	if bot: _bot(now)
	round_.advance(now); stage.render(round_, now, beat_at(now), dt)
	_shown = lerpf(_shown, round_.score(), 1.0 - exp(-16.0 * dt)); _score.text = UI.num(roundi(_shown)); _bar_fill.anchor_right = maxf(0.02, _shown / 1000000.0); _energy_fill.anchor_right = maxf(0.02, round_.energy / 100.0)
	_word.modulate.a = move_toward(_word.modulate.a, 0.0, dt * 1.7)
	if round_.failed or now >= _end: _finish()

func _bot(now: float) -> void:
	for i in round_.size():
		if round_.t[i] > now: break
		if round_.state[i] == Round.WAITING: tap(round_.lane[i], now)

func tap(l: int, now: float) -> void:
	stage.press(l); var i := round_.tap(l, now)
	if i >= 0 and round_.state[i] == Round.HOLDING: stage.hold_on[l] = true

func _input(e: InputEvent) -> void:
	if _state != "playing" or not e is InputEventScreenTouch: return
	if e.pressed:
		if e.position.y < _bar.global_position.y + 24: return  # HUD
		var l := stage.lane_at(e.position); _fingers[e.index] = l; tap(l, clock.now())
	elif _fingers.has(e.index):
		var l: int = _fingers[e.index]; _fingers.erase(e.index)
		if not l in _fingers.values(): round_.release(l, clock.now())

func _on_judged(i: int, r: int, _dt: float) -> void:
	_word.text = tr(["perfect", "great", "good", "miss"][r]); _word.modulate = [Color.WHITE, Color("d9c8ff"), Color("cfe9ff"), Color("ff9db8")][r]
	_word.scale = Vector2.ONE * 1.18; create_tween().tween_property(_word, "scale", Vector2.ONE, 0.13)
	_combo.text = tr("combo") % round_.combo if round_.combo > 2 else ""; _mult.text = "x%d" % Rules.multiplier(round_.combo)
	if r == Rules.MISS: Sound.play("miss"); Sound.buzz(45)
	else: stage.hit(round_.lane[i], r); Sound.play("tap", 1.0 if r == 0 else 0.86); Sound.buzz()
	var n := Rules.stars(round_.score())
	for k in 3: _pins[k].modulate = UI.GOLD if k < n else Color("c9c5ee")

func _on_hold_ended(i: int, full: bool) -> void:
	stage.hold_on[round_.lane[i]] = false
	if full: stage.hit(round_.lane[i], 0); Sound.buzz(10)

func pause() -> void:
	if _state != "playing": return
	_state = "paused"; clock.pause(true)
	for l in 4: round_.release(l, _paused_at()); stage.hold_on[l] = false
	_fingers.clear()
	main.dialog(UI.add(UI.col(12), [UI.label(tr("paused"), 26, 800, Color.WHITE, true), UI.label(tr(args.song), 15, 500, UI.MUTE, true), UI.gap(4), UI.button(tr("resume"), _resume, {"icon": "play", "h": 62, "size": 20}), UI.button(tr("restart"), func(): main.close_dialog(); main.play(args), {"icon": "redo", "style": "soft"}), UI.button(tr("quit"), func(): main.close_dialog(); main.show_screen({"level": "tour", "free": "songs", "challenge": "home"}[args.mode]), {"style": "soft"})]), false)
func _paused_at() -> float: return clock.now()

func _resume() -> void:
	main.close_dialog(); _state = "counting"; _combo.text = tr("get_ready")
	for k in [3, 2, 1]:
		_word.text = str(k); _word.modulate = Color.WHITE; Sound.play("click"); await get_tree().create_timer(0.6).timeout
		if not is_inside_tree(): return
	_word.modulate.a = 0; _combo.text = ""; _state = "playing"; clock.pause(false)

func _finish() -> void:
	if _state == "over": return
	_state = "over"
	if round_.failed: create_tween().tween_property(_music, "pitch_scale", 0.05, 0.7); await get_tree().create_timer(0.75).timeout
	else: create_tween().tween_property(_music, "volume_db", -40.0, 0.5); await get_tree().create_timer(0.5).timeout
	if not is_inside_tree(): return
	main.show_screen("results", {"job": args, "round": round_, "out": Game.finish(args, round_)})

func _notification(w: int) -> void:
	if w in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT] and is_inside_tree() and not bot: pause()
