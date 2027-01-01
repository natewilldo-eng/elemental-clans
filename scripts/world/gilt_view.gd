class_name GiltView
extends Node3D
## S27-3: Madam Gilt's place in Sandhallow (GiltSync), besides the machine itself (BorerBody, drawn by CombatView): her camp with the gong, the old columns in the Sink,
## which one can stand on and hook onto, where the machine will charge, the sliding sand, what she says, how she leaves; and right click. Only looks, but for what stops one.

const HEARD := 120.0
const PLUM := BorerBody.PLUM
const GOLD := BorerBody.GOLD
const SAND := SandBody.SAND

var sync: GiltSync
var me: Callable
var swing: Callable
## 1 by day, 0 by night.
var daylight: Callable

var _camp: Node3D
var _gong: Node3D
var _gong_t := 99.0
var _smoke: CPUParticles3D
var _shafts: Array[Node3D] = []
var _solid: Array[StaticBody3D] = []
var _rose: Array[float] = []
var _falls: Array[float] = []
var _falls_to: Array[Vector3] = []
var _path: MeshInstance3D
var _path_mesh := ImmediateMesh.new()
var _path_mat := StandardMaterial3D.new()
var _swirl: MeshInstance3D
var _swirl_mat: ShaderMaterial
var _slid := 0.0
var _strong := 0.0
var _rumble := AudioStreamPlayer.new()
var _leaves: Node3D
var _leaves_t := 0.0
var _leaves_way := Vector3.FORWARD
var _last_seen := Vector3.INF
var _time := 0.0
var _layer := CanvasLayer.new()
var _hers := Label.new()
var _hers_left := 0.0
var _hint := Label.new()


func setup(p_sync: GiltSync) -> void:
	sync = p_sync
	if not Sandhallow.exists():
		set_process(false)
		set_process_input(false)
		return
	_layer.layer = 4
	add_child(_layer)
	for l: Label in [_hers, _hint]:
		HeartView._words_look(l)
		l.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_layer.add_child(l)
		l.visible = false
	_hers.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_hers.offset_top = 215
	_hers.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hers.custom_minimum_size.x = 640
	_hers.offset_left = -320
	_hers.offset_right = 320
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hint.offset_top = 105
	_hint.add_theme_font_size_override("font_size", 18)
	_rumble.stream = WindSound.make_stream()
	_rumble.pitch_scale = 0.36
	_rumble.volume_db = -60.0
	add_child(_rumble)
	_build_camp()
	_build_columns()
	_build_ground()
	sync.told.connect(_says)
	sync.column_changed.connect(_on_column)


# --- What it is made of --------------------------------------------------------------------------

static func _s(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO, kind := SoftShape.BALL, top := 1.0, bottom := 1.0) -> Dictionary:
	return SoftShape.shape(size, at, color, turn, kind, top, bottom)


static func _box(size: Vector3, at: Vector3) -> StaticBody3D:
	var stop := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	c.shape = box
	stop.add_child(c)
	stop.position = at
	return stop


