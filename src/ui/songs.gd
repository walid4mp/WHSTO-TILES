extends VBoxContainer
var main: Control
var args := {}
static var genre := "all"
static var picked := "stadium"
static var difficulty := "medium"
var _list: Array = []
var _car := Carousel.new()
var _info := UI.col(10)

func _ready() -> void:
	add_theme_constant_override("separation", 14)
	add_child(UI.pad(UI.add(UI.row(), [UI.fit(UI.label(tr("pick_song"), 26, 800)), UI.icon("star", 20, UI.GOLD), UI.number(str(Game.total_stars()), 16)])))
	var g := UI.row(8); var chosen: Button
	for k in ["all", "favorites", "hype", "electro", "oriental", "classical", "piano", "rhythm"]:
		var on: bool = k == genre
		var b := UI.button("  %s  " % tr(k), func(): genre = k; main.reload(), {"style": Color.WHITE if on else Color("1b1550"), "fg": Color("1a0f66") if on else Color.WHITE, "h": 44, "size": 14, "r": 13, "weight": 600}); g.add_child(b)
		if on: chosen = b
	add_child(UI.strip(UI.pad(g), chosen))
	_list = Library.songs.filter(func(x): return genre == "all" or x.genre == genre or (genre == "favorites" and Game.is_favorite(x.id)))
	if _list.is_empty(): add_child(UI.gap()); add_child(UI.pad(UI.wrap(UI.label(tr("no_favorites"), 16, 500, UI.MUTE, true)), 40)); add_child(UI.gap()); return
	var at := 0
	for i in _list.size(): if _list[i].id == picked: at = i
	_car.size_flags_vertical = SIZE_EXPAND_FILL; _car.custom_minimum_size.y = 150; add_child(_car)
	_car.setup(_list.map(func(x): return Library.cover(x.cover)), _list.map(func(x): return not Game.song_open(x)), at)
	_car.picked.connect(func(i): _show(i)); _car.tapped.connect(func(i): _hear(_list[i]))
	add_child(UI.pad(_info)); add_child(UI.gap(6)); _show(at)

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
	var hear := UI.button(tr("stop") if Sound.previewing == s.id else tr("preview"), func(): _hear(s), {"style": "soft", "icon": "pause" if Sound.previewing == s.id else "music", "h": 66, "w": 124, "size": 14, "r": 22})
	var go := UI.button(tr("start") if open else tr("needs_stars") % int(s.stars), func(): main.play({"mode": "free", "id": "", "song": s.id, "difficulty": difficulty, "speed": 1.0, "mirror": false, "coins": 0}), {"icon": "play" if open else "lock", "h": 66, "size": 21 if open else 15, "r": 22, "style": "main" if open else "soft"}); go.disabled = not open
	if not open and Ads.offered(): go = UI.ad_button(tr("play_once"), func(): main.play({"mode": "free", "id": "", "song": s.id, "difficulty": difficulty, "speed": 1.0, "mirror": false, "coins": 0}), {"h": 66, "size": 14, "r": 22})
	_info.add_child(UI.add(UI.row(12), [UI.grow(go), hear]))
