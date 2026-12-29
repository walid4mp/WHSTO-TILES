extends VBoxContainer
var main: Control
var args := {}
static var city := ""
static var level := ""

func _ready() -> void:
	add_theme_constant_override("separation", 14)
	var cur := Game.current_level()
	if city == "" or args.get("follow", false): city = cur.city; level = cur.id
	add_child(UI.pad(UI.add(UI.row(), [UI.add(UI.grow(UI.col(0)), [UI.label(tr("tour_title"), 28, 800), UI.label(tr("tour_sub"), 13, 500, UI.MUTE)]), UI.icon("star", 20, UI.GOLD), UI.number(str(Game.total_stars()), 17)])))
	add_child(UI.pad(_chest()))
	var v := UI.col(12); var s := UI.scroll(UI.pad(v)); add_child(s); var focus: Control
	for c in Library.cities:
		var n := _stop(c); v.add_child(n)
		if c.id == city: focus = n
	v.add_child(UI.gap(10))
	await get_tree().process_frame; await get_tree().process_frame
	if focus and is_instance_valid(focus): s.scroll_vertical = int(maxf(0, focus.position.y - 4))

func _chest() -> Control:
	var n := Game.chests_waiting(); var into := Game.total_stars() % Game.CHEST_STARS; var c := UI.card(Color("3a1fb8") if n > 0 else UI.CARD, 18, Vector2(14, 10)); var foot: Control
	var bar := Control.new(); bar.custom_minimum_size.y = 8; bar.layout_direction = LAYOUT_DIRECTION_LTR
	for x in [[Color(1, 1, 1, 0.16), 1.0], [UI.GOLD, 1.0 if n > 0 else float(into) / Game.CHEST_STARS]]: var f := UI.fill(x[0], x[0], 4); f.anchor_right = maxf(0.03, x[1]); f.anchor_bottom = 1.0; bar.add_child(f)
	if n > 0: foot = UI.button(tr("open"), _open_chest, {"h": 44, "w": 82, "size": 14, "r": 14})
	else: foot = UI.number("%d/%d" % [into, Game.CHEST_STARS], 15, 800, UI.GOLD)
	c.add_child(UI.add(UI.row(12), [UI.icon("chest", 34, UI.GOLD), UI.add(UI.grow(UI.col(6)), [UI.label(tr("star_chest") if n < 2 else tr("star_chests") % n, 14, 700), bar]), foot])); return c

func _open_chest() -> void:
	var o := Game.open_chest(); if o.is_empty(): return
	Sound.play("win"); var prize := UI.coins(o.coins, 26); prize.alignment = ALIGNMENT_CENTER; var ic := UI.icon("chest", 84, UI.GOLD); ic.size_flags_horizontal = SIZE_SHRINK_CENTER; var v := UI.add(UI.col(14), [ic, UI.label(tr("star_chest"), 22, 800, Color.WHITE, true), prize])
	if o.shields > 0: v.add_child(UI.label(tr("plus_shield"), 16, 700, UI.SKY, true))
	v.add_child(UI.button(tr("great_ok"), func(): main.close_dialog(); main.reload())); main.dialog(v, false)

func _stop(c: Dictionary) -> Control:
	var open := Game.city_open(c); var list := Library.in_city(c.id); var done := list.filter(func(l): return Game.level_stars(l.id) > 0).size(); var full: bool = done == list.size(); var on: bool = c.id == city and open
	var badge := Control.new(); badge.custom_minimum_size = Vector2(42, 42); badge.size_flags_vertical = SIZE_SHRINK_BEGIN
	var f := UI.fill(Color("3f9bff") if open else Color("221b5c"), UI.VIOLET if open else Color("221b5c"), 14); f.set_anchors_preset(PRESET_FULL_RECT); var ic := UI.icon("check" if full else "music" if open else "lock", 22, Color.WHITE if open else Color("a39de6")); ic.set_anchors_and_offsets_preset(PRESET_CENTER); UI.add(badge, [f, ic])
	var head := UI.add(UI.row(8), [UI.add(UI.grow(UI.col(0)), [UI.fit(UI.label(tr(c.id), 22 if on else 18, 700, Color.WHITE if open else Color("b5b0e8"))), UI.label(tr(c.difficulty), 13, 500, UI.MUTE)]), UI.number("%d/%d" % [done, list.size()], 16, 700, UI.SKY) if open else UI.label(tr("needs_stars") % int(c.stars), 12, 600, Color("b5b0e8"))])
	var card: Control
	if on:
		card = UI.card(Color("2a1a8c"), 22, Vector2(14, 14)); var v := UI.col(12); card.add_child(v); v.add_child(head)
		var grid := GridContainer.new(); grid.columns = 5; grid.add_theme_constant_override("h_separation", 7); grid.add_theme_constant_override("v_separation", 7); v.add_child(grid)
		if not list.any(func(l): return l.id == level): level = list[0].id; for l in list: if Game.level_open(l): level = l.id
		for l in list: grid.add_child(_cell(l))
		var pick := Library.level(level)
		v.add_child(UI.fit(UI.label(tr("stage_n") % [int(pick.number), tr(pick.song)] + (" • " + tr("mirrored") if pick.mirror else ""), 14, 600)))
		v.add_child(UI.button(tr("go_stage"), func(): main.play(preload("res://src/ui/home.gd").job(pick)), {"icon": "play", "h": 54, "size": 18, "r": 17}))
	else:
		card = UI.inside(UI.button("", func(): city = c.id; level = ""; main.reload(), {"style": UI.CARD if open else Color("110d33"), "h": 80}), head, 16, 14); card.disabled = not open
	return UI.add(UI.row(14), [badge, UI.grow(card)])

func _cell(l: Dictionary) -> Control:
	var st := Game.level_stars(l.id); var open := Game.level_open(l); var on: bool = l.id == level
	var b := UI.button("", func(): level = l.id; main.reload(), {"style": Color.WHITE if on else Color("4fa8ff") if st > 0 else Color("4a35c0") if open else Color("21156b"), "h": 48, "w": 40, "r": 12}); b.disabled = not open
	var ink := Color("1a0f66") if on or st > 0 else Color.WHITE if open else Color("a39de6")
	var v := UI.col(0); v.alignment = ALIGNMENT_CENTER; v.add_child(UI.number(str(int(l.number)), 15, 800, ink))
	v.add_child(UI.stars(st, 9, Color(ink, 0.3), -1) if open else UI.icon("lock", 11, ink))
	if st > 0 or on: for k in st: v.get_child(1).get_child(k).modulate = Color("c96f00") if on else Color("fff27a")
	return UI.grow(UI.inside(b, v))
