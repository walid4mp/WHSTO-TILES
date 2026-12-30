extends Control
## App shell: background, one screen at a time, navigation bar, dialogs and the back button.

const TABS := [["home", "home"], ["songs", "music"], ["tour", "map"], ["shop", "shop"], ["me", "user"]]
const SCREENS := {"home": preload("res://src/ui/home.gd"), "songs": preload("res://src/ui/songs.gd"), "tour": preload("res://src/ui/tour.gd"), "shop": preload("res://src/ui/shop.gd"),
	"me": preload("res://src/ui/profile.gd"), "season": preload("res://src/ui/season.gd"), "account": preload("res://src/ui/account.gd"), "ranking": preload("res://src/ui/ranking.gd"), "results": preload("res://src/ui/results.gd"), "play": preload("res://src/play/play.gd")}
var current := ""
var args := {}
var screen: Control
var _bg := TextureRect.new()
var _dim := TextureRect.new()
var _body := MarginContainer.new()
var _nav := PanelContainer.new()
var _dialog: Control
var _busy := false

func _ready() -> void:
	set_locale(Save.data.settings.locale)
	for t in [_bg, _dim]: t.set_anchors_preset(PRESET_FULL_RECT); t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; t.mouse_filter = MOUSE_FILTER_IGNORE; add_child(t)
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_body.set_anchors_preset(PRESET_FULL_RECT); _body.mouse_filter = MOUSE_FILTER_IGNORE; add_child(_body)
	_nav.add_theme_stylebox_override("panel", UI.box(Color("0b0923"), 0, Vector2(8, 8))); _nav.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE); _nav.grow_vertical = GROW_DIRECTION_BEGIN; add_child(_nav)
	get_viewport().size_changed.connect(_insets); show_screen("home")

func set_locale(l: String) -> void:
	if l == "": l = OS.get_locale_language()
	if not l in ["ar", "en", "fr"]: l = "en"
	TranslationServer.set_locale(l); layout_direction = LAYOUT_DIRECTION_RTL if l == "ar" else LAYOUT_DIRECTION_LTR

func insets() -> Vector2:
	if not OS.has_feature("mobile"): return Vector2(12, 0)
	var win := Vector2(DisplayServer.window_get_size()); var safe := DisplayServer.get_display_safe_area(); var k := size.y / maxf(win.y, 1)
	return Vector2(maxf(12, safe.position.y * k + 4), clampf((win.y - safe.end.y) * k, 0, 48))
func _insets() -> void:
	var full: bool = current == "play"; var i := insets(); var side := 0 if full else int(maxf(0, (size.x - 480) / 2))
	_body.add_theme_constant_override("margin_top", 0 if full else int(i.x) + 8); _body.add_theme_constant_override("margin_bottom", 0 if full else (int(i.y) + (int(_nav.size.y) if _nav.visible else 12)))
	_body.add_theme_constant_override("margin_left", side); _body.add_theme_constant_override("margin_right", side)

func show_screen(n: String, a := {}) -> void:
	if _busy: return
	Sound.stop_preview(); _busy = true
	if screen:
		var t := create_tween(); t.tween_property(_body, "modulate:a", 0.0, 0.09); await t.finished
		screen.queue_free(); _body.remove_child(screen)
	current = n; args = a; OS.low_processor_usage_mode = n != "play"; Engine.max_fps = 60 if n != "play" or Save.data.settings.lite else 0; _background(); _build_nav()  # menus only redraw when something moves
	screen = SCREENS[n].new(); screen.main = self; screen.args = a; _body.add_child(screen)
	_insets.call_deferred(); create_tween().tween_property(_body, "modulate:a", 1.0, 0.14); _busy = false
func reload() -> void: show_screen(current, args)

