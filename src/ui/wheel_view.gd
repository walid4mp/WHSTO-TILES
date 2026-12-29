class_name WheelView
extends Control
## The wheel of fortune and its dialog.

const INKS := ["5b2be0", "167bfa", "8a2fd0", "0f9ab8", "3a3fd8", "c02a8a", "1a9a6a", "e0901a"]
var turn := 0.0:
	set(v): turn = v; queue_redraw()

func _init() -> void: custom_minimum_size = Vector2(270, 284); size_flags_horizontal = SIZE_SHRINK_CENTER; mouse_filter = MOUSE_FILTER_IGNORE; layout_direction = LAYOUT_DIRECTION_LTR

func _draw() -> void:
	var c := Vector2(135, 149); var q := 128.0; var a := TAU / 8.0; draw_circle(c, q + 7, UI.GOLD)
	for i in 8:
		var from := turn + i * a - a / 2 - PI / 2; var p := PackedVector2Array([c]); for k in 13: p.append(c + Vector2.from_angle(from + a * k / 12.0) * q)
		draw_colored_polygon(p, Color(INKS[i])); draw_line(c, p[1], Color(1, 1, 1, 0.35), 2.0, true)
	for i in 8:
		var s: Array = Wheel.SLICES[i]; draw_set_transform(c, turn + i * a); var icon: Texture2D = load("res://art/icons/%s.png" % {"coins": "coin", "shields": "shield", "wide": "wide"}[s[0]])
		draw_texture_rect(icon, Rect2(-15, -q + 12, 30, 30), false); var t := {"coins": str(s[1]), "shields": "x%d" % s[1], "wide": "%d'" % s[1]}[s[0]] as String; draw_string(UI.font(800), Vector2(-40, -q + 62), t, HORIZONTAL_ALIGNMENT_CENTER, 80, 17, Color.WHITE)
	draw_set_transform(Vector2.ZERO); draw_circle(c, 22, Color.WHITE); draw_circle(c, 14, UI.VIOLET); draw_colored_polygon(PackedVector2Array([Vector2(119, 2), Vector2(151, 2), Vector2(135, 38)]), Color("ff3d6f"))

static func words(i: int) -> String:
	var s: Array = Wheel.SLICES[i]; var t := TranslationServer
	return str(t.translate({"coins": "n_coins", "shields": "shields_gift", "wide": "wide_gift"}[s[0]])) % s[1]

static func open(main: Control) -> void:
	var v := UI.col(12); var w := WheelView.new(); var said := UI.label(main.tr("wheel_help"), 15, 600, Color("d6d3f5"), true); UI.wrap(said); said.custom_minimum_size.y = 44
	var odds := []; for i in Wheel.SLICES.size(): odds.append("%s (%d%%)" % [words(i), Wheel.SLICES[i][2]])
	var foot := UI.col(10); UI.add(v, [UI.label(main.tr("wheel"), 23, 800, Color.WHITE, true), w, said, foot, UI.wrap(UI.label(main.tr("odds") + " " + " • ".join(odds), 11, 500, UI.MUTE, true))]); _foot(main, foot, w, said); main.dialog(v, false)

static func _foot(main: Control, foot: Control, w: WheelView, said: Label) -> void:
	for x in foot.get_children(): x.queue_free()
	if Wheel.ready(): foot.add_child(UI.button(main.tr("spin"), func(): _go(main, foot, w, said, false), {"h": 58, "size": 19, "icon": "wheel"}))
	elif Wheel.by_ad() and Ads.offered(): foot.add_child(UI.ad_button(main.tr("spin_ad"), func(): _go(main, foot, w, said, true), {"h": 56}))
	else: foot.add_child(UI.label(main.tr("spin_tomorrow"), 14, 600, UI.GOLD, true))
	foot.add_child(UI.button(main.tr("close"), func(): main.close_dialog(); main.reload(), {"style": "soft", "h": 48}))

static func _go(main: Control, foot: Control, w: WheelView, said: Label, ad: bool) -> void:
	var i := Wheel.spin(ad)
	if i < 0: return
	for x in foot.get_children(): x.queue_free()
	said.text = ""; var t := w.create_tween(); t.tween_property(w, "turn", TAU * 6.0 - i * TAU / 8.0, 3.2).from(fmod(w.turn, TAU)).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT); await t.finished
	if not is_instance_valid(w) or not w.is_inside_tree(): return
	Sound.play("win"); Sound.buzz(60); said.text = main.tr("you_won") % words(i); said.add_theme_color_override("font_color", UI.GOLD); _foot(main, foot, w, said)
