extends VBoxContainer
var main: Control
var args := {}
static var genre := "all"
static var picked := "stadium"
static var difficulty := "medium"
static var listing := false
static var order := ""
static var words := ""
var _list: Array = []
var _car := Carousel.new()
var _info := UI.col(10)

func _ready() -> void:
	add_theme_constant_override("separation", 14)
	add_child(UI.pad(UI.add(UI.row(), [UI.fit(UI.label(tr("pick_song"), 26, 800)), UI.icon("star", 20, UI.GOLD), UI.number(str(Game.total_stars()), 16), UI.gap_w(4), UI.button("", func(): listing = not listing; main.reload(), {"icon": "music" if listing else "search", "isize": 24, "style": Color("1b1550"), "w": 48, "h": 44, "r": 13})])))
	var g := UI.row(8); var chosen: Button
	for k in ["all", "favorites", "hype", "electro", "oriental", "classical", "piano", "rhythm"]:
		var on: bool = k == genre
		var b := UI.button("  %s  " % tr(k), func(): genre = k; main.reload(), {"style": Color.WHITE if on else Color("1b1550"), "fg": Color("1a0f66") if on else Color.WHITE, "h": 44, "size": 14, "r": 13, "weight": 600}); g.add_child(b)
		if on: chosen = b
	add_child(UI.strip(UI.pad(g), chosen))
	if listing: _browse(); return
	_list = Library.songs.filter(func(x): return genre == "all" or x.genre == genre or (genre == "favorites" and Game.is_favorite(x.id)))
	if _list.is_empty(): add_child(UI.gap()); add_child(UI.pad(UI.wrap(UI.label(tr("no_favorites"), 16, 500, UI.MUTE, true)), 40)); add_child(UI.gap()); return
	var at := 0
	for i in _list.size(): if _list[i].id == picked: at = i
	_car.size_flags_vertical = SIZE_EXPAND_FILL; _car.custom_minimum_size.y = 150; add_child(_car)
	_car.setup(_list.map(func(x): return Library.cover(x.cover)), _list.map(func(x): return not Game.song_open(x)), at)
	_car.picked.connect(func(i): _show(i)); _car.tapped.connect(func(i): _hear(_list[i]))
	add_child(UI.pad(_info)); add_child(UI.gap(6)); _show(at)

## Every song as a row, with search: the gallery is slow going with this many covers.
func _browse() -> void:
	var box := LineEdit.new(); box.text = words; box.placeholder_text = tr("search_song"); box.clear_button_enabled = true; box.custom_minimum_size.y = 48; box.add_theme_font_override("font", UI.font(600)); box.add_theme_font_size_override("font_size", 16)
	for k in ["normal", "focus"]: box.add_theme_stylebox_override(k, UI.box(Color("1b1550"), 14, Vector2(16, 8)))
	add_child(UI.pad(box)); var rows := UI.col(8); var o := UI.row(8)
	for k in ["", "newest", "new_to_me"]:
		o.add_child(UI.grow(UI.button(tr(k if k != "" else "sort_gallery"), func(): order = k; main.reload(), {"style": UI.VIOLET if k == order else Color("1b1550"), "h": 40, "size": 13, "r": 12, "weight": 600})))
	add_child(UI.pad(o)); var s := UI.scroll(UI.pad(rows)); add_child(s); _fill(rows)
	box.text_changed.connect(func(t): words = t; _fill(rows); s.scroll_vertical = 0); box.text_submitted.connect(func(_t): box.release_focus())
func _fill(rows: Control) -> void:
	for c in rows.get_children(): rows.remove_child(c); c.queue_free()
	var found := Library.search(words, genre, order)
	if found.is_empty(): UI.add(rows, [UI.gap(30), UI.wrap(UI.label(tr("nothing_found"), 16, 500, UI.MUTE, true))]); return
	for x in found: rows.add_child(_line(x))
	rows.add_child(UI.gap(10))
func _line(s: Dictionary) -> Control:
	var open := Game.song_open(s); var top := Rules.DIFFICULTIES.reduce(func(a, d): return maxi(a, int(Game.best(s.id, d).get("stars", 0))), 0) as int
	var art := UI.fill(Color.WHITE, Color.WHITE, 12, {"tex": Library.cover(s.cover)}); art.custom_minimum_size = Vector2(54, 54); art.modulate = Color.WHITE if open else Color(0.45, 0.45, 0.6)
	var st := UI.stars(top, 12); st.alignment = BoxContainer.ALIGNMENT_BEGIN
	var end: Control = UI.icon("play", 24, UI.SKY) if open else UI.add(UI.row(3), [UI.number(str(int(s.stars)), 14, 700, UI.GOLD), UI.icon("lock", 18, UI.GOLD)])
	var r := UI.add(UI.row(12), [art, UI.add(UI.grow(UI.col(1)), [UI.fit(UI.label(tr(s.id), 16, 700)), UI.fit(UI.label(tr("by_bpm") % [tr(s.artist), s.bpm], 12, 500, UI.MUTE)), st]), end])
	return UI.inside(UI.button("", func(): picked = s.id; listing = false; genre = "all"; main.reload(), {"style": UI.CARD, "h": 74, "r": 18}), r, 12, 9)