func _background() -> void:
	_bg.visible = current != "play"; _dim.visible = _bg.visible
	_bg.texture = preload("res://art/home.webp") if current == "home" else preload("res://art/hall.webp")
	var g := Gradient.new(); g.set_color(0, Color(UI.INK, 0.0 if current == "home" else 0.25)); g.set_color(1, Color(UI.INK, 0.0 if current == "home" else 1.0)); g.set_offset(1, 0.45)
	var gt := GradientTexture2D.new(); gt.gradient = g; gt.fill_to = Vector2(0, 1); gt.width = 4; _dim.texture = gt

func _build_nav() -> void:
	for c in _nav.get_children(): c.queue_free(); _nav.remove_child(c)
	_nav.visible = not current in ["play", "results"]
	var r := UI.row(0); var pad := UI.pad(r, 0, 0); pad.add_theme_constant_override("margin_bottom", int(insets().y)); _nav.add_child(pad)
	for t in TABS:
		var on: bool = t[0] == current; var c := UI.col(3); c.alignment = BoxContainer.ALIGNMENT_CENTER
		UI.add(c, [UI.icon(t[1], 25, Color("6fb4ff") if on else Color("9a95d0")), UI.label(tr(t[0]), 11, 700 if on else 500, Color.WHITE if on else Color("a9a4de"), true)])
		if t[0] == "shop" and (Wheel.ready() or Game.gift().ready): var dot := Panel.new(); var ds := StyleBoxFlat.new(); ds.bg_color = Color("ff3d6f"); ds.set_corner_radius_all(5); dot.add_theme_stylebox_override("panel", ds); dot.mouse_filter = Control.MOUSE_FILTER_IGNORE; dot.position = Vector2(19, -3); dot.size = Vector2(10, 10); c.get_child(0).add_child(dot)
		r.add_child(UI.grow(UI.inside(UI.button("", func(): if current != t[0]: show_screen(t[0]), {"style": "plain", "h": 58, "r": 14}), c)))

func play(job: Dictionary) -> void:
	if not Save.data.seen_help and int(Save.data.stats.plays) == 0: Help.open(self, tr("start"), func(): play(job))
	else: show_screen("play", job)

func dialog(content: Control, dismiss := true) -> void:
	close_dialog(); _dialog = Control.new(); _dialog.set_anchors_preset(PRESET_FULL_RECT); add_child(_dialog)
	var shade := ColorRect.new(); shade.color = Color(0.02, 0.015, 0.08, 0.82); shade.set_anchors_preset(PRESET_FULL_RECT); _dialog.add_child(shade)
	if dismiss: shade.gui_input.connect(func(e): if e is InputEventMouseButton and not e.pressed: close_dialog())
	var c := CenterContainer.new(); c.set_anchors_preset(PRESET_FULL_RECT); c.mouse_filter = MOUSE_FILTER_IGNORE; _dialog.add_child(c)
	var p := UI.card(Color("1b1550"), 26, Vector2(22, 22)); p.mouse_filter = MOUSE_FILTER_STOP; p.custom_minimum_size.x = minf(size.x - 36, 400); p.add_child(content); c.add_child(p)
	_dialog.modulate.a = 0; create_tween().tween_property(_dialog, "modulate:a", 1.0, 0.12)
func close_dialog() -> void:
	if _dialog: _dialog.queue_free(); _dialog = null
func ask(text: String, yes: String, on_yes: Callable) -> void:
	dialog(UI.add(UI.col(18), [UI.wrap(UI.label(text, 18, 600, Color.WHITE, true)), UI.add(UI.row(10), [UI.grow(UI.button(tr("cancel"), close_dialog, {"style": "soft"})), UI.grow(UI.button(yes, func(): close_dialog(); on_yes.call()))])]))

func back() -> void:
	if current == "play": screen.back()  # its dialogs need an answer
	elif _dialog: close_dialog()
	elif screen.has_method("back"): screen.back()
	elif current == "home": ask(tr("exit_q"), tr("quit"), func(): Save.flush(); get_tree().quit())
	else: show_screen("home")
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST: back()
func _unhandled_key_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"): back()
