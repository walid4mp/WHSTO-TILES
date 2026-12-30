extends ScrollContainer
var main: Control
var args := {}  # {job, run, out}

func _ready() -> void:
	var job: Dictionary = args.job; var r: Run = args.run; var o: Dictionary = args.out
	horizontal_scroll_mode = SCROLL_MODE_DISABLED; vertical_scroll_mode = SCROLL_MODE_SHOW_NEVER
	var page := UI.col(8); page.alignment = BoxContainer.ALIGNMENT_CENTER; page.size_flags_horizontal = SIZE_EXPAND_FILL; page.size_flags_vertical = SIZE_EXPAND_FILL; add_child(page)
	if not o.duel.is_empty():
		var u: Dictionary = o.duel; page.add_child(UI.label(tr("duel_won" if u.won else "duel_lost"), 34, 900, UI.GOLD if u.won else UI.PINK, true))
		page.add_child(UI.add(_center(), [UI.icon("cup", 22, UI.GOLD), UI.number("%s (%s%d)" % [UI.num(u.trophies), "+" if u.delta >= 0 else "", u.delta], 17, 800), UI.gap_w(14), UI.icon("robot", 24, UI.PINK), UI.number(UI.num(u.rival), 17, 800, UI.PINK)]))
	page.add_child(UI.label(tr("marathon") if r.marathon() else "%s • %s" % [tr(job.song), tr(job.difficulty)], 16, 600, Color.WHITE, true))
	var st := UI.row(0); st.layout_direction = LAYOUT_DIRECTION_LTR; st.alignment = BoxContainer.ALIGNMENT_CENTER; page.add_child(st)
	for i in 5:
		var big: int = [46, 58, 76, 58, 46][i]; var s := UI.icon("star", big, UI.GOLD if i < o.stars else Color(1, 1, 1, 0.16)); s.size_flags_vertical = SIZE_SHRINK_BEGIN if i == 2 else SIZE_SHRINK_CENTER if i in [1, 3] else SIZE_SHRINK_END; st.add_child(s)
		if i < o.stars: s.scale = Vector2.ZERO; s.pivot_offset = Vector2(big, big) / 2; create_tween().tween_property(s, "scale", Vector2.ONE, 0.4).set_delay(0.25 + i * 0.17).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var n := UI.number("0", 58, 900); page.add_child(n); create_tween().tween_method(func(x): n.text = UI.num(int(x)), 0.0, float(o.score), 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	if o.grade != "":
		var gr := UI.number(o.grade, 30, 900, Color({"SS": "ffe58a", "S": "ffc933", "A": "7df0ff", "B": "b99bff", "C": "d6d3f5"}[o.grade])); var gl := UI.add(_center(), [UI.label(tr("grade"), 15, 600, UI.MUTE), gr]); page.add_child(gl)
		if o.crowns > 0: UI.add(gl, [UI.gap_w(16), UI.icon("crown", 28, UI.GOLD), UI.number("x%d" % o.crowns, 22, 800, UI.GOLD)])
	var msg := ""; var hot := true
	if o.duel.get("league_up", false): msg = tr("league_up") % tr(Duel.LEAGUES[o.duel.league][0])
	elif not o.duel.is_empty(): pass
	elif o.level_up: msg = tr("level_up") % Game.player().level
	elif o.challenge_done: msg = tr("challenge_done")
	elif not o.won: msg = tr("marathon_tip" if r.marathon() else "one_star_tip"); hot = false
	elif o.record: msg = tr("new_best") % UI.num(o.gap) if o.gap < o.score else tr("first_best")
	if msg != "":
		var c := UI.card(UI.GOLD if hot else UI.CARD2, 12, Vector2(14, 7)); c.size_flags_horizontal = SIZE_SHRINK_CENTER; c.add_child(UI.label(msg, 14, 700, Color("2a1a00") if hot else Color.WHITE, true)); page.add_child(c)
	if Cloud.signed_in() and job.mode in Cloud.RANKED:
		var place := UI.button("", func(): main.show_screen("ranking", {"board": Cloud.challenge_board(job) if job.mode == "challenge" else Cloud.board_of(job.song, job.difficulty)}), {"style": Color("3a1fb8"), "h": 44, "r": 14}); var words := UI.label("", 14, 700, UI.GOLD, true); UI.inside(place, UI.add(_center(), [UI.icon("crown", 20, UI.GOLD), words]), 16, 6)
		place.size_flags_horizontal = SIZE_SHRINK_CENTER; place.hide(); page.add_child(place); var show_place := func(x: Dictionary): if x.get("rank") != null: words.text = tr("song_rank") % int(x.rank); place.show()
		show_place.call(Cloud.last_run); Cloud.ranked.connect(show_place); tree_exiting.connect(func(): Cloud.ranked.disconnect(show_place))
	if o.stars > 0: Sound.play("win")
	var graph := RunGraph.new(); graph.run = r; graph.custom_minimum_size.y = 46; var counts := UI.row(0); var k := 0
	for t in [["perfect", Color("6fc4ff")], ["great", Color("b99bff")], ["good", Color("d6d3f5")]]:
		counts.add_child(UI.grow(UI.add(UI.col(0), [UI.number(str(r.counts()[k]), 22, 800, t[1]), UI.label(tr(t[0]), 13, 500, UI.MUTE, true)]))); k += 1
	var card := UI.card(UI.CARD, 22, Vector2(18, 15)); card.add_child(UI.add(UI.col(12), [UI.add(UI.row(), [UI.fit(UI.label(tr("songs_done" if r.marathon() else "laps_done") % (r.songs_done() if r.marathon() else r.lap + 1), 14, 600)), UI.label(tr("accuracy"), 14, 500, UI.MUTE), UI.number("%.1f%%" % (r.accuracy() * 100), 14)]), graph, counts])); page.add_child(UI.pad(card))
	var trio := UI.row(12)
	for x in [["+%d" % o.xp, "xp", Color("6fc4ff")], ["+%d" % o.coins, "coins", UI.GOLD], [str(r.best_combo()), "best_combo", Color.WHITE]]:
		var c := UI.card(UI.CARD, 20, Vector2(4, 11)); c.add_child(UI.add(UI.col(0), [UI.number(x[0], 21, 800, x[2]), UI.label(tr(x[1]), 13, 500, UI.MUTE, true)])); trio.add_child(UI.grow(c))
	page.add_child(UI.pad(trio))
	var more := []
	for x in [["gold_tiles", o.gold, "coin", UI.GOLD], ["double_tiles", r.doubles(), "double", Color("7df0ff")], ["plus", r.plus(), "check", Color("ffe58a")], ["swipes_n", r.swipes(), "swipe", Color("ff9ac4")], ["season_points", o.season, "season", Color("b99bff")]]: if x[1] > 0: more.append(UI.add(UI.row(5), [UI.icon(x[2], 18, Color.WHITE if x[2] == "coin" else x[3]), UI.label(tr(x[0]) + (" %d" % x[1] if x[0] == "plus" else "") if not "%d" in tr(x[0]) else tr(x[0]) % x[1], 13, 600, x[3])]))
	if not more.is_empty(): var line := HFlowContainer.new(); line.alignment = FlowContainer.ALIGNMENT_CENTER; line.add_theme_constant_override("h_separation", 16); UI.add(line, more); page.add_child(UI.pad(line))
	if o.stars >= 3 and not Save.data.settings.lite: _confetti()
	if Ads.offered() and o.coins > 0:
		var dbl := UI.ad_button(tr("double_coins") % o.coins, func(): Game.add_coins(o.coins); Sound.play("win"); page.find_child("double", true, false).hide(), {"h": 50, "size": 15, "r": 17, "style": Color("3a1fb8")}); var box := UI.pad(dbl); box.name = "double"; page.add_child(box)
	var again := func(): main.play(Game.marathon_job() if job.mode == "marathon" else Duel.job() if job.mode == "duel" else Party.job() if job.mode == "party" else job)
	var nxt: Dictionary = Library.level_after(job.id) if job.mode == "level" else {}
	var foot := UI.col(8); page.add_child(UI.pad(foot))
	var where: String = {"level": "tour", "free": "songs", "challenge": "home", "festival": "home", "marathon": "home", "duel": "home", "party": "home"}[job.mode]; var back := UI.button(tr({"tour": "tour", "songs": "back_to_songs", "home": "back_home"}[where]), func(): main.show_screen(where, {"follow": true}), {"style": "soft", "size": 15})
	if not nxt.is_empty() and Game.level_open(nxt) and o.stars > 0:
		foot.add_child(UI.button(tr("next_level"), func(): main.play(preload("res://src/ui/home.gd").job(nxt)), {"h": 64, "size": 21, "icon": "play", "r": 22})); foot.add_child(UI.add(UI.row(10), [UI.grow(UI.button(tr("restart"), again, {"style": "soft", "icon": "redo", "size": 15})), UI.grow(back)]))
	else: foot.add_child(UI.button(tr("duel_again" if job.mode == "duel" else "restart"), again, {"h": 64, "size": 21, "icon": "redo", "r": 22})); foot.add_child(back)

func _confetti() -> void:
	var p := CPUParticles2D.new(); var im := Image.create_empty(8, 14, false, Image.FORMAT_RGBA8); im.fill(Color.WHITE); p.texture = ImageTexture.create_from_image(im); p.position = Vector2(main.size.x / 2, -20); p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE; p.emission_rect_extents = Vector2(main.size.x / 2, 6)
	p.one_shot = true; p.amount = 90; p.lifetime = 3.4; p.explosiveness = 0.55; p.direction = Vector2.DOWN; p.spread = 30; p.gravity = Vector2(0, 190); p.initial_velocity_min = 60; p.initial_velocity_max = 260; p.angle_max = 360; p.angular_velocity_min = -260; p.angular_velocity_max = 260; p.scale_amount_min = 0.6; p.scale_amount_max = 1.2
	var g := Gradient.new(); g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT; g.offsets = PackedFloat32Array([0, 0.25, 0.5, 0.75]); g.colors = PackedColorArray([UI.GOLD, Color("ff5c93"), Color("4fb4ff"), Color("a86bff")]); p.color_initial_ramp = g
	main.add_child(p); p.emitting = true; p.finished.connect(p.queue_free); tree_exiting.connect(func(): if is_instance_valid(p): p.queue_free())

static func _center() -> HBoxContainer:
	var b := UI.row(6); b.alignment = BoxContainer.ALIGNMENT_CENTER; b.layout_direction = Control.LAYOUT_DIRECTION_LTR; return b

class RunGraph extends Control:
	var run: Run
	func _draw() -> void:
		var all := []
		for r in run.laps: for x in r.results: if x != 255: all.append(x)
		var n := mini(44, maxi(1, all.size())); var w := size.x / 44
		for b in n:
			var part := all.slice(b * all.size() / n, (b + 1) * all.size() / n); if part.is_empty(): continue
			var q: float = part.reduce(func(a, x): return a + Rules.WEIGHT[x], 0.0) / part.size(); var bad: bool = Rules.MISS in part; var h := size.y * (0.22 + 0.78 * q)
			draw_rect(Rect2(b * w + 1, size.y - h, w - 2.5, h), Color("ff4d7f") if bad else Color("7a5cff").lerp(Color("6fc4ff"), q))