func _practice(s: Dictionary) -> void:
	Sound.stop_preview(); var v := UI.col(12); var ic := UI.icon("practice", 56, UI.SKY); ic.size_flags_horizontal = SIZE_SHRINK_CENTER; UI.add(v, [ic, UI.label(tr("practice"), 23, 800, Color.WHITE, true), UI.label(tr(s.id) + " • " + tr(difficulty), 15, 500, UI.MUTE, true), UI.wrap(UI.label(tr("practice_help"), 14, 500, Color("d6d3f5"), true))])
	for x in Run.PRACTICE: v.add_child(UI.button(tr({0.6: "slow", 0.8: "medium_speed", 1.0: "full_speed"}[x]) + "  x%.1f" % x, func(): main.close_dialog(); main.play({"mode": "practice", "id": "", "song": s.id, "difficulty": difficulty, "speed": 1.0, "mirror": false, "coins": 0, "rate": x}), {"h": 54, "size": 17, "style": "main" if x == 0.6 else "soft"}))
	main.dialog(v)

func _heart(s: Dictionary, i: int) -> Button:
	var on := Game.is_favorite(s.id); return UI.button("", func(): Game.toggle_favorite(s.id); main.reload() if genre == "favorites" else _show(i), {"icon": "heart", "isize": 28, "w": 48, "h": 44, "style": "plain", "fg": Color("ff5c93") if on else Color(1, 1, 1, 0.32)})

func _hear(s: Dictionary) -> void:
	if Sound.previewing == s.id: Sound.stop_preview()
	else: Sound.preview(s)
	_show(_list.find(s))

func _show(i: int) -> void:
	var s: Dictionary = _list[i]; var was := picked; picked = s.id
	if was != picked and Sound.previewing != "": Sound.stop_preview()
	for c in _info.get_children(): c.queue_free(); _info.remove_child(c)
	var open := Game.song_open(s)
	UI.add(_info, [UI.add(UI.col(0), [UI.add(UI.row(4), [UI.gap_w(48), UI.fit(UI.label(tr(s.id), 28, 800, Color.WHITE, true)), _heart(s, i)]), UI.label(tr("by_bpm") % [tr(s.artist), s.bpm] if open else tr("needs_stars") % int(s.stars), 14, 500, UI.MUTE if open else UI.GOLD, true)])])
	var d := UI.row(0)
	for k in Rules.DIFFICULTIES:
		d.add_child(UI.grow(UI.button(tr(k), func(): difficulty = k; _show(i), {"style": "main" if k == difficulty else "plain", "fg": Color.WHITE if k == difficulty else Color("c3bff0"), "h": 44, "size": 13, "r": 13, "weight": 600})))
	var holder := UI.card(Color(0.07, 0.05, 0.23, 0.9), 16, Vector2(3, 3)); holder.add_child(d); _info.add_child(holder)
	var b := Game.best(s.id, difficulty); var c := UI.card(UI.CARD, 20, Vector2(14, 12)); c.custom_minimum_size.y = 96
	if b.is_empty(): c.add_child(UI.wrap(UI.label(tr("not_played"), 15, 500, UI.MUTE, true))); c.get_child(0).size_flags_vertical = SIZE_SHRINK_CENTER
	else:
		var r := UI.row(4); var line := UI.stars(int(b.stars), 16)
		if int(b.get("crowns", 0)) > 0: UI.add(line, [UI.icon("crown", 18, UI.GOLD), UI.number("x%d" % int(b.crowns), 14, 700, UI.GOLD)])
		if b.get("grade", "") != "": UI.add(line, [UI.gap_w(8), UI.number(b.grade, 20, 900, UI.GOLD)])
		c.add_child(UI.add(UI.col(8), [r, line]))
		for x in [[UI.num(int(b.score)), "your_best"], ["%.1f%%" % (b.accuracy * 100), "accuracy"], [str(int(b.combo)), "best_combo"]]: r.add_child(UI.grow(UI.add(UI.col(0), [UI.number(x[0], 19, 800, UI.SKY if x[1] == "your_best" else Color.WHITE), UI.label(tr(x[1]), 12, 500, UI.MUTE, true)])))
	_info.add_child(c)
	var hear := UI.button(tr("stop") if Sound.previewing == s.id else tr("preview"), func(): _hear(s), {"style": "soft", "icon": "pause" if Sound.previewing == s.id else "music", "h": 48, "size": 14, "r": 16})
	var go := UI.button(tr("start") if open else tr("needs_stars") % int(s.stars), func(): main.play({"mode": "free", "id": "", "song": s.id, "difficulty": difficulty, "speed": 1.0, "mirror": false, "coins": 0}), {"icon": "play" if open else "lock", "h": 66, "size": 21 if open else 15, "r": 22, "style": "main" if open else "soft"}); go.disabled = not open
	if not open and Ads.offered(): go = UI.ad_button(tr("play_once"), func(): main.play({"mode": "free", "id": "", "song": s.id, "difficulty": difficulty, "speed": 1.0, "mirror": false, "coins": 0}), {"h": 66, "size": 14, "r": 22})
	_info.add_child(go); var more := UI.row(10); more.add_child(UI.grow(hear)); _info.add_child(more)
	if open: more.add_child(UI.grow(UI.button(tr("practice"), func(): _practice(s), {"style": "soft", "icon": "practice", "h": 48, "size": 14, "r": 16})))
