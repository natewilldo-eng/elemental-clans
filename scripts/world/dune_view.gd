class_name DuneView
extends Node3D
## S27-2: what there is to do in Sandhallow as you see and hear it (DuneSync): the six stone watchers and the light from their eyes, the sand that fills the
## hall with its spouts and bars, the broken skiff, its parts, the gates and the storm behind the run, the keys in the lid of the spring; and right click.
## The watchers and the sand in the hall stop whoever is moved on this peer.

const DRAWN := 190.0
const STONE := Color("#cfa978")
const SHADE := Color("#a37f56")
const GOLD := Color("#d8a63c")
const WOOD := Color("#8a5a34")
const SAND := Color("#e3c48d")
const SIGNS: Array[Color] = [Color(1.0, 0.78, 0.3), Color(0.55, 0.78, 1.0), Color(1.0, 0.45, 0.6)]
const TUNE: Array[int] = [0, 2, 4]

var sync: DuneSync
var me: Callable
var bodies: Callable
var swing: Callable
## Callable() -> String: what the player here holds.
var holds: Callable

var _figures: Array[Node3D] = []
var _rays: Array[MeshInstance3D] = []
var _ray_mats: Array[StandardMaterial3D] = []
var _crowns: Array[StandardMaterial3D] = []
var _free: Array[bool] = [false, false, false, false, false, false]
var _fill: MeshInstance3D
var _spouts: Array[Node3D] = []
var _streams: Array[MeshInstance3D] = []
var _bars: Array[Node3D] = []
var _bar_mats: Array[StandardMaterial3D] = []
var _dial: Node3D
var _parts: Array[Node3D] = []
var _wreck: Node3D
var _post: Node3D
var _gates: Array[Node3D] = []
var _gate_mats: Array[StandardMaterial3D] = []
var _wall: MeshInstance3D
var _wall_mat := ShaderMaterial.new()
var _keys: Array[Node3D] = []
var _pour := AudioStreamPlayer3D.new()
var _roar := AudioStreamPlayer.new()
var _storm := 0.0
var _looks := 0.0
var _time := 0.0
var _layer := CanvasLayer.new()
var _hint := Label.new()


func setup(p_sync: DuneSync) -> void:
	sync = p_sync
	if not Sandhallow.exists():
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
	_build_watchers()
	_build_hall()
	_build_run()
	_build_lid()
	sync.noted.connect(_on_note)
	sync.won_trial.connect(_on_won)


# --- What it is made of -------------------------------------------------------------------------

static func _s(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO, kind := SoftShape.BALL, top := 1.0, bottom := 1.0) -> Dictionary:
	return SoftShape.shape(size, at, color, turn, kind, top, bottom)