func _build_camp() -> void:
	_camp = Node3D.new()
	_camp.position = GiltSync.gong(sync.world_seed)
	var way := Sandhallow.face(sync.world_seed)
	_camp.rotation.y = atan2(way.x, way.y)  # (+Z leads away from the bowl)
	add_child(_camp)
	var lie := func(x: float, z: float) -> float:  # (how high the sand lies there)
		var p := _camp.to_global(Vector3(x, 0, z)) if _camp.is_inside_tree() else _camp.transform * Vector3(x, 0, z)
		return Sandhallow._high(sync.world_seed, Vector2i(floori(p.x), floori(p.z))) + 1.0 - _camp.position.y
	# the gong in its frame
	var frame: Array = [_s(Vector3(0.22, 3.0, 0.22), Vector3(-1.25, 1.5, 0), BorerBody.WOOD, Vector3.ZERO, SoftShape.BLOCK), _s(Vector3(0.22, 3.0, 0.22), Vector3(1.25, 1.5, 0), BorerBody.WOOD, Vector3.ZERO, SoftShape.BLOCK), _s(Vector3(3.2, 0.24, 0.3), Vector3(0, 3.02, 0), BorerBody.WOOD.darkened(0.1), Vector3.ZERO, SoftShape.BLOCK),
		_s(Vector3(0.34, 0.34, 0.34), Vector3(-1.6, 3.06, 0), GOLD), _s(Vector3(0.34, 0.34, 0.34), Vector3(1.6, 3.06, 0), GOLD), _s(Vector3(0.9, 0.18, 0.9), Vector3(-1.25, 0.08, 0), BorerBody.WOOD.darkened(0.2), Vector3.ZERO, SoftShape.BLOCK), _s(Vector3(0.9, 0.18, 0.9), Vector3(1.25, 0.08, 0), BorerBody.WOOD.darkened(0.2), Vector3.ZERO, SoftShape.BLOCK)]
	_camp.add_child(BorerBody._cloth(frame))
	_gong = Node3D.new()
	_gong.position = Vector3(0, 2.9, 0)
	_camp.add_child(_gong)
	_gong.add_child(BorerBody._metal([_s(Vector3(1.9, 1.9, 0.16), Vector3(0, -1.25, 0), GOLD.darkened(0.12)), _s(Vector3(1.35, 1.35, 0.22), Vector3(0, -1.25, 0), GOLD), _s(Vector3(0.5, 0.5, 0.34), Vector3(0, -1.25, 0), GOLD.lightened(0.25)),
		_s(Vector3(0.05, 0.5, 0.05), Vector3(-0.55, -0.25, 0), BorerBody.DARK_IRON, Vector3(0, 0, 0.2), SoftShape.PILL), _s(Vector3(0.05, 0.5, 0.05), Vector3(0.55, -0.25, 0), BorerBody.DARK_IRON, Vector3(0, 0, -0.2), SoftShape.PILL)]))
	# her tent, striped
	var tent := Node3D.new()
	tent.position = Vector3(-6.2, lie.call(-6.2, 1.5), 1.5)
	tent.rotation.y = 0.5
	_camp.add_child(tent)
	var roof := SurfaceTool.new()
	roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES := 16
	for k in SIDES:
		var a := TAU * k / SIDES
		var b := TAU * (k + 1) / SIDES
		var c := PLUM if k % 2 == 0 else Color("#f0dfb8")
		var edge := func(x: float, r: float, y: float) -> Vector3: return Vector3(cos(x) * r, y, sin(x) * r)
		var quads: Array = [[0.02, 4.6, 1.5, 3.1], [1.5, 3.1, 2.75, 2.35], [2.75, 2.35, 2.55, 2.05], [2.55, 2.05, 2.5, 0.0]]
		for q: Array in quads:
			if k in [3, 4] and q[3] == 0.0:  # (the way in)
				continue
			roof.set_color(c if q[3] != 2.05 else GOLD)
			for v: Vector3 in [edge.call(a, q[0], q[1]), edge.call(b, q[0], q[1]), edge.call(a, q[2], q[3]), edge.call(b, q[0], q[1]), edge.call(b, q[2], q[3]), edge.call(a, q[2], q[3])]:
				roof.add_vertex(v)
	roof.generate_normals()
	var canvas := MeshInstance3D.new()
	canvas.mesh = roof.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.95
	canvas.material_override = mat
	tent.add_child(canvas)
	tent.add_child(BorerBody._cloth([_s(Vector3(0.12, 5.6, 0.12), Vector3(0, 2.8, 0), BorerBody.WOOD, Vector3.ZERO, SoftShape.PILL), _s(Vector3(0.24, 0.24, 0.24), Vector3(0, 5.6, 0), GOLD), _s(Vector3(1.0, 0.5, 0.05), Vector3(0.55, 5.3, 0), PLUM, Vector3(0, 0, -0.1), SoftShape.BLOCK, 1.0, 1.0)]))
	tent.add_child(_box(Vector3(3.6, 2.6, 3.6), Vector3(0, 1.3, 0)))
	# what she has dug up so far
	var loot: Array = []
	for c: Array in [[5.0, 0.4, 0.2], [6.3, 1.4, 1.1], [5.4, 2.4, -0.4], [5.5, 1.3, 0.3]]:
		var y: float = lie.call(c[0], c[1]) + (0.95 if c == [5.5, 1.3, 0.3] else 0.0)
		loot.append(_s(Vector3(1.1, 0.95, 0.95), Vector3(c[0], y + 0.47, c[1]), BorerBody.WOOD, Vector3(0, c[2], 0), SoftShape.BLOCK))
		loot.append(_s(Vector3(1.16, 0.13, 1.0), Vector3(c[0], y + 0.47, c[1]), BorerBody.DARK_IRON, Vector3(0, c[2], 0), SoftShape.BLOCK))
	_camp.add_child(BorerBody._cloth(loot))
	_camp.add_child(_box(Vector3(2.8, 2.0, 2.8), Vector3(5.6, lie.call(5.6, 1.4) + 0.9, 1.4)))
	var gold: Array = [_s(Vector3(2.2, 0.8, 1.9), Vector3(3.9, lie.call(3.9, 3.2), 3.2), GOLD.darkened(0.1))]
	for k in 34:
		var a := k * 2.4
		var r := 0.18 * sqrt(k)
		gold.append(_s(Vector3(0.26, 0.09, 0.26), Vector3(3.9 + cos(a) * r, lie.call(3.9, 3.2) + 0.42 - r * 0.28, 3.2 + sin(a) * r), GOLD.lightened(0.07 * (k % 4)), Vector3(sin(a * 3.0) * 0.7, a, cos(a * 2.0) * 0.7), SoftShape.DISC))
	_camp.add_child(BorerBody._metal(gold))
	for k in 3:
		var c := BorerBody.candlestick()
		c.position = Vector3(3.5 + 0.45 * k, lie.call(3.9, 3.2) + 0.3, 2.7 + 0.3 * (k % 2))
		c.rotation = Vector3(0.2 * k, k, 0.25)
		_camp.add_child(c)
	# her fire, whose smoke is seen from far off
	var fire_at := Vector3(-2.6, lie.call(-2.6, 4.0), 4.0)
	_camp.add_child(BorerBody._cloth([_s(Vector3(0.2, 0.2, 1.1), fire_at + Vector3(0, 0.12, 0), BorerBody.WOOD.darkened(0.4), Vector3(0.1, 0.5, 0), SoftShape.PILL), _s(Vector3(0.2, 0.2, 1.1), fire_at + Vector3(0, 0.2, 0), BorerBody.WOOD.darkened(0.3), Vector3(0.1, 2.0, 0), SoftShape.PILL)]))
	var glow := DeepPlacesView._omni(BorerBody.FIRE, 11.0, 1.6)
	glow.position = fire_at + Vector3(0, 0.9, 0)
	_camp.add_child(glow)
	var flame := MeshInstance3D.new()
	flame.mesh = SoftShape.mesh([_s(Vector3(0.55, 1.0, 0.55), Vector3(0, 0.55, 0), Color.WHITE, Vector3.ZERO, SoftShape.BALL, 0.1, 1.0)])
	flame.material_override = DuneView._bright(BorerBody.FIRE, 2.2)
	flame.position = fire_at
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_camp.add_child(flame)
	_smoke = BorerBody._puffs(Color(0.42, 0.3, 0.38, 0.42), 60, 3.4)
	_smoke.lifetime = 9.0
	_smoke.initial_velocity_min = 2.6
	_smoke.initial_velocity_max = 3.6
	_smoke.spread = 6.0
	_smoke.gravity = Vector3(0.12, 0.1, 0)
	_smoke.position = fire_at + Vector3(0, 1.0, 0)
	_camp.add_child(_smoke)


