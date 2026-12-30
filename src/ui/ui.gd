class_name UI
## Small widget kit for the Stage look. Everything uses containers, so Arabic mirrors by itself.

const INK := Color("080718"); const CARD := Color("15103f"); const CARD2 := Color("221a66"); const MUTE := Color("b9b5e8")
const BLUE := Color("167bfa"); const VIOLET := Color("7029d9"); const GOLD := Color("ffc933"); const SKY := Color("8fc9ff"); const PINK := Color("ff7a9f")
static var _fonts := {}

static func font(weight: int) -> Font:
	if not _fonts.has(weight):
		var f := FontVariation.new(); f.base_font = preload("res://fonts/Alexandria.ttf")
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}; _fonts[weight] = f
	return _fonts[weight]

static func num(n: int) -> String:
	var s := str(absi(n)); var o := ""
	while s.length() > 3: o = "," + s.right(3) + o; s = s.left(-3)
	return ("-" if n < 0 else "") + s + o

static func label(text: String, size := 15, weight := 500, color := Color.WHITE, center := false) -> Label:
	var l := Label.new(); l.text = text; l.add_theme_font_override("font", font(weight)); l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE; l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	if center: l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l
static func number(text: String, size := 15, weight := 700, color := Color.WHITE) -> Label:
	var l := label(text, size, weight, color, true); l.text_direction = Control.TEXT_DIRECTION_LTR; return l