static func _bright(color: Color, times: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = times
	mat.roughness = 0.4
	return mat


## The sign of a pair, as a thing of its own: a sun, a moon, a star. Flat, before the origin (towards -Z).
static func sign_mesh(i: int) -> ArrayMesh:
	var out: Array = []
	match i:
		0:
			out.append(_s(Vector3(0.5, 0.5, 0.12), Vector3.ZERO, Color.WHITE))
			for k in 8:
				var a := TAU * k / 8.0
				out.append(_s(Vector3(0.09, 0.24, 0.08), Vector3(cos(a), sin(a), 0) * 0.38, Color.WHITE, Vector3(0, 0, a - PI / 2.0), SoftShape.BALL, 0.3, 1.0))
		1:
			for k in 9:
				var a := lerpf(-2.0, 2.0, k / 8.0) + PI
				var wide := 0.2 * cos((k - 4.0) / 4.0 * 1.25) + 0.05
				out.append(_s(Vector3(wide, wide, 0.12), Vector3(cos(a) * 0.3 + 0.1, sin(a) * 0.3, 0), Color.WHITE))
		_:
			for k in 5:
				var a := TAU * k / 5.0 + PI / 2.0
				out.append(_s(Vector3(0.24, 0.48, 0.1), Vector3(cos(a), sin(a), 0) * 0.2, Color.WHITE, Vector3(0, 0, a - PI / 2.0), SoftShape.BALL, 0.12, 1.0))
	return SoftShape.mesh(out)


## A watcher of sandstone, looking along -Z, its feet at the origin: a robe in folds, folded arms, a long calm face under a tall crown.
static func watcher_mesh() -> ArrayMesh:
	var out: Array = [_s(Vector3(1.55, 0.3, 1.4), Vector3(0, 0.15, 0), SHADE, Vector3.ZERO, SoftShape.BLOCK),
		_s(Vector3(1.25, 2.3, 0.95), Vector3(0, 1.35, 0), STONE, Vector3.ZERO, SoftShape.CUSHION, 0.82, 1.1), _s(Vector3(1.35, 0.55, 0.9), Vector3(0, 2.6, 0), STONE),
		_s(Vector3(0.36, 0.3, 0.36), Vector3(0, 2.92, 0), SHADE), _s(Vector3(0.66, 0.84, 0.66), Vector3(0, 3.3, -0.03), STONE.lightened(0.08)),
		_s(Vector3(0.12, 0.34, 0.16), Vector3(0, 3.28, -0.36), STONE.lightened(0.05)), _s(Vector3(0.22, 0.07, 0.08), Vector3(0, 3.05, -0.33), SHADE),
		_s(Vector3(0.2, 0.34, 0.2), Vector3(0, 2.82, -0.27), SHADE, Vector3(0.15, 0, 0), SoftShape.BALL, 0.5, 1.0),
		_s(Vector3(0.86, 0.9, 0.3), Vector3(0, 3.25, 0.22), SHADE, Vector3.ZERO, SoftShape.CUSHION, 0.9, 1.15),
		_s(Vector3(0.74, 0.2, 0.74), Vector3(0, 3.7, 0), GOLD, Vector3.ZERO, SoftShape.DISC), _s(Vector3(0.62, 0.75, 0.6), Vector3(0, 4.05, 0.03), STONE, Vector3.ZERO, SoftShape.BALL, 0.9, 1.0),
		_s(Vector3(0.16, 0.5, 0.14), Vector3(0, 1.1, -0.52), GOLD, Vector3.ZERO, SoftShape.BLOCK), _s(Vector3(1.05, 0.14, 0.9), Vector3(0, 1.62, -0.04), GOLD, Vector3.ZERO, SoftShape.BLOCK)]
	for side: float in [-1.0, 1.0]:
		out.append(_s(Vector3(0.34, 0.95, 0.4), Vector3(side * 0.66, 2.3, -0.05), STONE.darkened(0.06), Vector3(0.15, 0, side * 0.16)))
		out.append(_s(Vector3(0.26, 0.85, 0.26), Vector3(side * 0.28, 2.15, -0.5), STONE, Vector3(0, 0, side * 1.15)))
		out.append(_s(Vector3(0.2, 0.06, 0.1), Vector3(side * 0.16, 3.45, -0.32), SHADE, Vector3(0, 0, side * 0.1)))
		for k in 3:
			out.append(_s(Vector3(0.12, 1.5, 0.12), Vector3(side * (0.2 + 0.19 * k), 0.95, -0.48 + 0.07 * k * k), SHADE.lerp(STONE, 0.4), Vector3.ZERO, SoftShape.PILL))
	return SoftShape.mesh(out)


func _build_watchers() -> void:
	var mesh := watcher_mesh()
	var skin := StandardMaterial3D.new()
	skin.vertex_color_use_as_albedo = true
	skin.vertex_color_is_srgb = true
	skin.roughness = 0.95
	var all := Sandhallow.watchers(sync.world_seed)
	for i in all.size():
		var color := SIGNS[SandTrials.sign_of(i)]
		var n := Node3D.new()
		n.position = all[i]
		add_child(n)
		_figures.append(n)
		var body := MeshInstance3D.new()
		body.mesh = mesh
		body.material_override = skin
		n.add_child(body)
		var mark := MeshInstance3D.new()
		mark.mesh = sign_mesh(SandTrials.sign_of(i))
		var mat := _bright(color, 1.4)
		mark.material_override = mat
		_crowns.append(mat)
		mark.position = Vector3(0, 4.72, 0)
		mark.scale = Vector3.ONE * 1.35
		n.add_child(mark)
		var chest := mark.duplicate() as MeshInstance3D
		chest.position = Vector3(0, 2.55, -0.5)
		chest.scale = Vector3.ONE * 0.6
		n.add_child(chest)
		for side: float in [-1.0, 1.0]:
			var eye := MeshInstance3D.new()
			eye.mesh = SoftShape.mesh([_s(Vector3(0.15, 0.08, 0.08), Vector3.ZERO, Color.WHITE)])
			eye.material_override = mat
			eye.position = Vector3(side * 0.16, 3.37, -0.35)
			n.add_child(eye)
		var ray := MeshInstance3D.new()
		var rod := CylinderMesh.new()
		rod.top_radius = 0.07
		rod.bottom_radius = 0.07
		rod.height = 1.0
		rod.radial_segments = 8
		rod.rings = 1
		ray.mesh = rod
		var light := StandardMaterial3D.new()
		light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		light.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		light.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		light.albedo_color = Color(color, 0.0)
		ray.material_override = light
		ray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ray.rotation.x = PI / 2.0
		n.add_child(ray)
		_rays.append(ray)
		_ray_mats.append(light)
		var stop := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := CylinderShape3D.new()
		box.radius = 0.72
		box.height = SandTrials.TALL - 0.3
		shape.shape = box
		shape.position.y = box.height / 2.0
		stop.add_child(shape)
		n.add_child(stop)


func _build_hall() -> void:
	var at := SandTrials.hall(sync.world_seed)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := Sandhallow.HALL_HALF - 0.5
	const N := 14
	var p := func(i: int, k: int) -> Vector3:
		var x := (i / float(N) * 2.0 - 1.0) * half
		var z := (k / float(N) * 2.0 - 1.0) * half
		return Vector3(x, 0.03 + 0.05 * sin(x * 2.1 + z * 0.7) * cos(z * 1.7), z)
	for i in N:
		for k in N:
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1)]:
				st.set_color(SAND.darkened(0.05 * float((i * 7 + k * 3) % 3)))
				st.add_vertex(p.call(i + c.x, k + c.y))
	st.generate_normals()
	_fill = MeshInstance3D.new()
	_fill.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	mat.emission_enabled = true  # (in the shade of the hall it would look like ash)
	mat.emission = Color(0.9, 0.7, 0.4)
	mat.emission_energy_multiplier = 0.16
	_fill.material_override = mat
	_fill.position = at
	_fill.visible = false
	add_child(_fill)
	for k in 2:
		var spout := Node3D.new()
		add_child(spout)
		var stream := MeshInstance3D.new()
		var rod := CylinderMesh.new()
		rod.top_radius = 0.5
		rod.bottom_radius = 0.72
		rod.height = 1.0
		rod.radial_segments = 14
		stream.mesh = rod
		stream.material_override = mat.duplicate()
		(stream.material_override as StandardMaterial3D).vertex_color_use_as_albedo = false
		(stream.material_override as StandardMaterial3D).albedo_color = SAND.lightened(0.1)
		spout.add_child(stream)
		_streams.append(stream)
		var spray := CPUParticles3D.new()
		spray.amount = 46
		spray.lifetime = 0.6
		spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		spray.emission_ring_axis = Vector3.UP
		spray.emission_ring_radius = 0.8
		spray.emission_ring_inner_radius = 0.4
		spray.emission_ring_height = 0.1
		spray.direction = Vector3.UP
		spray.spread = 60.0
		spray.initial_velocity_min = 2.0
		spray.initial_velocity_max = 4.5
		spray.gravity = Vector3(0, -12, 0)
		var grain := BoxMesh.new()
		grain.size = Vector3.ONE * 0.1
		spray.mesh = grain
		spray.material_override = stream.material_override
		spout.add_child(spray)
		spout.visible = false
		_spouts.append(spout)
	_dial = Node3D.new()
	_dial.position = at
	add_child(_dial)
	_dial.add_child(FrostView._part([_s(Vector3(1.1, 0.8, 1.1), Vector3(0, 0.4, 0), STONE, Vector3.ZERO, SoftShape.BLOCK, 0.8, 1.0), _s(Vector3(1.25, 0.14, 1.25), Vector3(0, 0.85, 0), GOLD, Vector3(0.12, 0, 0), SoftShape.DISC),
		_s(Vector3(0.07, 0.42, 0.5), Vector3(0, 1.08, 0), SHADE, Vector3.ZERO, SoftShape.BLOCK, 0.3, 1.0)]))
	for i in SandTrials.BARS:
		var way := Sandhallow.niche_way(i)
		var n := Node3D.new()
		n.position = SandTrials.bar(sync.world_seed, i)
		n.rotation.y = atan2(way.x, way.y)  # (+Z is into the wall)
		add_child(n)
		n.add_child(FrostView._part([_s(Vector3(0.9, 1.5, 0.16), Vector3(0, 0, 0.36), SHADE, Vector3.ZERO, SoftShape.BLOCK)]))
		var lever := Node3D.new()
		lever.position = Vector3(0, -0.2, 0.25)
		n.add_child(lever)
		lever.add_child(FrostView._part([_s(Vector3(0.12, 1.0, 0.12), Vector3(0, 0.4, -0.1), Color("#6a7078"), Vector3(-0.3, 0, 0), SoftShape.PILL)], 0.5))
		var knob := MeshInstance3D.new()
		knob.mesh = SoftShape.mesh([_s(Vector3(0.34, 0.34, 0.34), Vector3.ZERO, Color.WHITE)])
		var glow := _bright(SIGNS[i], 0.3)
		knob.material_override = glow
		knob.position = Vector3(0, 0.9, -0.26)
		lever.add_child(knob)
		_bars.append(lever)
		_bar_mats.append(glow)
	_pour.stream = SledBody.hiss()
	_pour.max_distance = 45.0
	_pour.volume_db = -8.0
	_pour.pitch_scale = 0.7
	_pour.position = at + Vector3(0, 4, 0)
	add_child(_pour)


