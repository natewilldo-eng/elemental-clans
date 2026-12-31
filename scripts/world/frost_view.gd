class_name FrostView
extends Node3D
## S25-2: what there is to do on Hoarfell as you see and hear it (FrostSync): the gear in its ice and the torches that melt it, the bells of ice, the
## winches with their canvas and the boulders beside them, the gusts, cracking ice, the pieces at the beacon, and heaps of snow that are only that; and
## right click. The boulders and the winches stop whoever is moved on this peer: its own player.

const DRAWN := 170.0
const WOOD := Color("#6b4a2f")
const IRON := Color("#5c626c")
const CANVAS := Color("#c9b48c")
const FIRE := Color(1.0, 0.62, 0.26)
const BELL_ICE := Color(0.62, 0.88, 1.0)
const TUNE: Array[int] = [0, 1, 2, 3, 4]
const HEAPS := 26  # on each step

var sync: FrostSync
var me: Callable
var bodies: Callable
var swing: Callable
var daylight: Callable

var _lumps: Array[Node3D] = []
var _bells: Array[Node3D] = []
var _bell_mats: Array[StandardMaterial3D] = []
var _swings: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var _drums: Array[Node3D] = []
var _canvas: Array[MeshInstance3D] = []
var _torches: Dictionary = {}  # peer -> Node3D
var _pieces: Array[Node3D] = []
var _streaks: CPUParticles3D
var _howl := AudioStreamPlayer.new()
var _time := 0.0
var _creaks := 0.0
var _layer := CanvasLayer.new()
var _hint := Label.new()


func setup(p_sync: FrostSync) -> void:
	sync = p_sync
	if not Hoarfell.exists():
		set_process(false)
		set_process_input(false)
		return
	_layer.layer = 4
	add_child(_layer)
	HeartView._words_look(_hint)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_layer.add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hint.offset_top = 105
	_hint.add_theme_font_size_override("font_size", 18)
	_hint.visible = false
	_howl.stream = WindSound.make_stream()
	_howl.volume_db = -60.0
	_howl.pitch_scale = 1.35
	add_child(_howl)
	_build_bundles()
	_build_bells()
	_build_winches()
	_build_pieces()
	_build_heaps()
	_build_streaks()
	sync.noted.connect(_on_note)
	sync.won_trial.connect(_on_won)
	sync.cracking.connect(_on_cracking)


# --- What it is made of ---------------------------------------------------------------------------------

static func _s(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO, kind := SoftShape.BALL, top := 1.0, bottom := 1.0) -> Dictionary:
	return SoftShape.shape(size, at, color, turn, kind, top, bottom)


static func _part(shapes: Array, metal := 0.0, rough := 0.8) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = SoftShape.mesh(shapes)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.metallic = metal
	mat.roughness = rough
	out.material_override = mat
	return out


