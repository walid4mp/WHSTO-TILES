class_name Stage
extends Node3D
## Draws the runway and tiles for a Round. Camera and lanes match the approved "Stage" design.

const LANE := 1.12
const HALF := 0.95
const ASPECT := 390.0 / 844.0
const FAR := 62.0
const POOL := 48
const SWIPE := ["f0247c", "ffd0e4"]
const GOLD := ["ff9d00", "fff3a0"]
var speed := 12.0
var wide := false   ## helper: tiles are drawn wider and take touches past their edge
var fever := 0.0
var hue := 0.0      ## each lap has its own light
var _hue := 0.0
var _fever := 0.0
var _flash := 0.0
var _base_hue := 0.0
var hold_on := [false, false, false, false]
var _cam := Camera3D.new()
var _back := MeshInstance3D.new()
var _track := MeshInstance3D.new()
var _tiles: Array[MeshInstance3D] = []
var _of := {}   # note index -> tile
var _free: Array[int] = []
var _fx: Array[CPUParticles3D] = []
var _links: Array[MeshInstance3D] = []  # bars that tie double tiles together
var trick := ""       ## surprise party: what the stage is up to, and how strongly
var strength := 0.0
var _party: Array[CPUParticles3D] = []
var _arrows: Array[MeshInstance3D] = []
var _air: CPUParticles3D
var _beams: Array[MeshInstance3D] = []
var _press := Vector4.ZERO
var _burst := Vector4.ZERO
var _colors: Array = []
var _fi := 0
var _first := 0
var _halves := {}  # note index -> drawn half length

static func col(h: String) -> Vector3: var c := Color(h); return Vector3(c.r, c.g, c.b)

func _ready() -> void:
	add_child(_cam); _cam.position = Vector3(0, 5.7, 6.3); _cam.look_at(Vector3(0, 0, -6.3)); _cam.far = 200
	var skin := Game.equipped("tile"); _colors = [skin.a, skin.b]
	var bm := ShaderMaterial.new(); bm.shader = preload("res://src/shaders/backdrop.gdshader"); bm.render_priority = -10
	bm.set_shader_parameter("tex", load("res://art/%s.webp" % Game.equipped("stage").get("art", "backdrop"))); _base_hue = Game.equipped("stage").hue
	var qm := QuadMesh.new(); var d := 120.0; var s := 2.0 * d * tan(deg_to_rad(31.5)) * 1000.0 / 844.0; qm.size = Vector2(s, s)
	_back.mesh = qm; _back.material_override = bm; _back.position.z = -d; _cam.add_child(_back)
	var tm := ShaderMaterial.new(); tm.shader = preload("res://src/shaders/track.gdshader"); tm.render_priority = -5
	var pm := PlaneMesh.new(); pm.size = Vector2(5.6, FAR + 8.0); pm.center_offset = Vector3(0, 0, -FAR * 0.5 + 4.0)
	_track.mesh = pm; _track.material_override = tm; add_child(_track)
	for i in POOL:
		var m := MeshInstance3D.new(); var mat := ShaderMaterial.new(); mat.shader = preload("res://src/shaders/tile.gdshader")
		m.mesh = ArrayMesh.new(); m.material_override = mat; m.visible = false; m.custom_aabb = AABB(Vector3(-2, -1, -80), Vector3(4, 2, 160)); add_child(m); _tiles.append(m); _free.append(i)
	get_viewport().scaling_3d_scale = 0.7 if Save.data.settings.lite else 1.0; _build_links(); _build_arrows(); _build_air(); _build_fx(); get_viewport().size_changed.connect(_fit); _fit()

func _fit() -> void:
	var r := get_viewport().get_visible_rect().size
	if r.x / r.y <= ASPECT: _cam.keep_aspect = Camera3D.KEEP_WIDTH; _cam.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(31.5)) * ASPECT))
	else: _cam.keep_aspect = Camera3D.KEEP_HEIGHT; _cam.fov = 63.0

