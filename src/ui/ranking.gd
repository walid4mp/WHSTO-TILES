extends VBoxContainer
## World, country and friends rankings: overall, today's and this week's challenge, or one song (args.board).
var main: Control
var args := {}
static var kind := "r_total"
static var scope := "world"
var _v: VBoxContainer
var _own: PanelContainer
var _under: Label
var _ends := 0
var _turn := 0

func _ready() -> void:
	add_theme_constant_override("separation", 10); add_child(UI.header(tr("ranking"), back))
	if args.has("board"): kind = "song"
	elif kind == "song": kind = "r_total"
	_under = UI.wrap(UI.label("", 13, 600, UI.MUTE, true))
	if kind == "song":
		var b: PackedStringArray = args.board.split(":"); _under.text = "%s • %s" % [tr(b[-2]), tr(b[-1])]; _under.add_theme_font_size_override("font_size", 16)
	else: add_child(_tabs([["r_total", tr("r_total")], ["daily", tr("daily")], ["weekly", tr("weekly")]], kind, func(x): kind = x; main.reload(), true))
	add_child(_tabs([["world", tr("r_world")], ["country", tr("r_country")], ["friends", tr("r_friends")]], scope, func(x): scope = x; main.reload(), false)); add_child(UI.pad(_under))
	_v = UI.col(7); add_child(UI.scroll(UI.pad(_v))); _own = UI.card(Color("3a1fb8"), 18, Vector2(14, 8)); _own.hide(); add_child(UI.pad(_own)); add_child(UI.gap_w(1)); _load()
func back() -> void: main.show_screen("home")
func _tabs(list: Array, on: String, pick: Callable, big: bool) -> Control:
	var r := UI.row(8)
	for x in list: r.add_child(UI.grow(UI.button(x[1], func(): if x[0] != on: pick.call(x[0]), {"style": ("main" if big else Color("4a2fd0")) if x[0] == on else "soft" if big else Color(1, 1, 1, 0.06), "h": 46 if big else 40, "size": 14 if big else 13, "r": 14})))
	return UI.pad(r)
func _process(_dt: float) -> void:
	if _ends == 0: return
	var left := int(_ends - Time.get_unix_time_from_system()); _under.text = tr("r_ends") % (UI.clock(left) if left < 86400 else tr("days_left") % ceili(left / 86400.0)) if left > 0 else tr("done")

func _tell(text: String, button := "", on := Callable()) -> void:
	for c in _v.get_children(): c.queue_free(); _v.remove_child(c)
	UI.add(_v, [UI.gap(26), UI.icon("crown", 60, Color("6b64b5")), UI.wrap(UI.label(text, 16, 600, Color("d6d3f5"), true)), UI.gap(6)])
	if button != "": _v.add_child(UI.button(button, on))
func _load() -> void:
	var board: String = args.get("board", "total"); var ch := {}
	if kind in ["daily", "weekly"]: ch = Library.challenge(kind); board = Cloud.challenge_board(ch); _ends = int(ch.ends)
	elif kind == "r_total": _under.text = tr("r_help_total")
	if not Cloud.signed_in(): _tell(tr("r_join"), tr("account_off"), func(): main.show_screen("account")); return
	_tell(tr("loading")); _turn += 1; var turn := _turn
	if scope == "country" and Cloud.me.is_empty(): await Cloud.refresh_me()
	if not is_inside_tree(): return
	if scope == "country" and Cloud.country() == "" and not Cloud.me.is_empty(): _tell(tr("r_no_country"), tr("choose_country"), func(): main.show_screen("account", {"page": "country"})); return
	var r := await Cloud.rpc_call("board", {"p_board": board, "p_scope": scope})
	if not is_inside_tree() or turn != _turn: return
	if not r.ok: _tell(preload("res://src/ui/account.gd").why(r.why), tr("try_again"), main.reload); return
	var rows: Array = r.data.rows
	if rows.is_empty() or (scope == "friends" and rows.size() == 1 and rows[0].me):
		if scope == "friends": _tell(tr("r_no_friends"), tr("add_friend"), func(): main.show_screen("account"))
		else: _tell(tr("r_empty"), tr("play_challenge") if not ch.is_empty() else tr("play_now"), func(): main.play(ch.merged({"mode": "challenge"}) if not ch.is_empty() else preload("res://src/ui/home.gd").job(Game.current_level())))
		return
	for c in _v.get_children(): c.queue_free(); _v.remove_child(c)
	_v.add_child(_podium(rows.filter(func(x): return int(x.rank) <= 3)))
	for x in rows: if int(x.rank) > 3 and int(x.rank) <= 50: _v.add_child(_line(x))
	_v.add_child(UI.label(tr("r_players") % UI.num(int(r.data.players)), 12, 500, UI.MUTE, true)); _v.add_child(UI.gap(6))
	var mine := rows.filter(func(x): return x.me)
	if not mine.is_empty() and int(mine[0].rank) > 3: _own.add_child(_words(mine[0])); _own.show()