static func _clear_ice(alpha: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(BELL_ICE, alpha)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.08
	mat.metallic_specular = 0.9
	mat.emission_enabled = true
	mat.emission = Color(0.08, 0.2, 0.3)
	return mat


func _stops(at: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	c.shape = box
	b.position = at + Vector3(0, size.y / 2.0, 0)
	b.add_child(c)
	add_child(b)


## Beams from `a` to `b`, as one part of a mesh made in the world's own axes round `mid`.
static func _beam(a: Vector3, b: Vector3, thick: float, color: Color) -> Dictionary:
	var way := (b - a).normalized()
	var q := Quaternion(Vector3.UP, way) if way.y > -0.999 else Quaternion(Vector3.RIGHT, PI)
	return _s(Vector3(thick, a.distance_to(b), thick), (a + b) / 2.0, color, Basis(q).get_euler(), SoftShape.PILL)


func _build_bundles() -> void:
	var gear: Array = [
		[_s(Vector3(0.5, 0.22, 1.5), Vector3(0, 0.3, 0), WOOD), _s(Vector3(0.08, 0.12, 1.8), Vector3(0.3, 0.1, 0), IRON), _s(Vector3(0.08, 0.12, 1.8), Vector3(-0.3, 0.1, 0), IRON), _s(Vector3(0.55, 0.45, 0.8), Vector3(0, 0.6, 0.1), CANVAS)],
		[_s(Vector3(0.95, 0.22, 0.95), Vector3(0, 0.55, 0), Color("#b08d57"), Vector3(0.5, 0, 0.2), SoftShape.DISC), _s(Vector3(0.7, 0.24, 0.7), Vector3(0.05, 0.72, -0.05), Color("#9a7946"), Vector3(0.4, 0, 0.1), SoftShape.DISC), _beam(Vector3(-0.5, 0.1, 0.3), Vector3(0.3, 1.5, 0.1), 0.1, WOOD), _s(Vector3(0.7, 0.09, 0.12), Vector3(0.3, 1.45, 0.1), IRON, Vector3(0, 0, 0.3))],
		[_s(Vector3(0.75, 1.0, 0.5), Vector3(0, 0.65, 0), Color("#7d3b2c")), _s(Vector3(0.7, 0.3, 0.45), Vector3(0, 1.1, 0.02), Color("#96503c")), _s(Vector3(1.1, 0.3, 0.3), Vector3(0, 1.38, 0), CANVAS, Vector3.ZERO, SoftShape.PILL)],
		[_s(Vector3(0.9, 0.7, 0.65), Vector3(0, 0.45, 0), WOOD.lightened(0.1), Vector3(0, 0.3, 0), SoftShape.BLOCK), _s(Vector3(0.95, 0.09, 0.7), Vector3(0, 0.62, 0), IRON, Vector3(0, 0.3, 0), SoftShape.BLOCK), _s(Vector3(0.28, 0.4, 0.28), Vector3(0.1, 1.0, 0.05), Color("#c7913d"))]]
	var spots := FrostTrials.bundles(sync.world_seed)
	for i in spots.size():
		var g := _part(gear[i % gear.size()])
		g.position = spots[i]
		g.rotation.y = i * 1.3
		add_child(g)
		var lump := Node3D.new()
		lump.position = spots[i] - Vector3(0, 0.15, 0)
		add_child(lump)
		var ice := MeshInstance3D.new()
		ice.mesh = SoftShape.mesh([_s(Vector3(1.9, 2.0, 2.1), Vector3(0, 0.85, 0), BELL_ICE, Vector3(0, 0.4, 0), SoftShape.BLOCK, 0.7, 1.0), _s(Vector3(0.7, 1.3, 0.7), Vector3(0.85, 0.45, 0.5), BELL_ICE, Vector3(0, 0, -0.25), SoftShape.BLOCK, 0.4, 1.0),
			_s(Vector3(0.6, 1.0, 0.7), Vector3(-0.8, 0.35, -0.6), BELL_ICE, Vector3(0.2, 0, 0.3), SoftShape.BLOCK, 0.4, 1.0)])
		ice.material_override = _clear_ice(0.36)
		lump.add_child(ice)
		_lumps.append(lump)


## A bell of clear ice, its hanger at the origin.
static func bell_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var line := PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.3, -0.06), Vector2(0.46, -0.28), Vector2(0.52, -0.8), Vector2(0.66, -1.15), Vector2(0.86, -1.36), Vector2(0.86, -1.46), Vector2(0.7, -1.42), Vector2(0.44, -0.9), Vector2(0.0, -0.4)])
	for i in line.size() - 1:
		for k in 12:
			var a := TAU * k / 12
			var b := TAU * (k + 1) / 12
			var slope := line[i + 1] - line[i]
			for v: Array in [[i, a], [i + 1, a], [i, b], [i, b], [i + 1, a], [i + 1, b]]:
				var q := line[v[0]]
				st.set_normal(Vector3(-cos(v[1]) * slope.y, slope.x, -sin(v[1]) * slope.y).normalized())
				st.add_vertex(Vector3(cos(v[1]) * q.x, q.y, sin(v[1]) * q.x))
	return st.commit()