## The columns: old, of pale stone with bands of sunken gold, on a broad foot.
func _build_columns() -> void:
	var stone := DuneView.STONE
	for i in sync.spots.size():
		var foot := Borer.FOOT
		var n := Node3D.new()
		n.position = sync.spots[i]
		n.visible = false
		add_child(n)
		n.add_child(BorerBody._cloth([_s(foot, Vector3(0, -foot.y / 2.0, 0), DuneView.SHADE, Vector3.ZERO, SoftShape.BLOCK), _s(Vector3(foot.x - 0.5, 0.24, foot.z - 0.5), Vector3(0, 0.02, 0), stone, Vector3.ZERO, SoftShape.BLOCK), _s(Vector3(foot.x + 0.1, 0.16, foot.z + 0.1), Vector3(0, -0.5, 0), GOLD.darkened(0.25), Vector3.ZERO, SoftShape.BLOCK)]))
		var shaft := Node3D.new()
		shaft.name = "Shaft"
		n.add_child(shaft)
		var tall := Borer.TALL
		var parts: Array = [_s(Vector3(1.4, tall, 1.4), Vector3(0, tall / 2.0, 0), stone, Vector3(0, 0.1 * i, 0), SoftShape.DISC, 0.9, 1.04), _s(Vector3(1.9, 0.5, 1.9), Vector3(0, tall - 0.3, 0), stone.lightened(0.06), Vector3.ZERO, SoftShape.BLOCK), _s(Vector3(1.8, 0.4, 1.8), Vector3(0, 0.3, 0), DuneView.SHADE, Vector3.ZERO, SoftShape.DISC)]
		for y: float in [1.5, 3.9, 6.3]:
			parts.append(_s(Vector3(1.5, 0.2, 1.5), Vector3(0, y, 0), GOLD.darkened(0.12), Vector3.ZERO, SoftShape.DISC))
		for k in 8:  # (flutes)
			var a := TAU * k / 8.0
			parts.append(_s(Vector3(0.24, tall - 1.6, 0.24), Vector3(cos(a) * 0.6, tall / 2.0, sin(a) * 0.6), stone.darkened(0.07), Vector3.ZERO, SoftShape.PILL))
		shaft.add_child(BorerBody._cloth(parts))
		_shafts.append(n)
		var stop := _box(foot, sync.spots[i] - Vector3(0, foot.y / 2.0, 0))
		var c := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.4, tall, 1.4)
		c.shape = box
		c.position.y = foot.y / 2.0 + tall / 2.0
		stop.add_child(c)
		for s in stop.get_children():
			(s as CollisionShape3D).disabled = true
		add_child(stop)
		_solid.append(stop)
		_rose.append(0.0)
		_falls.append(-1.0)
		_falls_to.append(Vector3.FORWARD)