func _build_run() -> void:
	var s := sync.world_seed
	var shapes: Array = [[PetShape.box(Vector3(0.14, 2.6, 0.14), Vector3(0, 0.25, 0), WOOD, Vector3(0, 0, PI / 2.0 - 0.12)), PetShape.box(Vector3(0.2, 0.16, 0.2), Vector3(1.28, 0.42, 0), GOLD)],
		[PetShape.box(Vector3(1.3, 0.28, 0.5), Vector3(0, 0.15, 0), SkiffBody.CLOTH), PetShape.box(Vector3(0.3, 0.3, 0.53), Vector3(0.2, 0.15, 0), SkiffBody.STRIPE), PetShape.box(Vector3(0.09, 0.32, 0.55), Vector3(-0.35, 0.15, 0), WOOD)],
		[PetShape.box(Vector3(0.11, 0.07, 1.9), Vector3(0, 0.22, 0), SkiffBody.STEEL, Vector3(0.25, 0, 0.3)), PetShape.box(Vector3(0.11, 0.07, 0.5), Vector3(0, 0.62, -1.05), SkiffBody.STEEL, Vector3(0.9, 0, 0.3))]]
	var skin := StandardMaterial3D.new()
	skin.vertex_color_use_as_albedo = true
	skin.vertex_color_is_srgb = true
	skin.roughness = 0.8
	for i in SandTrials.PARTS:
		var n := Node3D.new()
		n.position = SandTrials.part(s, i)
		add_child(n)
		var m := MeshInstance3D.new()
		m.mesh = PetShape.mesh(shapes[i])
		m.material_override = skin
		n.add_child(m)
		var glint := DeepPlacesView._omni(Color(1.0, 0.85, 0.5), 4.0, 0.7)
		glint.position.y = 0.9
		glint.distance_fade_enabled = true
		glint.distance_fade_begin = 40.0
		n.add_child(glint)
		_parts.append(n)
	_wreck = Node3D.new()
	_wreck.position = SandTrials.wreck(s) - Vector3(0, 0.15, 0)
	_wreck.rotation = Vector3(0.12, SandTrials.stand_yaw(s) + 0.5, 0.32)
	add_child(_wreck)
	var hull := MeshInstance3D.new()
	hull.mesh = PetShape.mesh(SkiffBody.hull_shapes().filter(func(b: Variant) -> bool: return not (b is Dictionary and (b.get("size", Vector3.ZERO) as Vector3).y > 2.0)))
	hull.material_override = skin
	_wreck.add_child(hull)
	_post = Node3D.new()
	_post.position = SandTrials.wreck(s)
	add_child(_post)
	_post.add_child(FrostView._part([_s(Vector3(0.14, 2.6, 0.14), Vector3(0, 1.2, 0), WOOD, Vector3.ZERO, SoftShape.PILL), _s(Vector3(1.0, 0.6, 0.06), Vector3(0.5, 2.1, 0), SkiffBody.STRIPE, Vector3(0, 0.15, 0), SoftShape.BLOCK)]))
	for i in SandTrials.gates():
		var at := SandTrials.gate(s, i)
		var way := SandTrials.along(s, SandTrials.gate_turn(i))
		var n := Node3D.new()
		n.position = at
		n.rotation.y = atan2(-way.x, -way.z)
		add_child(n)
		var mat := _bright(Color(1.0, 0.72, 0.3), 0.2)
		for side: float in [-1.0, 1.0]:
			var foot := at + way.cross(Vector3.UP) * side * 4.6
			var low: float = TerrainGenerator.height_at(s, floori(foot.x), floori(foot.z)) + 1.0 - at.y
			n.add_child(FrostView._part([_s(Vector3(0.2, 4.6, 0.2), Vector3(side * 4.6, low + 1.9, 0), WOOD, Vector3.ZERO, SoftShape.PILL), _s(Vector3(0.05, 0.9, 1.3), Vector3(side * 4.6, low + 3.6, 0.7), SkiffBody.STRIPE if i % 2 == 0 else SkiffBody.CLOTH, Vector3(0, side * 0.2, 0), SoftShape.BLOCK, 1.0, 0.4)]))
			var ball := MeshInstance3D.new()
			ball.mesh = SoftShape.mesh([_s(Vector3(0.5, 0.5, 0.5), Vector3.ZERO, Color.WHITE)])
			ball.material_override = mat
			ball.position = Vector3(side * 4.6, low + 4.4, 0)
			n.add_child(ball)
		_gates.append(n)
		_gate_mats.append(mat)
	_wall_mat.shader = SandView.WALL
	_wall_mat.set_shader_parameter("cloud", Color(0.78, 0.55, 0.3))
	_wall_mat.set_shader_parameter("haze", Color(0.93, 0.82, 0.62))
	_wall_mat.set_shader_parameter("turn", 0.4)
	_wall_mat.set_shader_parameter("thick", 2.6)
	_wall_mat.set_shader_parameter("day", 1.0)
	_wall_mat.set_shader_parameter("hazy", 0.0)
	_wall = MeshInstance3D.new()
	_wall.mesh = SandView.make_wall(1.0)
	_wall.material_override = _wall_mat
	_wall.scale = Vector3(0.2, 0.36, 0.26)
	_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wall.visible = false
	add_child(_wall)
	_roar.stream = WindSound.make_stream()
	_roar.volume_db = -60.0
	_roar.pitch_scale = 0.8
	add_child(_roar)