func _podium(top: Array) -> Control:
	var r := UI.row(8); r.alignment = ALIGNMENT_CENTER; r.layout_direction = Control.LAYOUT_DIRECTION_LTR
	for n in [2, 1, 3]:
		var x: Array = top.filter(func(t): return int(t.rank) == n); var c: Color = {1: UI.GOLD, 2: Color("cfd6ea"), 3: Color("e39a5f")}[n]; var side := UI.col(4); side.alignment = ALIGNMENT_END; r.add_child(UI.grow(side))
		if x.is_empty(): continue
		var f: Dictionary = x[0]; var ring := UI.card(c, 24 if n == 1 else 20, Vector2(3, 3)); ring.size_flags_horizontal = SIZE_SHRINK_CENTER; ring.add_child(preload("res://src/ui/account.gd").face(f.avatar, 74 if n == 1 else 58))
		var step := PanelContainer.new(); var st := UI.box(Color(c, 0.22), 16, Vector2(6, 8)); st.corner_radius_bottom_left = 0; st.corner_radius_bottom_right = 0; st.border_color = c; st.border_width_top = 3; step.add_theme_stylebox_override("panel", st); step.custom_minimum_size.y = {1: 92, 2: 72, 3: 62}[n]; step.mouse_filter = MOUSE_FILTER_IGNORE
		step.add_child(UI.add(UI.col(0), [UI.number(str(n), 24 if n == 1 else 19, 900, c), UI.number(UI.num(int(f.score)), 14, 800)]))
		if n == 1: var cr := UI.icon("crown", 26, UI.GOLD); side.add_child(cr)
		var nm := UI.fit(UI.label(f.name, 14, 800, UI.SKY if f.me else Color.WHITE, true)); nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; UI.add(side, [ring, nm, UI.fit(UI.label(Countries.name_of(str(f.country)), 11, 500, UI.MUTE, true)), step])
		if not f.me: ring.mouse_filter = MOUSE_FILTER_STOP; ring.gui_input.connect(func(e): if e is InputEventMouseButton and not e.pressed: _report(f))
	return r
func _words(x: Dictionary) -> Control:
	var no := UI.number(str(int(x.rank)), 16, 800, UI.MUTE); no.custom_minimum_size.x = 34; var who := UI.col(0); who.alignment = ALIGNMENT_CENTER; who.add_child(UI.fit(UI.label(x.name, 15, 700)))
	if x.country != null: who.add_child(UI.fit(UI.label(Countries.name_of(x.country), 11, 500, UI.MUTE)))
	return UI.add(UI.row(10), [no, preload("res://src/ui/account.gd").face(x.avatar), UI.grow(who), UI.number(UI.num(int(x.score)), 15)])
func _line(x: Dictionary) -> Control:
	return UI.inside(UI.button("", func(): if not x.me: _report(x), {"style": Color("3a1fb8") if x.me else UI.CARD, "h": 56, "r": 16}), _words(x), 12, 7)
func _report(x: Dictionary) -> void:
	var v := UI.add(UI.col(12), [UI.wrap(UI.label(tr("report_q") % x.name, 19, 700, Color.WHITE, true))])
	for y in [["name", "report_name"], ["cheating", "report_cheat"]]: v.add_child(UI.button(tr(y[1]), func():
		var r := await Cloud.rpc_call("report", {"p_target": x.id, "p_reason": y[0]})
		if is_inside_tree(): main.dialog(UI.add(UI.col(16), [UI.wrap(UI.label(tr("reported") if r.ok else preload("res://src/ui/account.gd").why(r.why), 17, 600, Color.WHITE, true)), UI.button(tr("close"), main.close_dialog)])), {"style": "soft"}))
	v.add_child(UI.button(tr("cancel"), main.close_dialog)); main.dialog(v)