func _build_fx() -> void:
	var kind: String = Game.equipped("fx").id
	for i in 8:
		var p := CPUParticles3D.new(); var q := QuadMesh.new(); q.size = Vector2.ONE * (0.2 if kind == "fx_shards" else 0.36)
		var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.vertex_color_use_as_albedo = true; m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.billboard_keep_scale = true; m.no_depth_test = true
		m.albedo_texture = load("res://art/%s.png" % Game.equipped("fx").icon)
		q.material = m; p.mesh = q; p.emitting = false; p.one_shot = true; p.explosiveness = 0.95; p.amount = 14; p.lifetime = 0.55; p.direction = Vector3.UP; p.spread = 70; p.gravity = Vector3(0, -9, 0)
		p.initial_velocity_min = 2.5; p.initial_velocity_max = 6.5; p.angle_max = 360; p.angular_velocity_max = 400; p.angular_velocity_min = -400; p.scale_amount_min = 0.5; p.scale_amount_max = 1.2
		var g := Gradient.new(); g.set_color(0, Color.WHITE); g.set_color(1, Color(Color(_colors[0][1]), 0)); p.color_ramp = g; add_child(p); _fx.append(p)
	for l in 4:
		var b := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(1.5, 6); b.mesh = q; b.position = Vector3((l - 1.5) * LANE, 2.6, 0.1)
		var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; m.albedo_texture = preload("res://art/glow.png"); m.no_depth_test = true
		b.material_override = m; b.visible = false; add_child(b); _beams.append(b)

func _build_links() -> void:
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_color = Color("aef4ff"); m.render_priority = -1; m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var glow := m.duplicate(); glow.albedo_color = Color(0.3, 0.8, 1.0, 0.35); glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; glow.render_priority = -2
	for i in 14:
		var b := MeshInstance3D.new(); var q := PlaneMesh.new(); q.size = Vector2(1, 0.42); b.mesh = q; b.material_override = m; b.visible = false; add_child(b); _links.append(b)
		var g := MeshInstance3D.new(); var gq := PlaneMesh.new(); gq.size = Vector2(1, 1.1); g.mesh = gq; g.material_override = glow; b.add_child(g)

func _build_arrows() -> void:
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_texture = preload("res://art/icons/swipe.png"); m.render_priority = 3; m.cull_mode = BaseMaterial3D.CULL_DISABLED; m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	for i in 10: var a := MeshInstance3D.new(); var q := PlaneMesh.new(); q.size = Vector2(0.82, 1.1); a.mesh = q; a.material_override = m; a.visible = false; add_child(a); _arrows.append(a)
func _draw_arrows(r: Round, now: float) -> void:
	var n := 0
	for i in _of:
		if r.swipe[i] == 0 or r.state[i] == Round.DONE or n >= _arrows.size() or _veil(z_of(r, i, now)) < 0.3: continue
		var a := _arrows[n]; n += 1; a.position = Vector3(_tiles[_of[i]].position.x + r.swipe[i] * 0.09 * sin(now * 10.0), 0.24, _tiles[_of[i]].position.z); a.scale.x = r.swipe[i]; a.visible = true
	for k in range(n, _arrows.size()): _arrows[k].visible = false
## Where a tile is drawn across the runway. The wave trick calms down well before the line.
func x_of(l: int, z: float, now: float) -> float:
	var x := (l - 1.5) * LANE
	return x + sin(z * 0.22 + now * 3.0) * 1.3 * strength * smoothstep(-13.0, -24.0, z) if trick == "wave" else x
func _veil(z: float) -> float:
	if trick == "ghost": return 1.0 - 0.84 * strength * smoothstep(-19.0, -11.0, z)
	return 1.0 - strength * smoothstep(-20.0, -29.0, z) if trick == "fog" else 1.0