func _build_lid() -> void:
	var at := SandTrials.lid(sync.world_seed)
	for i in SandTrials.COUNT:
		var n := MeshInstance3D.new()
		n.mesh = sign_mesh(i)
		n.material_override = _bright(SIGNS[i], 0.7)
		n.position = at + Vector3([1.0, -1.0, 0.0][i], 0.07, 1.0 if i == 2 else 0.0)
		n.rotation = Vector3(-PI / 2.0, 0, 0)
		n.scale = Vector3.ONE * 0.9
		add_child(n)
		_keys.append(n)


# --- What moves ---------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	var p: PlayerController = me.call() if me.is_valid() else null
	visible = p != null and Sandhallow.near(sync.world_seed, p.global_position, DRAWN)
	if not visible:
		_hint.visible = false
		_pour.stop()
		_roar.stop()
		return
	_looks -= delta
	if _looks <= 0.0:
		_looks = 0.7
		for i in SandTrials.WATCHERS:
			_free[i] = sync.won.has(SandTrials.WATCH) or sync.is_free(i)
	_turn_watchers(delta)
	_pour_sand(delta)
	_run_on(delta, p)
	for i in _keys.size():
		_keys[i].visible = sync.won.has(i) and not Sandhallow.green
		if sync.ready_now:
			(_keys[i].material_override as StandardMaterial3D).emission_energy_multiplier = 1.1 + 0.5 * sin(_time * 3.0 + i * 2.0)
	var what := aimed()
	var words := what
	if what.begins_with("watcher"):
		words = "watcher" if _free[what.right(1).to_int()] else "buried"
	elif what.begins_with("bar") or what.begins_with("part"):
		words = what.left(-1)
	elif what == "wreck":
		words = "wreck" if not sync.mended else "again"
	elif what == "lid":
		words = "lid" if sync.won.size() == SandTrials.COUNT else "lid_shut"
	_hint.visible = what != "" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if what != "":
		_hint.text = Strings.t("dune.hint.%s" % words)