func _build_bells() -> void:
	var s := sync.world_seed
	var c := Hoarfell.center(s)
	var mesh := bell_mesh()
	var spots := FrostTrials.bells(s)
	for i in spots.size():
		var at := spots[i]
		var from := at + Vector3(0, 0.75, 0)
		var over := i == spots.size() - 1
		var parts: Array = []
		var out := Vector2(at.x, at.z) - c
		var side := Vector3(-out.y, 0, out.x).normalized()
		if over:  # (on a mast that stands on the needle)
			var foot := Vector3(at.x, FrostTrials._ground(s, at), at.z) + side * 1.4
			var top := at + Vector3(0, 2.0, 0) + side * 1.4
			parts = [_beam(foot, top, 0.22, WOOD), _beam(top, at + Vector3(0, 1.9, 0) - side * 0.2, 0.16, WOOD), _beam(foot.lerp(top, 0.7), at + Vector3(0, 1.9, 0) + side * 0.4, 0.1, WOOD), _beam(at + Vector3(0, 1.9, 0), from, 0.05, IRON)]
		else:  # (on a rope from one side of the crevasse to the other)
			var ends: Array[Vector3] = []
			for sign: float in [-1.0, 1.0]:
				var e := at
				for k in range(3, 14):
					e = at + side * sign * k
					e.y = FrostTrials._ground(s, e)
					if e.y > Hoarfell.LEVELS[1] - 2.5:
						break
				parts.append(_beam(e - Vector3(0, 0.4, 0), e + Vector3(0, 1.7, 0), 0.2, WOOD))
				ends.append(e + Vector3(0, 1.6, 0))
			var low := Vector3(at.x, minf(ends[0].y, ends[1].y) - 0.9, at.z)
			for e in ends:
				var last := e
				for k in range(1, 7):
					var u := k / 6.0
					var p := e.lerp(low, u)
					p.y = lerpf(e.y, low.y, 1.0 - (1.0 - u) * (1.0 - u))
					parts.append(_beam(last, p, 0.06, CANVAS.darkened(0.2)))
					last = p
			parts.append(_beam(low, from, 0.05, CANVAS.darkened(0.2)))
		for p: Dictionary in parts:
			p.at = (p.at as Vector3) - at
		var frame := _part(parts)
		frame.position = at
		add_child(frame)
		var bell := Node3D.new()
		bell.position = from
		add_child(bell)
		var shape := MeshInstance3D.new()
		shape.mesh = mesh
		var mat := _clear_ice(0.72)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		shape.material_override = mat
		bell.add_child(shape)
		var light := DeepPlacesView._omni(BELL_ICE, 7.0, 0.5)
		light.position.y = -0.9
		light.distance_fade_enabled = true
		light.distance_fade_begin = 50.0
		bell.add_child(light)
		_bells.append(bell)
		_bell_mats.append(mat)