func _build_ground() -> void:
	_path = MeshInstance3D.new()
	_path.mesh = _path_mesh
	_path_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_path_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_path_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_path.material_override = _path_mat
	_path.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_path.visible = false
	add_child(_path)
	# the sliding sand lies just over the steps of the bowl
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ROUND := 64
	const OUT := 18
	var mid := Borer.middle(sync.world_seed)
	for k in OUT:
		for i in ROUND:
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1)]:
				var a := TAU * (i + c.x) / ROUND
				var v := float(k + c.y) / OUT
				st.set_uv(Vector2(float(i + c.x) / ROUND, v))
				st.add_vertex(Vector3(cos(a) * v * Borer.DRAWS, _bowl(v * Borer.DRAWS) + 0.62, sin(a) * v * Borer.DRAWS))
	_swirl = MeshInstance3D.new()
	_swirl.mesh = st.commit()
	_swirl.position = Vector3(mid.x, 0, mid.z)
	_swirl_mat = ShaderMaterial.new()
	_swirl_mat.shader = preload("res://scripts/world/sand_swirl.gdshader")
	_swirl.material_override = _swirl_mat
	_swirl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_swirl.visible = false
	add_child(_swirl)


## How high the sand of the bowl lies `far` from its middle.
static func _bowl(far: float) -> float:
	return Sandhallow.SINK_LOW + (Sandhallow.SINK_RIM - Sandhallow.SINK_LOW) * pow(clampf(far / Sandhallow.SINK_WIDE, 0.0, 1.0), 1.6) + 0.5


# --- What moves -----------------------------------------------------------------------------------

## Who draws the machine in the fight. Optional.
var fights: CombatView


func _process(delta: float) -> void:
	_time += delta
	_hers_left -= delta
	_hers.visible = _hers_left > 0.0
	_hers.modulate.a = clampf(_hers_left * 2.0, 0.0, 1.0)
	_gong_t += delta
	_gong.rotation.x = 0.5 * exp(-_gong_t * 0.9) * sin(_gong_t * 7.0)
	var p: PlayerController = me.call() if me.is_valid() else null
	var near := p != null and Sandhallow.near(sync.world_seed, p.global_position)
	_camp.visible = near
	if near and fights != null and fights.spare == null and sync.dunes != null and sync.dunes.ready_now and not sync.beaten and not sync.is_on():
		fights.spare = BorerBody.new()
		fights.spare.build(Borer.KIND)
	_smoke.emitting = near
	_show_columns(delta)
	_show_ground(delta, p)
	_go_away(delta)
	var what := aimed()
	_hint.visible = what != ""
	if what != "":
		_hint.text = Strings.t("gilt.hint.%s" % what)


func _machine() -> Dictionary:
	if sync.is_on():
		for s: Dictionary in sync.combat.shown.values():
			if s.kind == Borer.KIND:
				return s
	return {}


