class_name Carousel
extends Control
## Swipeable cover flow.
signal picked(i: int)
signal tapped(i: int)
var items: Array[Control] = []
var index := 0
var _pos := 0.0
var _drag := false
var _moved := 0.0
var _v := 0.0

func setup(textures: Array, locked: Array, start: int) -> void:
	for c in get_children(): c.queue_free()
	items.clear(); index = clampi(start, 0, textures.size() - 1); _pos = index; mouse_filter = MOUSE_FILTER_STOP; clip_contents = false
	for i in textures.size():
		var c := UI.fill(Color.WHITE, Color.WHITE, 28, {"tex": textures[i], "border": 2.5}); add_child(c); items.append(c)
		if locked[i]:
			var k := UI.icon("lock", 56); k.set_anchors_and_offsets_preset(PRESET_CENTER); k.grow_horizontal = GROW_DIRECTION_BOTH; k.grow_vertical = GROW_DIRECTION_BOTH; c.add_child(k); c.set_meta("lock", true)
	_layout()
func _dir() -> float: return -1.0 if is_layout_rtl() else 1.0
func go(i: int) -> void:
	i = clampi(i, 0, items.size() - 1)
	if i != index: index = i; Sound.play("click"); picked.emit(i)
func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed: _drag = true; _moved = 0.0; _v = 0.0
		else:
			_drag = false
			if absf(_moved) < 8:
				var side := signf(e.position.x - size.x / 2) if absf(e.position.x - size.x / 2) > size.y * 0.5 else 0.0
				if side == 0: tapped.emit(index)
				else: go(index + int(side * _dir()))
			else: go(roundi(_pos + clampf(_v * 0.09, -0.8, 0.8)))
	elif e is InputEventMouseMotion and _drag:
		_moved += e.relative.x; _v = -e.velocity.x / (size.y * 0.86) * _dir(); _pos = clampf(_pos - e.relative.x / (size.y * 0.86) * _dir(), -0.35, items.size() - 0.65); _layout()
func _process(d: float) -> void:
	if not _drag and absf(_pos - index) > 0.001: _pos = lerpf(_pos, index, 1.0 - exp(-14.0 * d)); _layout()
func _notification(w: int) -> void: if w == NOTIFICATION_RESIZED: _layout()
func _layout() -> void:
	for i in items.size():
		var o := i - _pos; var s := size.y * (1.0 - 0.16 * minf(absf(o), 1.5)); var c := items[i]
		c.visible = absf(o) < 2.2; c.size = Vector2(s, s); c.position = Vector2(size.x / 2 + o * _dir() * size.y * 0.86 - s / 2, (size.y - s) / 2); c.z_index = 0; c.modulate.a = 1.0 - 0.42 * minf(absf(o), 1.0)
		if c.has_meta("lock"): c.self_modulate = Color(1, 1, 1, 0.45)