func _build_winches() -> void:
	var s := sync.world_seed
	for at in FrostTrials.winches(s):
		var out := FrostTrials._out(s, at)
		var stand := Node3D.new()
		stand.position = at
		stand.rotation.y = atan2(-out.x, -out.z)  # (-Z is away from the mountain, where the wind goes)
		add_child(stand)
		stand.add_child(_part([_beam(Vector3(-0.75, -0.3, 0), Vector3(-0.6, 1.15, 0), 0.2, WOOD), _beam(Vector3(0.75, -0.3, 0), Vector3(0.6, 1.15, 0), 0.2, WOOD), _s(Vector3(1.7, 0.16, 0.7), Vector3(0, 0.06, 0), WOOD.darkened(0.2), Vector3.ZERO, SoftShape.BLOCK),
			_beam(Vector3(-3.1, -0.5, 2.6), Vector3(-3.1, 4.6, 2.6), 0.22, WOOD), _beam(Vector3(3.1, -0.5, 2.6), Vector3(3.1, 4.6, 2.6), 0.22, WOOD), _beam(Vector3(-3.3, 4.5, 2.6), Vector3(3.3, 4.5, 2.6), 0.16, WOOD), _beam(Vector3(0, 0.95, 0), Vector3(0, 4.5, 2.6), 0.04, CANVAS)]))
		var drum := _part([_s(Vector3(0.5, 1.1, 0.5), Vector3.ZERO, CANVAS.darkened(0.25), Vector3(0, 0, PI / 2), SoftShape.PILL), _beam(Vector3(-1.0, 0, 0), Vector3(1.0, 0, 0), 0.09, IRON),
			_beam(Vector3(0.95, 0, -0.55), Vector3(0.95, 0, 0.55), 0.09, IRON), _beam(Vector3(0.95, -0.55, 0), Vector3(0.95, 0.55, 0), 0.09, IRON), _beam(Vector3(-0.95, 0, -0.55), Vector3(-0.95, 0, 0.55), 0.09, IRON), _beam(Vector3(-0.95, -0.55, 0), Vector3(-0.95, 0.55, 0), 0.09, IRON)], 0.1)
		drum.position.y = 0.95
		stand.add_child(drum)
		_drums.append(drum)
		var sheet := MeshInstance3D.new()
		sheet.mesh = _canvas_mesh()
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = 1.0
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		sheet.material_override = mat
		sheet.position = Vector3(0, 0.1, 2.6)
		stand.add_child(sheet)
		_canvas.append(sheet)
		_stops(at, Vector3(1.0, 1.1, 1.0))
	var n := 0
	for at in FrostTrials.boulders(s):
		n += 1
		var rock := _part([_s(Vector3(2.0, 2.3, 1.7), Vector3(0, 0.75, 0), Color("#6f7b8b"), Vector3(0.1, n * 1.1, 0.12), SoftShape.CUSHION, 0.75, 1.0), _s(Vector3(1.2, 1.1, 1.1), Vector3(0.6, 0.25, 0.35), Color("#5f6a7a"), Vector3(0.2, n * 0.7, 0), SoftShape.CUSHION),
			_s(Vector3(1.6, 0.5, 1.4), Vector3(0.02, 1.78, 0), FrostBody.SNOW)])
		rock.position = at - Vector3(0, 0.1, 0)
		add_child(rock)
		_stops(at, Vector3(1.7, 1.9, 1.7))


## Six blocks across and four high, patched, with a belly in it. Its foot is at the origin.
static func _canvas_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 12
	const M := 8
	var p := func(i: int, k: int) -> Vector3:
		var u := float(i) / N
		var v := float(k) / M
		return Vector3((u - 0.5) * 6.1, v * 4.25, -sin(u * PI) * sin(v * PI) * 0.7 + 0.06 * sin(i * 2.1))
	for i in N:
		for k in M:
			var tone := CANVAS.darkened(0.12 * float((i / 3 + k / 2) % 2)).lerp(Color("#8d6a55"), 0.45 if (i / 3 * 5 + k / 2 * 3) % 7 == 0 else 0.0)
			var a: Vector3 = p.call(i, k)
			var b: Vector3 = p.call(i + 1, k)
			var c: Vector3 = p.call(i, k + 1)
			var d: Vector3 = p.call(i + 1, k + 1)
			for v: Vector3 in [a, b, c, c, b, d]:
				st.set_normal((d - a).cross(c - b).normalized())
				st.set_color(tone)
				st.add_vertex(v)
	return st.commit()


