extends VBoxContainer
var main: Control
var args := {}

func _ready() -> void:
	add_theme_constant_override("separation", 14); var d: Dictionary = Save.data; var p := Game.player()
	add_child(UI.pad(UI.add(UI.row(), [UI.fit(UI.label(tr("me"), 28, 800)), UI.button("", func(): Settings.open(main), {"style": Color("1b1550"), "r": 14, "h": 46, "w": 46, "icon": "gear"})])))
	var v := UI.col(16); add_child(UI.scroll(UI.pad(v)))
	var av := UI.fill(Color.WHITE, Color.WHITE, 26, {"tex": load("res://art/%s.png" % Game.equipped("avatar").icon)}); av.custom_minimum_size = Vector2(96, 96)
	var frame := UI.card(Color("4a2fd0"), 30, Vector2(4, 4)); frame.add_child(av)
	var name_box := LineEdit.new(); name_box.text = d.name; name_box.placeholder_text = tr("your_name"); name_box.max_length = 16; name_box.custom_minimum_size.y = 46; name_box.add_theme_font_override("font", UI.font(800)); name_box.add_theme_font_size_override("font_size", 21)
	for s in ["normal", "focus"]: name_box.add_theme_stylebox_override(s, UI.box(Color(1, 1, 1, 0.10 if s == "normal" else 0.2), 14, Vector2(12, 6)))
	var keep := func(t: String): d.name = t.strip_edges(); Save.touch()
	name_box.text_changed.connect(keep); name_box.text_submitted.connect(func(_t): name_box.release_focus())
	var bar := Control.new(); bar.custom_minimum_size.y = 10; var b0 := UI.fill(Color(1, 1, 1, 0.2), Color(1, 1, 1, 0.2), 5); b0.set_anchors_preset(PRESET_FULL_RECT); var b1 := UI.fill(UI.BLUE, Color("9a5cff"), 5); b1.set_anchors_preset(PRESET_FULL_RECT); b1.anchor_right = maxf(0.04, float(p.into) / p.need); UI.add(bar, [b0, b1])
	if TranslationServer.get_locale() == "ar": b1.anchor_left = 1.0 - b1.anchor_right; b1.anchor_right = 1.0
	bar.layout_direction = LAYOUT_DIRECTION_LTR
	v.add_child(UI.add(UI.row(16), [frame, UI.add(UI.grow(UI.col(7)), [name_box, bar, UI.wrap(UI.label(tr("level_n") % p.level + ", " + tr("xp_left") % (p.need - p.into) if TranslationServer.get_locale() != "ar" else tr("level_n") % p.level + "، " + tr("xp_left") % (p.need - p.into), 12, 500, Color("cfcbff")))])]))
	if Cloud.on():
		var how := UI.col(1); var asked := int(Cloud.me.get("requests", 0)); how.alignment = ALIGNMENT_CENTER
		UI.add(how, [UI.fit(UI.label(tr("account_guest" if Cloud.guest() else "account_on") if Cloud.signed_in() else tr("account_off"), 16, 700)), UI.wrap(UI.label(tr("friend_requests") % asked if asked > 0 else tr("account_open") if Cloud.signed_in() else tr("account_why"), 12, 600 if asked > 0 else 500, UI.GOLD if asked > 0 else Color("dcd8ff")))])
		v.add_child(UI.inside(UI.button("", func(): main.show_screen("account"), {"style": Color("3a1fb8"), "h": 64, "r": 20}), UI.add(UI.row(12), [UI.icon("user", 28, UI.SKY), UI.grow(how), UI.icon(UI.onward(), 18, UI.MUTE)]), 16, 10))
	var s: Dictionary = d.stats; var r := UI.row(10); v.add_child(r)
	for x in [[UI.num(int(s.plays)), "plays"], ["%.1f%%" % (100.0 * s.hit_weight / maxf(1, s.notes)), "avg_accuracy"], [UI.num(int(s.best_combo)), "best_combo"]]:
		var c := UI.card(Color("1b1550"), 18, Vector2(4, 12)); c.add_child(UI.add(UI.col(0), [UI.number(x[0], 21, 800), UI.label(tr(x[1]), 12, 500, UI.MUTE, true)])); r.add_child(UI.grow(c))
	v.add_child(UI.add(UI.row(), [UI.fit(UI.label(tr("achievements"), 18, 700)), UI.label(tr("n_of_m") % [Game.ACHIEVEMENTS.filter(func(a): return Game.achievement_value(a[0]) >= a[2]).size(), Game.ACHIEVEMENTS.size()], 14, 500, UI.MUTE)]))
	var g := GridContainer.new(); g.columns = 4; g.add_theme_constant_override("h_separation", 9); g.add_theme_constant_override("v_separation", 9); v.add_child(g)
	for a in Game.ACHIEVEMENTS:
		var got: int = Game.achievement_value(a[0]); var ok: bool = got >= a[2]; var ready := Game.can_claim(a)
		var t := UI.label(tr(a[0]), 11, 600, Color.WHITE if ok else UI.MUTE, true); UI.wrap(t); t.custom_minimum_size.y = 32; t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var foot: Control = UI.coins(200, 11) if ready else UI.icon("check", 14, UI.SKY) if ok else UI.number("%d/%d" % [mini(got, a[2]), a[2]], 11, 600, UI.MUTE)
		if foot is BoxContainer: foot.alignment = ALIGNMENT_CENTER
		var b := UI.button("", func(): if Game.claim(a) > 0: Sound.play("win"); main.reload(), {"style": Color("3a1fb8") if ready else UI.CARD, "h": 112, "w": 60, "r": 18}); b.disabled = not ready
		g.add_child(UI.grow(UI.inside(b, UI.add(UI.col(4), [UI.icon(a[1], 28, UI.GOLD if ok else Color("6b64b5")), t, foot]), 4, 10)))
	v.add_child(UI.label(tr("recent"), 18, 700))
	var c := UI.card(UI.CARD, 20, Vector2(14, 6)); var h := UI.col(0); c.add_child(h); v.add_child(c); v.add_child(UI.gap(10))
	if d.history.is_empty(): h.add_child(UI.pad(UI.wrap(UI.label(tr("no_plays"), 14, 500, UI.MUTE, true)), 0, 14))
	for x in d.history.slice(0, 8):
		var cov := UI.fill(Color.WHITE, Color.WHITE, 10, {"tex": Library.cover(Library.song(x.song).cover)}); cov.custom_minimum_size = Vector2(40, 40); cov.size_flags_vertical = SIZE_SHRINK_CENTER
		var line := UI.add(UI.row(12), [cov, UI.add(UI.grow(UI.col(0)), [UI.fit(UI.label(tr(x.song), 15, 600)), UI.label(tr(x.difficulty), 12, 500, UI.MUTE)]), UI.stars(int(x.stars), 12, Color("4a4390"), 0), UI.number(UI.num(int(x.score)), 15)]); line.custom_minimum_size.y = 56; h.add_child(line)