## Fireworks on both sides, for every hundred tiles in a row.
func celebrate() -> void:
	if Save.data.settings.lite: return
	if _party.is_empty():
		for s in [-1, 1]:
			var p := CPUParticles3D.new(); var q := QuadMesh.new(); q.size = Vector2.ONE * 0.42; var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; m.vertex_color_use_as_albedo = true; m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED; m.albedo_texture = preload("res://art/dot.png"); q.material = m; p.mesh = q
			p.one_shot = true; p.emitting = false; p.explosiveness = 0.96; p.amount = 70; p.lifetime = 1.5; p.spread = 180; p.gravity = Vector3(0, -5, 0); p.initial_velocity_min = 5.0; p.initial_velocity_max = 11.0; p.damping_min = 3.0; p.damping_max = 5.0; p.scale_amount_min = 0.4; p.position = Vector3(s * 4.2, 6.5, -15)
			var g := Gradient.new(); g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT; g.offsets = PackedFloat32Array([0, 0.25, 0.5, 0.75]); g.colors = PackedColorArray([Color("ffd23c"), Color("ff5c93"), Color("5ae0ff"), Color("b98aff")]); p.color_initial_ramp = g
			var f := Gradient.new(); f.set_color(1, Color(1, 1, 1, 0)); p.color_ramp = f; add_child(p); _party.append(p)
	for p in _party: p.restart()
	_flash = 1.0

func flick(l: int, dir: int) -> void: _burst[clampi(l + dir, 0, 3)] = 0.8

func _draw_links(r: Round, now: float) -> void:
	var n := 0
	for i in _of:
		var o := r.pair[i]
		if o < i or n >= _links.size() or r.state[i] != Round.WAITING or r.state[o] != Round.WAITING: continue
		var z := z_of(r, i, now); var a := x_of(r.lane[i], z, now); var b := x_of(r.lane[o], z, now)
		if _veil(z) < 0.3: continue
		var l := _links[n]; n += 1
		l.position = Vector3((a + b) / 2.0, 0.1, z_of(r, i, now)); l.scale.x = absf(a - b); l.visible = true
	for k in range(n, _links.size()): _links[k].visible = false

func flash_pair(a: int, b: int) -> void: _burst[a] = 1.25; _burst[b] = 1.25

## Weather of the painted stages: [colour, size, count, seconds, fall speed, sideways, stretch]
const AIR := {"rain": ["9fd8ff", 0.05, 90, 0.9, -34.0, -3.0, 14.0], "snow": ["ffffff", 0.16, 70, 6.0, -3.6, 1.2, 1.0], "bubbles": ["bff6ff", 0.2, 34, 6.0, 3.4, 0.5, 1.0], "embers": ["ffa03c", 0.13, 60, 4.0, 5.5, 1.6, 1.0],
	"petals": ["ff9ed0", 0.2, 34, 6.5, -3.0, 2.6, 1.0], "fireflies": ["eaff8a", 0.17, 36, 5.0, 0.8, 1.4, 1.0], "glitter": ["ffe08a", 0.14, 50, 5.0, -4.0, 1.2, 1.0], "sparks": ["6ff5ff", 0.1, 60, 3.0, 7.0, 0.0, 5.0], "lanterns": ["ffc35a", 0.18, 26, 7.0, 2.4, 0.7, 1.0]}
func _build_air() -> void:
	var kind: String = Game.equipped("stage").get("air", "")
	if kind == "" or Save.data.settings.lite: return
	var a: Array = AIR[kind]; var p := CPUParticles3D.new(); var q := QuadMesh.new(); q.size = Vector2(a[1], a[1] * a[6]); _air = p
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.vertex_color_use_as_albedo = true; m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED; m.render_priority = -6; m.no_depth_test = true
	if a[6] == 1.0: m.albedo_texture = preload("res://art/dot.png")
	var g := Gradient.new(); g.offsets = PackedFloat32Array([0, 0.15, 0.8, 1]); var c := Color(a[0]); g.colors = PackedColorArray([Color(c, 0), Color(c, 0.75), Color(c, 0.75), Color(c, 0)])
	q.material = m; p.mesh = q; p.amount = a[2]; p.lifetime = a[3]; p.preprocess = a[3]; p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; p.emission_box_extents = Vector3(9, 9, 4); p.position = Vector3(0, 4 - signf(a[4]) * 4, -22); p.gravity = Vector3.ZERO
	p.direction = Vector3(a[5], a[4], 0).normalized(); p.spread = 8 if a[6] > 1.0 else 24; p.initial_velocity_min = absf(a[4]) * 0.7; p.initial_velocity_max = absf(a[4]) * 1.3; p.scale_amount_min = 0.5; p.scale_amount_max = 1.3; p.color_ramp = g; _cam.add_child(p)