## At the beacon: a stand for each piece, and the piece once it is won.
func _build_pieces() -> void:
	var mid := FrostTrials.beacon(sync.world_seed)
	var shapes: Array = [
		[_s(Vector3(0.22, 0.75, 0.22), Vector3(0, 0.35, 0), Color("#f1e3c4"), Vector3.ZERO, SoftShape.PILL), _s(Vector3(0.3, 0.12, 0.3), Vector3(0, 0.1, 0), Color("#b5894a"), Vector3.ZERO, SoftShape.DISC), _s(Vector3(0.12, 0.2, 0.12), Vector3(0, 0.78, 0), Color("#d8b98a"))],
		[_s(Vector3(0.72, 0.72, 0.2), Vector3(0, 0.42, 0), BELL_ICE.lightened(0.3)), _s(Vector3(0.82, 0.08, 0.26), Vector3(0, 0.05, 0), Color("#b5894a"))],
		[_s(Vector3(0.85, 0.85, 0.1), Vector3(0, 0.46, 0), Color("#e9eef4"), Vector3(-0.2, 0, 0), SoftShape.BALL), _s(Vector3(0.95, 0.95, 0.07), Vector3(0, 0.46, 0.05), Color("#b5894a"), Vector3(-0.2, 0, 0), SoftShape.BALL)]]
	for i in FrostTrials.COUNT:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 3.0)
		var post := _part([_s(Vector3(0.8, 0.9, 0.8), Vector3(0, 0.4, 0), Color("#7c8898"), Vector3.ZERO, SoftShape.BLOCK, 0.85, 1.0)])
		post.position = mid + way * 2.4
		post.rotation.y = atan2(-way.x, -way.z)
		add_child(post)
		var piece := _part(shapes[i], 0.5 if i == 2 else 0.0, 0.15)
		piece.position.y = 0.9
		post.add_child(piece)
		var glow := DeepPlacesView._omni(Color(1.0, 0.86, 0.6), 5.0, 0.9)
		glow.position = Vector3(0, 0.9, 0.5)
		piece.add_child(glow)
		_pieces.append(piece)


## Heaps of snow that are nothing else, so that nobody can tell.
func _build_heaps() -> void:
	var s := sync.world_seed
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("heaps %d" % s)
	var c := Hoarfell.center(s)
	var spots: Array[Transform3D] = []
	for step in 3:
		var got := 0
		for k in HEAPS * 5:
			var p := Vector2i((c + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(Hoarfell.EDGES[step + 1] + 4.0, Hoarfell.EDGES[step] - 3.0)).floor())
			var free := Hoarfell._free(s, p, step, 2.0)
			var turn := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.85, 1.15))
			if free.is_empty() or Hoarfell.built(s).has(p):
				continue
			spots.append(Transform3D(turn, Vector3(p.x + 0.5, TerrainGenerator.height_at(s, p.x, p.y) + 1.0, p.y + 0.5)))
			got += 1
			if got >= HEAPS:
				break
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = FrostBody.heap()
	many.instance_count = spots.size()
	for i in spots.size():
		many.set_instance_transform(i, spots[i])
	var show := MultiMeshInstance3D.new()
	show.multimesh = many
	show.material_override = FrostBody.skin(false)
	add_child(show)


func _build_streaks() -> void:
	_streaks = CPUParticles3D.new()
	var thin := BoxMesh.new()
	thin.size = Vector3(0.035, 0.035, 1.9)
	_streaks.mesh = thin
	var pale := StandardMaterial3D.new()
	pale.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pale.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pale.albedo_color = Color(0.95, 0.98, 1.0, 0.5)
	_streaks.material_override = pale
	_streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_streaks.amount = 90
	_streaks.lifetime = 0.8
	_streaks.local_coords = false
	_streaks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_streaks.emission_box_extents = Vector3(10, 4, 7)
	_streaks.direction = Vector3(0, 0, -1)
	_streaks.spread = 2.0
	_streaks.gravity = Vector3.ZERO
	_streaks.initial_velocity_min = 16.0
	_streaks.initial_velocity_max = 24.0
	_streaks.emitting = false
	add_child(_streaks)