func _turn_watchers(delta: float) -> void:
	var all := Sandhallow.watchers(sync.world_seed)
	for i in _figures.size():
		var to := SandTrials.looks(sync.world_seed, sync.faces[i])
		_figures[i].rotation.y = lerp_angle(_figures[i].rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-delta * 4.0))
		var met := SandTrials.met(sync.world_seed, sync.faces, i)
		var long := all[i].distance_to(all[SandTrials.partner(i)]) / (2.0 if met else 1.6)
		var rise := (all[SandTrials.partner(i)].y - all[i].y) * 0.5 if met else 0.0
		var on := _free[i] or met
		_rays[i].scale = Vector3(1.0 + 0.6 * float(met), long, 1.0 + 0.6 * float(met))
		_rays[i].position = Vector3(0, 3.37 + rise * 0.5, -long / 2.0 - 0.35)
		_rays[i].rotation.x = PI / 2.0 + (atan2(rise, long) if met else 0.0)
		var a := (0.85 + 0.15 * sin(_time * 3.0)) if met else 0.3 + 0.08 * sin(_time * 2.0 + i)
		_ray_mats[i].albedo_color.a = lerpf(_ray_mats[i].albedo_color.a, a if on else 0.0, 1.0 - exp(-delta * 3.0))
		_rays[i].visible = _ray_mats[i].albedo_color.a > 0.01
		_crowns[i].emission_energy_multiplier = 2.4 if met else 1.1 + 0.5 * sin(_time * 1.7 + i * 2.1)