func lane_at(screen: Vector2) -> int: return clampi(floori(lane_pos(screen)), 0, 3)
## The neighbour lane when the finger is close to it, else -1.
func lane_near(screen: Vector2) -> int:
	var x := lane_pos(screen); var f := x - floorf(x); var l := lane_at(screen) + (-1 if f < 0.35 else 1 if f > 0.65 else 9)
	return l if l >= 0 and l < 4 else -1
func flash() -> void: _flash = 1.0
func lane_pos(screen: Vector2) -> float:
	## Reads the lane where the finger is on the runway; below the hit line it follows the line itself.
	var o := _cam.project_ray_origin(screen); var d := _cam.project_ray_normal(screen); var x := INF
	if d.y < -0.01:
		var p := o - d * (o.y / d.y)
		if p.z < 0.0 and p.z > -16.0: x = p.x
	if x == INF:
		var a := _cam.unproject_position(Vector3(-2 * LANE, 0, 0)).x; var b := _cam.unproject_position(Vector3(2 * LANE, 0, 0)).x
		x = remap(screen.x, a, b, -2 * LANE, 2 * LANE)
	return x / LANE + 2.0

func press(l: int) -> void: _press[l] = 1.0
func hit(l: int, r: int) -> void:
	_burst[l] = 1.0 if r == Rules.PERFECT else 0.6
	if Save.data.settings.lite: return
	var p := _fx[_fi]; _fi = (_fi + 1) % _fx.size(); p.position = Vector3((l - 1.5) * LANE, 0.3, 0); p.restart()

func render(r: Round, now: float, beat: float, dt: float) -> void:
	for l in 4:
		_press[l] = 1.0 if hold_on[l] else move_toward(_press[l], 0.0, dt * 5.0); _burst[l] = move_toward(_burst[l], 0.0, dt * 3.5)
		_beams[l].visible = _burst[l] > 0.01 or hold_on[l]
		_beams[l].material_override.albedo_color = Color(Color(_colors[l % 2][1]), maxf(_burst[l], 0.5 if hold_on[l] else 0.0) * 0.6)
	var tm: ShaderMaterial = _track.material_override
	tm.set_shader_parameter("press", _press); tm.set_shader_parameter("burst", _burst); tm.set_shader_parameter("scroll", fmod(now * speed, 4.0)); tm.set_shader_parameter("beat", beat); tm.set_shader_parameter("danger", 1.0 if r.failed else 0.0)
	_fever = move_toward(_fever, fever, dt * 1.5); _hue = move_toward(_hue, hue, dt * 0.15); _flash = move_toward(_flash, 0.0, dt * 2.5); tm.set_shader_parameter("fever", _fever); tm.set_shader_parameter("hue", _hue)
	var bm: ShaderMaterial = _back.material_override; bm.set_shader_parameter("beat", beat); bm.set_shader_parameter("hue", _base_hue + _hue); bm.set_shader_parameter("fever", _fever); bm.set_shader_parameter("flash", _flash)
	_cam.position.y = 5.7 - beat * 0.07 * _fever; _cam.rotation.z = sin(now * 1.7) * 0.075 * strength if trick == "tilt" else 0.0
	if trick == "disco": var spin := fposmod(now * 0.35, 1.0) * 1.0; tm.set_shader_parameter("hue", _hue + spin); bm.set_shader_parameter("hue", _base_hue + _hue + spin); tm.set_shader_parameter("fever", maxf(_fever, strength)); bm.set_shader_parameter("flash", maxf(_flash, beat * 0.45 * strength))
	if _air: _air.speed_scale = 0.0 if dt == 0.0 else 1.0 + _fever * 0.8
	for i in _of.keys():
		if r.state[i] == Round.DONE and (r.results[i] != Rules.MISS or z_of(r, i, now) > 6.0): _drop(i)
	while _first < r.size() and (r.state[_first] == Round.DONE and not _of.has(_first)) and r.t[_first] < now: _first += 1
	var i := _first
	while i < r.size() and (r.t[i] - now) * speed < FAR:
		if r.state[i] != Round.DONE or _of.has(i): _place(r, i, now)
		i += 1
	_draw_links(r, now); _draw_arrows(r, now)

