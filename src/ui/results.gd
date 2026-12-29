extends VBoxContainer
var main: Control
var args := {}  # {job, round, out}

func _ready() -> void:
	var job: Dictionary = args.job; var r: Round = args.round; var o: Dictionary = args.out
	add_theme_constant_override("separation", 14); alignment = ALIGNMENT_CENTER
	add_child(UI.label("%s • %s" % [tr(job.song), tr(job.difficulty)], 16, 600, Color.WHITE, true))
	var st := UI.row(0); st.layout_direction = LAYOUT_DIRECTION_LTR; st.alignment = ALIGNMENT_CENTER; add_child(st)
	for i in 3:
		var big := 108 if i == 1 else 78; var s := UI.icon("star", big, UI.GOLD if i < o.stars else Color(1, 1, 1, 0.16)); s.size_flags_vertical = SIZE_SHRINK_BEGIN if i == 1 else SIZE_SHRINK_END; st.add_child(s)
		if i < o.stars: s.scale = Vector2.ZERO; s.pivot_offset = Vector2(big, big) / 2; create_tween().tween_property(s, "scale", Vector2.ONE, 0.4).set_delay(0.25 + i * 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var n := UI.number("0", 58, 900); add_child(n); create_tween().tween_method(func(x): n.text = UI.num(int(x)), 0.0, float(o.score), 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	var msg := ""; var hot := true
	if o.level_up: msg = tr("level_up") % Game.player().level
	elif o.challenge_done: msg = tr("challenge_done")
	elif not o.won: msg = tr("show_over"); hot = false
	elif o.stars == 0: msg = tr("one_star_tip"); hot = false
	elif o.record: msg = tr("new_best") % UI.num(o.gap) if o.gap < o.score else tr("first_best")
	if msg != "":
		var c := UI.card(UI.GOLD if hot else UI.CARD2, 12, Vector2(14, 7)); c.size_flags_horizontal = SIZE_SHRINK_CENTER; c.add_child(UI.label(msg, 14, 700, Color("2a1a00") if hot else Color.WHITE, true)); add_child(c)
	if o.stars > 0: Sound.play("win")
	var graph := RunGraph.new(); graph.round_ = r; graph.custom_minimum_size.y = 58; var counts := UI.row(0); var k := 0
	for t in [["perfect", Color("6fc4ff")], ["great", Color("b99bff")], ["good", Color("d6d3f5")], ["miss", UI.PINK]]:
		counts.add_child(UI.grow(UI.add(UI.col(0), [UI.number(str(r.counts[k]), 22, 800, t[1]), UI.label(tr(t[0]), 13, 500, UI.MUTE, true)]))); k += 1
	var card := UI.card(UI.CARD, 22, Vector2(18, 15)); card.add_child(UI.add(UI.col(12), [UI.add(UI.row(), [UI.fit(UI.label(tr("your_run"), 14, 600)), UI.label(tr("accuracy"), 14, 500, UI.MUTE), UI.number("%.1f%%" % (r.accuracy() * 100), 14)]), graph, counts])); add_child(UI.pad(card))
	var trio := UI.row(12)
	for x in [["+%d" % o.xp, "xp", Color("6fc4ff")], ["+%d" % o.coins, "coins", UI.GOLD], [str(r.best_combo), "best_combo", Color.WHITE]]:
		var c := UI.card(UI.CARD, 20, Vector2(4, 11)); c.add_child(UI.add(UI.col(0), [UI.number(x[0], 21, 800, x[2]), UI.label(tr(x[1]), 13, 500, UI.MUTE, true)])); trio.add_child(UI.grow(c))
	add_child(UI.pad(trio))
	var again := func(): main.play(job)
	var nxt: Dictionary = Library.level_after(job.id) if job.mode == "level" else {}
	var foot := UI.col(10); add_child(UI.pad(foot))
	var where: String = {"level": "tour", "free": "songs", "challenge": "home"}[job.mode]; var back := UI.button(tr({"tour": "tour", "songs": "back_to_songs", "home": "back_home"}[where]), func(): main.show_screen(where, {"follow": true}), {"style": "soft", "size": 15})
	if not nxt.is_empty() and Game.level_open(nxt) and o.stars > 0:
		foot.add_child(UI.button(tr("next_level"), func(): main.play(preload("res://src/ui/home.gd").job(nxt)), {"h": 64, "size": 21, "icon": "play", "r": 22})); foot.add_child(UI.add(UI.row(10), [UI.grow(UI.button(tr("restart"), again, {"style": "soft", "icon": "redo", "size": 15})), UI.grow(back)]))
	else: foot.add_child(UI.button(tr("restart"), again, {"h": 64, "size": 21, "icon": "redo", "r": 22})); foot.add_child(back)

class RunGraph extends Control:
	var round_: Round
	func _draw() -> void:
		var n := 44; var w := size.x / n; var len_: float = maxf(round_.t[-1], 1.0); var sum := []; var cnt := []; var bad := []
		sum.resize(n); sum.fill(0.0); cnt.resize(n); cnt.fill(0); bad.resize(n); bad.fill(false)
		for i in round_.size():
			if round_.results[i] == 255: continue
			var b := mini(n - 1, int(round_.t[i] / len_ * n)); sum[b] += Rules.WEIGHT[round_.results[i]]; cnt[b] += 1
			if round_.results[i] == Rules.MISS: bad[b] = true
		for b in n:
			var q: float = sum[b] / cnt[b] if cnt[b] else 0.0; var h := size.y * (0.08 if cnt[b] == 0 else 0.22 + 0.78 * q)
			draw_rect(Rect2(b * w + 1, size.y - h, w - 2.5, h), Color(1, 1, 1, 0.14) if cnt[b] == 0 else Color("ff4d7f") if bad[b] else Color("7a5cff").lerp(Color("6fc4ff"), q))