func _pour_sand(_delta: float) -> void:
	var at := SandTrials.hall(sync.world_seed)
	_fill.visible = sync.sand > 0.02
	_fill.position.y = at.y + sync.sand
	_dial.visible = sync.sand < 1.2
	var on := sync.flow > 0.0
	var spots := SandTrials.spouts(sync.now(), sync.bars)
	var high := Sandhallow.HALL_HIGH - 1.0 - sync.sand
	for k in _spouts.size():
		_spouts[k].visible = on
		_spouts[k].position = at + spots[k] + Vector3(0, sync.sand, 0)
		_streams[k].scale = Vector3(1.0 + 0.06 * sin(_time * 21.0 + k), maxf(high, 0.5), 1.0 + 0.06 * sin(_time * 17.0 + k))
		_streams[k].position.y = high / 2.0
	if (on or sync.flow < 0.0) and not _pour.playing:
		_pour.play()
	elif not on and sync.flow == 0.0 and _pour.playing:
		_pour.stop()
	_pour.position.y = at.y + sync.sand + 1.0
	for i in _bars.size():
		var done := i < sync.bars or sync.won.has(SandTrials.HALL)
		var next := i == sync.bars and on
		_bars[i].rotation.x = lerpf(_bars[i].rotation.x, 1.5 if done else 0.0, 0.15)
		_bar_mats[i].emission_energy_multiplier = (1.6 + 1.2 * sin(_time * 7.0)) if next else 0.9 if done else 0.25