## Clears the runway for a new lap or a step back in the song.
func reset() -> void:
	for i in _of.keys(): _drop(i)
	_first = 0; hold_on = [false, false, false, false]

func z_of(r: Round, i: int, now: float) -> float: return (now - r.t[i]) * speed

func _place(r: Round, i: int, now: float) -> void:
	if not _of.has(i):
		if _free.is_empty(): return
		_of[i] = _free.pop_back()
		var c: Array = GOLD if r.gold[i] else SWIPE if r.swipe[i] else _colors[(r.lane[i] + int(r.hold[i] > 0)) % 2]; var mt: ShaderMaterial = _tiles[_of[i]].material_override
		mt.set_shader_parameter("deep", col(c[0])); mt.set_shader_parameter("light", col(c[1])); mt.set_shader_parameter("fade", 1.0)
	var m := _tiles[_of[i]]; var z := z_of(r, i, now); var half: float = HALF + r.hold[i] * speed * 0.5
	var mat: ShaderMaterial = m.material_override
	if r.state[i] == Round.HOLDING:  # the played part has gone: keep the front edge on the line
		half = maxf(HALF * 0.6, HALF + ((r.t[i] + r.hold[i] - now) * speed) * 0.5); _shape(m, half); z = 0.0
		mat.set_shader_parameter("lit", 0.6)
	elif r.state[i] == Round.ARMED: z = 0.0; mat.set_shader_parameter("lit", 0.7)
	else:
		if absf(_halves.get(i, 0.0) - half) > 0.004: _shape(m, half); _halves[i] = half  # also follows speed changes
		mat.set_shader_parameter("lit", 0.9 if r.results[i] == Rules.MISS else 0.28 + 0.2 * sin(now * 9.0) if r.gold[i] else 0.0)
	if r.results[i] == Rules.MISS: mat.set_shader_parameter("fade", 1.0)
	else: mat.set_shader_parameter("fade", smoothstep(FAR, FAR - 10.0, -z) * (_veil(z) if r.state[i] == Round.WAITING else 1.0))
	m.position = Vector3(x_of(r.lane[i], z, now), 0.0, z + HALF - half); m.scale.x = 1.1 if wide else 1.0; m.visible = true

func _drop(i: int) -> void:
	_tiles[_of[i]].visible = false; _free.append(_of[i]); _of.erase(i); _halves.erase(i)

func _shape(m: MeshInstance3D, half: float) -> void:
	m.material_override.set_shader_parameter("half_size", Vector2(0.5, half))
	var v := PackedVector3Array(); var uv := PackedVector2Array(); var c := PackedColorArray(); var ix := PackedInt32Array()
	for k in 5:
		var g := 0.4 if k == 0 else 0.0; var y: float = [0.01, 0.03, 0.09, 0.15, 0.21][k]; var n := v.size()
		for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var p := Vector2(s.x * (0.5 + g), s.y * (half + g)); v.append(Vector3(p.x, y, p.y)); uv.append(p); c.append(Color([0.0, 0.5, 0.5, 0.5, 1.0][k], 0, 0))
		ix.append_array([n, n + 1, n + 2, n, n + 2, n + 3])
	var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_TEX_UV2] = uv; a[Mesh.ARRAY_COLOR] = c; a[Mesh.ARRAY_INDEX] = ix
	var am: ArrayMesh = m.mesh; am.clear_surfaces(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