func _show_columns(delta: float) -> void:
	for i in _shafts.size():
		var up := i < sync.up.size() and sync.up[i]
		_rose[i] = move_toward(_rose[i], 1.0 if up else 0.0, delta * (0.7 if up else 0.45 if _falls[i] < 0.0 else 0.0))
		var n := _shafts[i]
		var shaft := n.get_node("Shaft") as Node3D
		if _falls[i] >= 0.0:  # (it topples, lies there, and goes under)
			_falls[i] += delta
			var t := _falls[i]
			var lean := PI / 2.0 * clampf(t * t / 0.45, 0.0, 1.0)
			shaft.basis = Basis(_falls_to[i].cross(Vector3.UP).normalized() * -1.0, lean)
			n.position.y = sync.spots[i].y - maxf(t - 5.0, 0.0) * 1.4
			if t > 7.5:
				_falls[i] = -1.0
				_rose[i] = 0.0
				shaft.basis = Basis.IDENTITY
		else:
			n.position.y = sync.spots[i].y - (1.0 - smoothstep(0.0, 1.0, _rose[i])) * (Borer.TALL + 1.5)
		n.visible = _rose[i] > 0.01 or _falls[i] >= 0.0
		var solid := up and _rose[i] > 0.9
		for c in _solid[i].get_children():
			if c is CollisionShape3D and (c as CollisionShape3D).disabled == solid:
				(c as CollisionShape3D).disabled = not solid


func _on_column(i: int, up: bool) -> void:
	if i < 0 or i >= _shafts.size():
		return
	var at := sync.spots[i]
	if up:
		_falls[i] = -1.0
		(_shafts[i].get_node("Shaft") as Node3D).basis = Basis.IDENTITY
		BlockEffects.burst(self, at, SAND, 40, 5.0, 0.16, 0.8)
		return
	var m := _machine()
	if m.is_empty():  # (the fight is over: it sinks)
		return
	var way := CrystalFight._flat((m.pos as Vector3) - at)
	_falls_to[i] = way.normalized() if way.length() > 0.1 else Vector3.FORWARD
	_falls[i] = 0.0
	BlockEffects.burst(self, at + Vector3(0, 1, 0), DuneView.STONE, 60, 8.0, 0.25, 0.9)


func _show_ground(delta: float, p: PlayerController) -> void:
	var m := _machine()
	if not m.is_empty():
		_last_seen = m.pos
	var wave := int(sync.combat.waves.get("wave", 0)) if sync.is_on() else -1
	# where it will charge: a broad red band over the sand
	var charging: bool = wave == 0 and not m.is_empty() and m.act == "aim"
	_path.visible = charging
	_path_mesh.clear_surfaces()
	if charging:
		var aim := clampf(float(m.t) / CrystalFight.num(Borer.KIND, "aim"), 0.0, 1.0)
		_path_mat.albedo_color = Color(1.0, 0.33, 0.12, 0.14 + 0.3 * aim + (0.15 * sin(_time * 34.0) if aim > CrystalFight.LOCKED else 0.0))
		var way := Vector3(sin(m.yaw), 0, cos(m.yaw))
		var side := way.cross(Vector3.UP) * Borer.CHARGE_WIDE * 0.9
		var mid := Borer.middle(sync.world_seed)
		_path_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for k in 24:
			for s: float in [-1.0, 1.0]:
				var at: Vector3 = m.pos + way * (2.5 + k * 1.75) + side * s
				_path_mesh.surface_add_vertex(Vector3(at.x, _bowl(Vector2(at.x - mid.x, at.z - mid.z).length()) + 1.25, at.z))
		_path_mesh.surface_end()
	# the sliding sand
	var pulls: float = 0.0 if wave != 2 or m.is_empty() else 1.0 if m.act == "surge" else 0.75 if m.act == "swallow" else 0.12
	_strong = move_toward(_strong, pulls, delta * 1.6)
	_swirl.visible = _strong > 0.01
	if _swirl.visible:
		_slid += delta * (0.6 + 4.4 * _strong * _strong)
		_swirl_mat.set_shader_parameter("strength", _strong)
		_swirl_mat.set_shader_parameter("slid", _slid)
		_swirl_mat.set_shader_parameter("light", float(daylight.call()) if daylight.is_valid() else 1.0)
	# how it sounds: low, and louder the nearer it is
	var loud := 0.0
	if p != null and not m.is_empty():
		loud = clampf(1.0 - p.global_position.distance_to(m.pos) / 45.0, 0.0, 1.0) * (0.55 if m.act == "reel" else 1.0) + 0.3 * _strong
	if loud > 0.02 and not _rumble.playing:
		_rumble.play()
	elif loud <= 0.02 and _rumble.playing:
		_rumble.stop()
	_rumble.volume_db = linear_to_db(maxf(loud, 0.001)) + 3.0
	_rumble.pitch_scale = 0.3 + 0.25 * loud + 0.2 * _strong