func _run_on(delta: float, p: PlayerController) -> void:
	for i in _parts.size():
		_parts[i].visible = not sync.parts.has(i)
	_wreck.visible = not sync.mended
	_post.visible = sync.mended
	for i in _gates.size():
		_gates[i].visible = sync.mended
		_gate_mats[i].emission_energy_multiplier = (2.2 + 1.2 * sin(_time * 8.0)) if i == maxi(sync.next_gate, 0) else 0.15
	var on := sync.next_gate >= 0
	if on:
		_storm = lerpf(_storm + sync.storm_speed() * delta, sync.storm, 0.06) if absf(_storm - sync.storm) < 12.0 else sync.storm
		var turn := Sandhallow.RUN_FROM + _storm / Sandhallow.RUN
		var at := Sandhallow.run_at(sync.world_seed, turn)
		var way := SandTrials.along(sync.world_seed, turn)
		_wall.position = _wall.position.lerp(Vector3(at.x, at.y - 3.0, at.z), 1.0 if not _wall.visible else 0.2)
		_wall.rotation.y = atan2(way.x, way.z)
		var far := p.global_position.distance_to(at)
		_roar.volume_db = lerpf(_roar.volume_db, lerpf(4.0, -22.0, clampf(far / 60.0, 0.0, 1.0)), 1.0 - exp(-delta * 4.0))
		if not _roar.playing:
			_roar.play()
	elif _roar.playing:
		_roar.volume_db -= delta * 30.0
		if _roar.volume_db < -55.0:
			_roar.stop()
	_wall.visible = on