## A torch: its foot at the origin.
func _torch() -> Node3D:
	var out := Node3D.new()
	out.add_child(_part([_s(Vector3(0.055, 0.6, 0.055), Vector3(0, 0.1, 0), WOOD, Vector3.ZERO, SoftShape.PILL), _s(Vector3(0.11, 0.16, 0.11), Vector3(0, 0.4, 0), CANVAS.darkened(0.5))]))
	var f := Node3D.new()
	f.name = "Flame"
	f.position.y = 0.45
	out.add_child(f)
	for part: Array in [[Color(1.0, 0.46, 0.14, 0.6), 1.35, 0.2], [Color(1.0, 0.72, 0.25, 0.85), 1.0, 0.15], [Color(1.0, 0.95, 0.68, 1.0), 0.6, 0.1]]:
		var tongue := MeshInstance3D.new()
		tongue.mesh = SoftShape.mesh([_s(Vector3(0.17, 0.3, 0.17) * float(part[1]), Vector3(0, part[2], 0), Color.WHITE, Vector3.ZERO, SoftShape.BALL, 0.12, 1.0)])
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = part[0]
		mat.render_priority = int(4.0 - 2.0 * float(part[1]))
		tongue.material_override = mat
		tongue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.add_child(tongue)
	var l := DeepPlacesView._omni(FIRE, 9.0, 1.6)
	l.name = "Light"
	l.position.y = 0.7
	out.add_child(l)
	add_child(out)
	return out


# --- What moves ---------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	var p: PlayerController = me.call() if me.is_valid() else null
	visible = p != null and Hoarfell.near(sync.world_seed, p.global_position, DRAWN)
	_carry_torches(delta)
	if not visible:
		_hint.visible = false
		_streaks.emitting = false
		_howl.volume_db = -60.0
		_howl.stop()
		return
	for i in _lumps.size():
		var left := 1.0 - (1.0 if sync.free.has(i) else sync.melted[i])
		_lumps[i].visible = left > 0.02
		_lumps[i].scale = _lumps[i].scale.lerp(Vector3.ONE * lerpf(0.55, 1.0, left), 1.0 - exp(-delta * 4.0))
	for i in _bells.size():
		_swings[i] = maxf(_swings[i] - delta * 0.35, 0.0)
		_bells[i].rotation.x = sin(_time * 4.2 + i) * (0.03 + 0.45 * _swings[i])
		var on := sync.rung.has(i) or sync.won.has(FrostTrials.BELLS)
		var hurry := 0.5 + 0.5 * sin(_time * 9.0) if on and sync.bells_left > 0.0 and sync.bells_left < 15.0 else 1.0
		_bell_mats[i].albedo_color = _bell_mats[i].albedo_color.lerp(Color(1.0, 0.66, 0.2, 0.92) if on else Color(BELL_ICE, 0.72), 1.0 - exp(-delta * 6.0))
		_bell_mats[i].emission = _bell_mats[i].emission.lerp(Color(0.5, 0.26, 0.04) * hurry if on else Color(0.08, 0.2, 0.3), 1.0 - exp(-delta * 6.0))
	for i in _drums.size():
		var far := 1.0 if sync.shut.has(i) else sync.turned[i]
		_drums[i].rotation.x = lerpf(_drums[i].rotation.x, far * TAU * 3.0, 1.0 - exp(-delta * 5.0))
		var high := lerpf(_canvas[i].scale.y, maxf(far, 0.04), 1.0 - exp(-delta * 5.0))
		_canvas[i].scale = Vector3(1, high, 1.0 + 0.2 * sin(_time * 3.0 + i))
	for i in _pieces.size():
		_pieces[i].visible = sync.won.has(i)
		if sync.ready_now:
			_pieces[i].rotation.y += delta * 0.8
	_blow(delta, p)
	var what := aimed()
	_hint.visible = what != "" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if what != "":
		_hint.text = Strings.t("frost.hint.%s" % ("again" if what == "fire" and sync.flames.has(sync.local_peer) else what))