static func fit(l: Label) -> Label:  # long text: use the free width, then ellipsis
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; return l
static func wrap(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; return l

static func pic(tex: Texture2D, w: float, h := -1.0) -> TextureRect:
	var t := TextureRect.new(); t.texture = tex; t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(w, w if h < 0 else h); t.mouse_filter = Control.MOUSE_FILTER_IGNORE; t.size_flags_vertical = Control.SIZE_SHRINK_CENTER; t.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; return t
static func icon(n: String, size := 24.0, color := Color.WHITE) -> TextureRect:
	var t := pic(load("res://art/icons/%s.png" % n), size); t.modulate = color; return t
## The arrow that leads on, in the reading direction.
static func onward() -> String: return "left" if TranslationServer.get_locale() == "ar" else "right"
static func stars(n: int, size := 16.0, off := Color("4a4390"), sep := 2) -> HBoxContainer:
	var b := row(sep); b.layout_direction = Control.LAYOUT_DIRECTION_LTR; b.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in 5: b.add_child(icon("star", size, GOLD if i < n else off))
	return b

static func fill(a: Color, b: Color, radius := 22.0, opts := {}) -> Control:
	var c: Control
	if opts.has("tex"):
		c = TextureRect.new(); c.texture = opts.tex; c.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; c.stretch_mode = TextureRect.STRETCH_SCALE
	else: c = ColorRect.new()
	var m := ShaderMaterial.new(); m.shader = preload("res://src/shaders/fill.gdshader"); c.material = m
	m.set_shader_parameter("a", a); m.set_shader_parameter("b", b); m.set_shader_parameter("radius", radius); m.set_shader_parameter("use_tex", opts.has("tex"))
	for k in ["border", "shine", "vertical", "hue"]: m.set_shader_parameter(k, opts.get(k, 0.0))
	var up := func(): m.set_shader_parameter("size", c.size)
	c.resized.connect(up); c.mouse_filter = Control.MOUSE_FILTER_IGNORE; return c

static func box(color: Color, radius := 20, pad := Vector2(16, 12)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new(); s.bg_color = color; s.set_corner_radius_all(radius); s.corner_detail = 12
	s.content_margin_left = pad.x; s.content_margin_right = pad.x; s.content_margin_top = pad.y; s.content_margin_bottom = pad.y; return s
static func card(color := CARD, radius := 20, pad := Vector2(16, 12)) -> PanelContainer:
	var p := PanelContainer.new(); p.add_theme_stylebox_override("panel", box(color, radius, pad)); p.mouse_filter = Control.MOUSE_FILTER_IGNORE; return p

static func row(sep := 8) -> HBoxContainer: var b := HBoxContainer.new(); b.add_theme_constant_override("separation", sep); b.mouse_filter = Control.MOUSE_FILTER_IGNORE; return b
static func col(sep := 4) -> VBoxContainer: var b := VBoxContainer.new(); b.add_theme_constant_override("separation", sep); b.mouse_filter = Control.MOUSE_FILTER_IGNORE; return b
static func pad(c: Control, x := 20, y := 0) -> MarginContainer:
	var m := MarginContainer.new(); m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for s in ["left", "right"]: m.add_theme_constant_override("margin_" + s, x)
	for s in ["top", "bottom"]: m.add_theme_constant_override("margin_" + s, y)
	m.add_child(c); return m
static func gap(h := 0.0) -> Control:
	var c := Control.new(); c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if h > 0: c.custom_minimum_size.y = h
	else: c.size_flags_vertical = Control.SIZE_EXPAND_FILL; c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c
static func gap_w(w: float) -> Control: var c := Control.new(); c.custom_minimum_size.x = w; c.mouse_filter = Control.MOUSE_FILTER_IGNORE; return c
static func grow(c: Control, ratio := 1.0) -> Control: c.size_flags_horizontal = Control.SIZE_EXPAND_FILL; c.size_flags_stretch_ratio = ratio; return c
static func add(parent: Node, kids: Array) -> Node:
	for k in kids: parent.add_child(k)
	return parent

## style: main (brand gradient), soft, plain (invisible hit area), or a Color
static func button(text: String, on: Callable, opts := {}) -> Button:
	var b := Button.new(); var both: bool = text != "" and opts.has("icon"); b.text = "" if both else text; b.focus_mode = Control.FOCUS_ALL; b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.custom_minimum_size = Vector2(opts.get("w", 44), opts.get("h", 54)); b.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	for s in ["normal", "hover", "pressed", "disabled", "hover_pressed"]: b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	var fs := StyleBoxFlat.new(); fs.draw_center = false; fs.set_border_width_all(2); fs.border_color = SKY; fs.set_corner_radius_all(int(opts.get("r", 20))); b.add_theme_stylebox_override("focus", fs if not OS.has_feature("mobile") else StyleBoxEmpty.new())
	b.add_theme_font_override("font", font(opts.get("weight", 700))); b.add_theme_font_size_override("font_size", opts.get("size", 16)); b.add_theme_constant_override("h_separation", 10)
	var fg: Color = opts.get("fg", Color.WHITE)
	for s in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]: b.add_theme_color_override(s, fg)
	for s in ["font_disabled_color", "icon_disabled_color"]: b.add_theme_color_override(s, Color(fg, 0.55))
	if both:  # Button pins its icon to the edge, so lay the pair out centred
		var r := row(10); r.alignment = BoxContainer.ALIGNMENT_CENTER; r.set_anchors_preset(Control.PRESET_FULL_RECT); var t := label(text, opts.get("size", 16), opts.get("weight", 700), fg, true)
		add(r, [icon(opts.icon, opts.get("isize", 22), fg), t]); b.add_child(r); r.minimum_size_changed.connect(func(): b.custom_minimum_size.x = maxf(opts.get("w", 44), r.get_combined_minimum_size().x + 16))
	elif opts.has("icon"):
		b.icon = load("res://art/icons/%s.png" % opts.icon); b.add_theme_constant_override("icon_max_width", opts.get("isize", 22)); b.expand_icon = false
		if text == "": b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var st: Variant = opts.get("style", "main")
	if st is Color or st != "plain":
		var f := fill(BLUE, VIOLET, opts.get("r", 20), {"shine": 0.35}) if st is String and st == "main" else fill(st if st is Color else CARD2, st if st is Color else CARD2, opts.get("r", 20))
		f.show_behind_parent = true; f.set_anchors_preset(Control.PRESET_FULL_RECT); b.add_child(f, false, Node.INTERNAL_MODE_FRONT)
	b.pressed.connect(func(): Sound.play("click"); on.call())
	b.button_down.connect(func(): _press(b, 0.96)); b.button_up.connect(func(): _press(b, 1.0)); return b
static func _press(b: Control, s: float) -> void:
	b.pivot_offset = b.size / 2; b.create_tween().tween_property(b, "scale", Vector2.ONE * s, 0.08)
## Puts laid-out content inside a button instead of plain text.
static func inside(b: Button, c: Control, x := 0, y := 0) -> Button:
	var m := pad(c, x, y); m.set_anchors_preset(Control.PRESET_FULL_RECT); b.add_child(m)
	var base := b.custom_minimum_size
	var up := func(): b.custom_minimum_size.y = maxf(base.y, m.get_combined_minimum_size().y); b.custom_minimum_size.x = maxf(base.x, m.get_combined_minimum_size().x)
	m.minimum_size_changed.connect(up); up.call(); return b

## A button that plays a rewarded ad and calls `on` only if it was watched to the end.
static func ad_button(text: String, on: Callable, opts := {}) -> Button:
	var b := button(text, func(): pass, {"icon": "ad"}.merged(opts, true)); var face: Label = b.get_child(0).get_child(1)
	var show := func(): b.disabled = not Ads.ready_now; b.modulate.a = 1.0 if Ads.ready_now else 0.6; face.text = text if Ads.ready_now else TranslationServer.translate("ad_wait")
	show.call(); Ads.changed.connect(show); b.tree_exiting.connect(func(): if Ads.changed.is_connected(show): Ads.changed.disconnect(show))
	b.pressed.connect(func(): if await Ads.watch(): on.call())
	return b

## A sideways strip of chips that opens with the chosen one in view (Godot starts at the left edge, which is the end in Arabic).
static func strip(chips: Control, chosen: Control) -> ScrollContainer:
	var s := ScrollContainer.new(); s.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER; s.custom_minimum_size.y = 44; s.add_child(chips)
	s.ready.connect(_open_strip.bind(s, chosen)); return s
static func _open_strip(s: ScrollContainer, chosen: Control) -> void:
	await s.get_tree().process_frame
	if not is_instance_valid(s) or not is_instance_valid(chosen): return
	if s.is_layout_rtl(): s.scroll_horizontal = 1 << 20; await s.get_tree().process_frame
	if is_instance_valid(s) and is_instance_valid(chosen): s.ensure_control_visible(chosen)
static func scroll(c: Control) -> ScrollContainer:
	var s := ScrollContainer.new(); s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; s.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL; s.size_flags_horizontal = Control.SIZE_EXPAND_FILL; c.size_flags_horizontal = Control.SIZE_EXPAND_FILL; s.add_child(c); return s
static func coins(n: int, size := 15) -> HBoxContainer: return add(row(5), [number(num(n), size), icon("coin", size + 5)])
static func clock(sec: int) -> String: return "%02d:%02d:%02d" % [sec / 3600, sec / 60 % 60, sec % 60]

static func input(hint: String, opts := {}) -> LineEdit:
	var e := LineEdit.new(); e.placeholder_text = hint; e.custom_minimum_size.y = 52; e.max_length = opts.get("max", 100); e.secret = opts.get("secret", false); e.text = opts.get("text", ""); e.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	e.virtual_keyboard_type = opts.get("keys", LineEdit.KEYBOARD_TYPE_DEFAULT); e.add_theme_font_override("font", font(600)); e.add_theme_font_size_override("font_size", 17)
	for s in ["normal", "focus"]: e.add_theme_stylebox_override(s, box(Color(1, 1, 1, 0.10 if s == "normal" else 0.2), 14, Vector2(14, 8)))
	return e
## The round top bar of a screen that was opened from another one.
static func header(text: String, on_back: Callable) -> Control:
	return pad(add(row(12), [button("", on_back, {"style": Color("1b1550"), "r": 14, "h": 46, "w": 46, "icon": "right" if TranslationServer.get_locale() == "ar" else "left"}), fit(label(text, 26, 800))]))