func _on_note(what: String, n: int) -> void:
	if not visible:
		return
	var s := sync.world_seed
	match what:
		"turn":
			var at := Sandhallow.watchers(s)[n % SandTrials.WATCHERS]
			BlockEffects.burst(self, at + Vector3(0, 0.3, 0), SAND, 24, 2.5, 0.1, 0.8)
			BlockEffects.sound(self, at, CombatSfx.pick("block"), 2.0).pitch_scale = 0.45
		"met":
			for i: int in [n % SandTrials.WATCHERS, SandTrials.partner(n % SandTrials.WATCHERS)]:
				var at := Sandhallow.watchers(s)[i] + Vector3(0, 3.6, 0)
				BlockEffects.burst(self, at, SIGNS[SandTrials.sign_of(i)], 50, 6.0, 0.08, 0.7, true)
				BlockEffects.sound(self, at, StoneSong.ring(TUNE[SandTrials.sign_of(i)]), 9.0)
		"pour":
			BlockEffects.sound(self, SandTrials.hall(s), CombatSfx.pick("boom"), 2.0).pitch_scale = 0.7
		"bar":
			var at := SandTrials.bar(s, n % SandTrials.BARS)
			BlockEffects.burst(self, at, SIGNS[n % 3], 36, 5.0, 0.07, 0.5, true)
			BlockEffects.sound(self, at, StoneSong.ring(TUNE[n % 3]), 8.0)
			BlockEffects.sound(self, at, CombatSfx.pick("block"), 2.0).pitch_scale = 0.6
		"late":
			BlockEffects.sound(self, SandTrials.hall(s) + Vector3(0, sync.sand, 0), CombatSfx.pick("crack"), 4.0).pitch_scale = 0.6
		"part":
			var at := SandTrials.part(s, n % SandTrials.PARTS) + Vector3(0, 0.6, 0)
			BlockEffects.burst(self, at, GOLD, 40, 4.5, 0.07, 0.6, true)
			BlockEffects.sound(self, at, StoneSong.ring(n), 6.0)
		"mended":
			BlockEffects.burst(self, SandTrials.stand(s) + Vector3(0, 1, 0), SAND, 70, 6.0, 0.1, 0.9)
			BlockEffects.sound(self, SandTrials.stand(s), CombatSfx.pick("block"), 4.0)
			BlockEffects.sound(self, SandTrials.stand(s), StoneSong.ring(4), 8.0)
		"start":
			BlockEffects.sound(self, SandTrials.gate(s, 0), CombatSfx.pick("rise"), 6.0).pitch_scale = 0.6
		"gate":
			var at := SandTrials.gate(s, n % SandTrials.gates()) + Vector3(0, 2.5, 0)
			BlockEffects.burst(self, at, Color(1.0, 0.85, 0.5), 50, 8.0, 0.08, 0.8, true)
			BlockEffects.sound(self, at, StoneSong.ring(n % 5), 10.0)
		"caught", "fell":
			var p: PlayerController = me.call()
			BlockEffects.burst(self, p.global_position + Vector3(0, 1, 0), SAND, 90, 7.0, 0.12, 1.2)
			BlockEffects.sound(self, p.global_position, CombatSfx.pick("boom"), 0.0)
		"ready":
			var at := SandTrials.lid(s)
			for k in 3:
				BlockEffects.burst(self, at + Vector3(0, 1.5 * k, 0), SIGNS[k], 60, 8.0, 0.1, 0.8, true)
			BlockEffects.sound(self, at, CombatSfx.pick("crack"), 6.0).pitch_scale = 0.5
			BlockEffects.sound(self, at, StoneSong.ring(0), 8.0).pitch_scale = 0.4


func _on_won(i: int) -> void:
	var p: PlayerController = me.call() if me.is_valid() else null
	if visible and p != null:
		var at := p.global_position + Vector3(0, 2.4, 0)
		BlockEffects.burst(self, at, SIGNS[i], 110, 9.0, 0.1, 0.6, true)
		BlockEffects.sound(self, at, StoneSong.ring(i), 9.0).pitch_scale = 0.5


# --- The mouse ----------------------------------------------------------------------------------

## The thing in reach that the player here looks at (SandTrials.thing), or "".
func aimed() -> String:
	var p: PlayerController = me.call() if me.is_valid() else null
	if p == null or p.riding or not visible or p.hook != Vector3.ZERO:
		return ""
	var eye := p.head.global_position
	var way := -p.head.global_basis.z
	var best := ""
	var least := 0.8
	for what: String in ["sand", "wreck", "lid", "watcher0", "watcher1", "watcher2", "watcher3", "watcher4", "watcher5", "bar0", "bar1", "bar2", "part0", "part1", "part2"]:
		if not sync.in_use(what):
			continue
		var at: Vector3 = SandTrials.thing(sync.world_seed, what)
		if at.distance_to(eye) > DuneSync.REACH + 0.6:
			continue
		if what.begins_with("watcher"):  # (tall: the part of it that is nearest to the look)
			at = Vector3(at.x, clampf(eye.y + way.y * 2.0, at.y - 2.0, at.y + 2.2), at.z)
		var to := (at - eye).normalized().dot(way)
		if to > least:
			least = to
			best = what
	return best


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		return
	var what := aimed()
	if what == "" or what.begins_with("watcher") and not sync.is_free(what.right(1).to_int()) and holds.is_valid() and str(holds.call()) != "":
		return  # (the fan clears the sand away)
	sync.request_use(what)
	if swing.is_valid():
		swing.call()
	get_viewport().set_input_as_handled()
