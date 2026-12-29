class_name Festival
## The current three-day festival: five stages and a chest.

static func open(main: Control) -> void:
	var f := Library.festival(); var got := Game.festival_stars(f.id); var goal := Library.FESTIVAL_GOAL; var v := UI.col(9)
	UI.add(v, [UI.label(main.tr("festival_of") % main.tr(f.theme), 21, 800, Color.WHITE, true), UI.label(main.tr("ends_in") % left(main, int(f.ends)), 13, 600, UI.GOLD, true)])
	for s in f.stages: v.add_child(_stage(main, f.id, s))
	var foot: Control; var state := Game.festival_state(f.id)
	if state.claimed: foot = UI.icon("check", 28, UI.SKY)
	elif got >= goal: foot = UI.button(main.tr("claim"), func(): if Game.claim_festival(f.id): Sound.play("win"); open(main), {"h": 44, "w": 82, "size": 14, "r": 14})
	else: foot = UI.number("%d/%d" % [got, goal], 17, 800, UI.GOLD)
	var c := UI.card(Color("3a1fb8"), 18, Vector2(14, 10)); c.add_child(UI.add(UI.row(12), [UI.icon("chest", 34, UI.GOLD), UI.wrap(UI.label(main.tr("festival_prize") % [goal, Game.FESTIVAL_COINS, Game.FESTIVAL_SHIELDS], 13, 600)), foot])); v.add_child(c)
	v.add_child(UI.button(main.tr("close"), func(): main.close_dialog(); main.reload(), {"style": "soft", "h": 48})); main.dialog(v)

static func left(main: Control, ends: int) -> String:
	var n := maxi(0, ends - int(Time.get_unix_time_from_system())); return main.tr("days_left") % (n / 86400) if n >= 172800 else UI.clock(n)

static func _stage(main: Control, id: String, s: Dictionary) -> Button:
	var free := Game.festival_open(id, s.stage); var st := int(Game.festival_state(id).stars.get(str(s.stage), 0)); var song := Library.song(s.song)
	var pic := UI.fill(Color.WHITE, Color.WHITE, 11, {"tex": Library.cover(song.cover)}); pic.custom_minimum_size = Vector2(42, 42)
	var end: Control = UI.icon("lock", 20, UI.MUTE) if not free else UI.stars(st, 13) if st > 0 else UI.coins(s.coins, 14)
	var b := UI.inside(UI.button("", func(): main.close_dialog(); main.play(s), {"style": UI.CARD2 if free else Color("151040"), "h": 56, "r": 16}), UI.add(UI.row(11), [pic, UI.add(UI.grow(UI.col(0)), [UI.fit(UI.label(main.tr(s.song), 15, 700, Color.WHITE if free else UI.MUTE)), UI.label(main.tr(s.difficulty), 12, 500, UI.MUTE)]), end]), 12, 6)
	b.disabled = not free; return b