func _carry_torches(delta: float) -> void:
	var all: Dictionary = bodies.call() if bodies.is_valid() and not sync.flames.is_empty() else {}
	for peer: int in _torches.keys():
		if not sync.flames.has(peer) or not all.has(peer) or not is_instance_valid(all[peer]):
			(_torches[peer] as Node3D).queue_free()
			_torches.erase(peer)
	for peer: int in sync.flames:
		var body := all.get(peer) as PlayerController
		if body == null:
			continue
		if not _torches.has(peer):
			_torches[peer] = _torch()
		var t: Node3D = _torches[peer]
		if body.is_local() and body.sees_from_eyes():
			t.global_transform = body.head.global_transform * Transform3D(Basis.from_euler(Vector3(-0.15, 0, 0.2)), Vector3(-0.34, -0.42, -0.62))
		else:
			t.global_transform = body.global_transform * Transform3D(Basis.from_euler(Vector3(-0.35, 0, 0.1)), Vector3(-0.42, 1.0, -0.38))
		var left: float = sync.flames[peer]
		var blows := FrostTrials.gust(sync.now())
		var size := (0.45 + 0.75 * left) * (1.0 + 0.14 * sin(_time * 17.0 + peer)) * (1.0 - 0.35 * blows)
		var f := t.get_node("Flame") as Node3D
		f.rotation = Vector3(0.12 * sin(_time * 7.0), _time * 2.0, 0.12 * sin(_time * 9.0) + 0.7 * blows)
		f.scale = f.scale.lerp(Vector3(size, size * (1.15 + 0.12 * sin(_time * 23.0)), size), 1.0 - exp(-delta * 20.0))
		(t.get_node("Light") as OmniLight3D).light_energy = (0.5 + 1.3 * left) * (1.0 + 0.12 * sin(_time * 13.0 + peer))


## The gusts: streaks of snow along them, and their voice. One hears them come.
func _blow(delta: float, p: PlayerController) -> void:
	var at := p.global_position
	var up := FrostTrials.is_windy(sync.world_seed, at) and not sync.won.has(FrostTrials.WINCHES)
	var on := up or sync.flames.has(sync.local_peer)
	var g := FrostTrials.gust(sync.now())
	var soon := FrostTrials.warns(sync.now())
	var way := FrostTrials.wind_way(sync.world_seed, at)
	_streaks.emitting = on and (g > 0.15 or soon > 0.5)
	if _streaks.emitting:
		_streaks.position = at + Vector3(0, 1.5, 0) - way * 7.0
		_streaks.look_at(_streaks.position + way, Vector3.UP)
	var loud := maxf(g, soon * 0.55) if on else 0.0
	if loud > 0.01 and not _howl.playing:
		_howl.play()
	_howl.volume_db = lerpf(_howl.volume_db, linear_to_db(maxf(loud, 0.001)) + 4.0, 1.0 - exp(-delta * 6.0))
	_creaks -= delta
	if _creaks <= 0.0:  # (a winch creaks while it turns)
		_creaks = 0.55
		for i in FrostTrials.WINCH_COUNT:
			var w := FrostTrials.winches(sync.world_seed)[i]
			if not sync.shut.has(i) and sync.turned[i] > 0.02 and at.distance_to(w) < FrostTrials.TURNS + 1.0 and g < 0.3:
				BlockEffects.sound(self, w, CombatSfx.pick("stick"), -4.0).pitch_scale = 0.5 + 0.3 * sync.turned[i]


func _on_cracking(at: Vector3) -> void:
	BlockEffects.burst(self, at, BELL_ICE, 26, 4.0, 0.07, 0.8)
	BlockEffects.sound(self, at, CombatSfx.pick("glance"), 2.0).pitch_scale = 0.7
	BlockEffects.sound(self, at, CombatSfx.pick("shatter"), -7.0).pitch_scale = 1.4