func _near() -> bool:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam != null and cam.global_position.distance_to(Borer.middle(sync.world_seed)) < HEARD


func _says(what: String) -> void:
	if not _near():
		return
	if what == "come":
		strike()
	_hers.text = Strings.t("gilt.she.%s" % what)
	_hers_left = 6.5
	if what in ["beaten", "peace"]:
		_leave()


## The gong has been struck.
func strike() -> void:
	_gong_t = 0.0
	for k in 3:
		BlockEffects.sound(self, _camp.position + Vector3(0, 1.6, 0), StoneSong.ring(k), 9.0 - 3.0 * k).pitch_scale = 0.32


## In the end she runs, with one candlestick under her arm, off over the dunes.
func _leave() -> void:
	if _leaves != null:
		_leaves.queue_free()
	_leaves = BorerBody.make_her()
	var c := BorerBody.candlestick()
	c.position = Vector3(0.36, 1.0, -0.2)
	c.rotation = Vector3(0.3, 0, 1.2)
	c.scale = Vector3.ONE * 1.25
	_leaves.add_child(c)
	add_child(_leaves)
	var mid := Borer.middle(sync.world_seed)
	var from := _last_seen if _last_seen.is_finite() and _last_seen.distance_to(mid) < 30.0 else GiltSync.gong(sync.world_seed) + Vector3(2, 0, 2)
	var out := CrystalFight._flat(mid - Vector3(Sandhallow.center(sync.world_seed).x, mid.y, Sandhallow.center(sync.world_seed).y)).normalized()
	_leaves.position = Vector3(from.x, _stands(from), from.z)
	_leaves_way = out.rotated(Vector3.UP, 0.25)
	_leaves_t = 0.0


func _stands(at: Vector3) -> float:
	return Sandhallow._high(sync.world_seed, Vector2i(floori(at.x), floori(at.z))) + 1.0


func _go_away(delta: float) -> void:
	if _leaves == null:
		return
	_leaves_t += delta
	var t := _leaves_t - 2.2  # (first she looks about her)
	if t <= 0.0:
		_leaves.rotation.y = atan2(-_leaves_way.x, -_leaves_way.z) + PI + 1.1 * sin(_leaves_t * 4.0)
	else:
		_leaves.rotation.y = lerp_angle(_leaves.rotation.y, atan2(-_leaves_way.x, -_leaves_way.z), 1.0 - exp(-delta * 9.0))
		_leaves.position += _leaves_way * 6.4 * delta
		_leaves.position.y = lerpf(_leaves.position.y, _stands(_leaves.position) + 0.16 * absf(sin(t * 12.0)), 1.0 - exp(-delta * 12.0))
		_leaves.rotation.x = -0.16
		_leaves.rotation.z = 0.09 * sin(t * 12.0)
		if int(t * 6.0) != int((t - delta) * 6.0):
			BlockEffects.burst(self, _leaves.position, SAND, 8, 2.4, 0.09, 0.6)
	if _leaves_t > 11.0:
		_leaves.queue_free()
		_leaves = null


# --- The mouse ------------------------------------------------------------------------------------

## What a right click on the gong would do for the player here, who looks at it: "call", "again", or "".
func aimed() -> String:
	var what := sync.use_now()
	var p: PlayerController = me.call() if me.is_valid() and what != "" else null
	if p == null or p.riding or p.hook != Vector3.ZERO:
		return ""
	var at := GiltSync.gong(sync.world_seed)
	var to := at + Vector3(0, 1.6, 0) - p.head.global_position
	return what if at.distance_to(p.global_position) < GiltSync.REACH and to.normalized().dot(-p.head.global_basis.z) > 0.7 else ""


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED) or aimed() == "":
		return
	sync.request_use()
	strike()
	if swing.is_valid():
		swing.call()
	get_viewport().set_input_as_handled()
