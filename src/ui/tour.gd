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
	var v := UI.col(12); var s := UI.scroll(UI.pad(v)); add_child(s); var focus: Control
	for c in Library.cities:
		var n := _stop(c); v.add_child(n)
		if c.id == city: focus = n
	v.add_child(UI.gap(10))
	await get_tree().process_frame; await get_tree().process_frame
	if focus and is_instance_valid(focus): s.scroll_vertical = int(maxf(0, focus.position.y - 4))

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
	v.add_child(UI.stars(st, 10, Color(ink, 0.3), 0) if open else UI.icon("lock", 11, ink))
	if st > 0 or on: for k in st: v.get_child(1).get_child(k).modulate = Color("c96f00") if on else Color("fff27a")
	return UI.grow(UI.inside(b, v))