func _on_note(what: String, n: int) -> void:
	if not visible:
		return
	match what:
		"free":
			var at := FrostTrials.bundles(sync.world_seed)[n]
			BlockEffects.burst(self, at + Vector3(0, 1, 0), BELL_ICE, 70, 6.0, 0.12, 0.7)
			BlockEffects.sound(self, at, CombatSfx.pick("shatter"), 2.0)
		"bell":
			_swings[n] = 1.0
			var at := _bells[n].position
			BlockEffects.burst(self, at, Color(1.0, 0.85, 0.5), 30, 5.0, 0.07, 0.6, true)
			BlockEffects.sound(self, at, StoneSong.ring(TUNE[sync.rung.size() % 5]), 10.0)
		"hush":
			for i in _bells.size():
				BlockEffects.sound(self, _bells[i].position, CombatSfx.pick("block"), -3.0).pitch_scale = 0.6
		"shut":
			var at := FrostTrials.winches(sync.world_seed)[n]
			BlockEffects.burst(self, at + Vector3(0, 2, 0), FrostBody.SNOW, 60, 7.0, 0.1, 0.8)
			BlockEffects.sound(self, at, CombatSfx.pick("boom"), 2.0).pitch_scale = 1.5
		"ready":
			var at := FrostTrials.beacon(sync.world_seed)
			for k in 4:
				BlockEffects.burst(self, at + Vector3(0, 2.0 + 2.0 * k, 0), Color(1.0, 0.85, 0.5), 60, 9.0, 0.1, 0.9, true)
			BlockEffects.sound(self, at, CombatSfx.pick("crack"), 6.0).pitch_scale = 0.6
			BlockEffects.sound(self, at, StoneSong.ring(0), 8.0).pitch_scale = 0.4
		"lit", "out":
			var all: Dictionary = bodies.call() if bodies.is_valid() else {}
			if all.has(n) and is_instance_valid(all[n]):
				BlockEffects.sound(self, (all[n] as Node3D).global_position + Vector3(0, 1, 0), CombatSfx.pick("swing"), 0.0).pitch_scale = 0.7 if what == "lit" else 1.5
				if what == "out":
					BlockEffects.burst(self, (all[n] as Node3D).global_position + Vector3(0, 1.3, 0), Color(0.35, 0.36, 0.4), 16, 1.4, 0.1, 0.5)


func _on_won(i: int) -> void:
	var p: PlayerController = me.call() if me.is_valid() else null
	if visible and p != null:
		var at := p.global_position + Vector3(0, 2.4, 0)
		BlockEffects.burst(self, at, Color(1.0, 0.86, 0.55), 110, 9.0, 0.1, 0.6, true)
		BlockEffects.sound(self, at, StoneSong.ring(i), 9.0).pitch_scale = 0.5


# --- The mouse ------------------------------------------------------------------------------------------------

## The thing in reach that the player here looks at, or "".
func aimed() -> String:
	var p: PlayerController = me.call() if me.is_valid() else null
	if p == null or p.riding or not visible or p.hook != Vector3.ZERO:
		return ""
	for what: String in ["fire", "beacon"]:
		if not sync.in_use(what):
			continue
		var at: Vector3 = FrostTrials.thing(sync.world_seed, what)
		var to := at + Vector3(0, 0.5 if what == "fire" else 1.2, 0) - p.head.global_position
		if at.distance_to(p.global_position) < FrostSync.REACH and to.normalized().dot(-p.head.global_basis.z) > (0.85 if what == "fire" else 0.7):
			return what
	return ""


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		return
	var what := aimed()
	if what == "":
		return
	sync.request_use(what)
	if swing.is_valid():
		swing.call()
	get_viewport().set_input_as_handled()
