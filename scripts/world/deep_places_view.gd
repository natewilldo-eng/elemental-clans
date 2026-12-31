class_name DeepPlacesView
extends Node3D
## S24-2: the four places round Bellhaven as you see and hear them (TideSync): the great shells and their pearls, the lantern fish of the kelp
## forest and the dark it swims through, the bursts of the chimney and its crank, the harbour's light, and the great bell with its hammers; and right
## click. Only looks, and asking.

const DRAWN := 150.0
const BRASS := Color("#b98a42")
const DARK := Color("#5b4326")
const NOTES: Array[Color] = [Color(1.0, 0.55, 0.5), Color(1.0, 0.82, 0.45), Color(0.6, 0.95, 0.6), Color(0.5, 0.82, 1.0), Color(0.82, 0.62, 1.0)]

var sync: TideSync
var me: Callable
var swing: Callable
## How dark it is round the camera beyond the dark of the deep, 0 to 1 (the kelp forest).
var gloom := 0.0

var _lids: Array[Node3D] = []
var _pearls: Array[MeshInstance3D] = []
var _lights: Array[OmniLight3D] = []
var _shine: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var _pearl: MeshInstance3D
var _guide: Node3D
var _guide_tail: Node3D
var _guide_light: OmniLight3D
var _bursts: Array[CPUParticles3D] = []
var _blew: Array[bool] = [false, false, false, false, false]
var _crank: Node3D
var _lamp: OmniLight3D
var _flame: MeshInstance3D
var _bell: Node3D
var _hammers: Array[Node3D] = []
var _streaks: CPUParticles3D
var _rings := 0.0
var _snap := 0.0
var _queue: Array = []  # [seconds left, pearl]
var _time := 0.0
var _things: Dictionary = {}
var _layer := CanvasLayer.new()
var _hint := Label.new()


func setup(p_sync: TideSync) -> void:
	sync = p_sync
	if not Bellhaven.exists():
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
	for what: String in ["shell_0", "shell_1", "shell_2", "shell_3", "shell_4", "pearl", "crank", "harbour", "great"]:
		_things[what] = DeepPlaces.thing(sync.world_seed, what)
	_build()
	sync.noted.connect(_on_note)
	sync.won_place.connect(_on_won)


# --- What it is made of -------------------------------------------------------------------------------

static func _glow(color: Color, size: float) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = size
	ball.height = size * 2.0
	ball.radial_segments = 16
	ball.rings = 8
	out.mesh = ball
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	out.material_override = mat
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


static func _omni(color: Color, reach: float, energy: float) -> OmniLight3D:
	var out := OmniLight3D.new()
	out.light_color = color
	out.omni_range = reach
	out.light_energy = energy
	return out


## One half of a great shell, its hinge at the origin and its rim towards -Z: a fan with ribs, hollow on the underside.
static func half_shell(color: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const RIBS := 26
	const STEPS := 8
	var point := func(i: int, k: int, thick: float) -> Vector3:
		var a := (float(i) / RIBS - 0.5) * 2.5
		var u := float(k) / STEPS
		var reach := 2.9 * u * (1.0 + 0.05 * float(i % 2)) * (0.86 + 0.14 * cos(a * 1.2))
		var dome := 0.95 * sin(PI * pow(u, 0.62)) * (0.55 + 0.45 * cos(a)) + 0.1 * float(i % 2) * u
		return Vector3(sin(a) * reach, maxf(dome - thick, 0.0), -cos(a) * reach)
	for inside: bool in [false, true]:
		for i in RIBS:
			for k in STEPS:
				var q := [point.call(i, k, 0.12 if inside else 0.0), point.call(i + 1, k, 0.12 if inside else 0.0), point.call(i, k + 1, 0.12 if inside else 0.0), point.call(i + 1, k + 1, 0.12 if inside else 0.0)]
				var n := ((q[3] as Vector3) - (q[0] as Vector3)).cross((q[2] as Vector3) - (q[1] as Vector3)).normalized()
				if n.y < 0.0:
					n = -n
				for j: int in [0, 1, 2, 2, 1, 3]:
					st.set_normal(-n if inside else n)
					st.set_color(Color(0.97, 0.88, 0.9) if inside else color.lerp(Color(0.95, 0.9, 0.82), 0.55 * float(k % 3 == 2) + 0.25 * float(i % 2)))
					st.add_vertex(q[j])
	return st.commit()


static func _paint() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.5
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _shapes(shapes: Array, metal := 0.0) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = SoftShape.mesh(shapes)
	var mat := _paint()
	mat.metallic = metal
	out.material_override = mat
	return out


func _build() -> void:
	var s := sync.world_seed
	var mid := DeepPlaces.spot(s, DeepPlaces.SHELLS)
	var all := DeepPlaces.shells(s)
	for i in all.size():
		var stand := Node3D.new()
		stand.position = all[i]
		stand.rotation.y = atan2(all[i].x - mid.x, all[i].z - mid.z)  # (they open towards the pearl)
		add_child(stand)
		var color := NOTES[i].darkened(0.25)
		var low := MeshInstance3D.new()
		low.mesh = half_shell(color)
		low.material_override = _paint()
		low.position = Vector3(0, 0.95, 1.3)
		low.scale = Vector3(1, -0.9, 1)
		stand.add_child(low)
		var lid := Node3D.new()
		lid.position = Vector3(0, 0.98, 1.3)
		stand.add_child(lid)
		var top := MeshInstance3D.new()
		top.mesh = low.mesh
		top.material_override = low.material_override
		lid.add_child(top)
		_lids.append(lid)
		var ball := _glow(NOTES[i], 0.42)
		ball.position = Vector3(0, 0.95, 0.0)
		stand.add_child(ball)
		_pearls.append(ball)
		var light := _omni(NOTES[i], 6.0, 0.6)
		light.position = Vector3(0, 1.6, -0.6)
		stand.add_child(light)
		_lights.append(light)
	_pearl = _glow(Color(0.93, 1.0, 0.98), 0.55)
	_pearl.position = mid + Vector3(0, 1.6, 0)
	add_child(_pearl)
	var round_it := _omni(Color(1.0, 0.93, 0.8), 17.0, 1.3)
	round_it.position = mid + Vector3(0, 6.0, 0)
	add_child(round_it)
	_build_guide()
	for at in DeepPlaces.ledges(s).slice(0, DeepPlaces.LEDGES):
		var b := CPUParticles3D.new()
		b.mesh = QuadMesh.new()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.albedo_color = Color(0.85, 1.0, 1.0, 0.75)
		mat.albedo_texture = _bubble()
		b.material_override = mat
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.amount = 90
		b.lifetime = 1.1
		b.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		b.emission_sphere_radius = 1.1
		b.direction = Vector3.UP
		b.spread = 5.0
		b.gravity = Vector3.ZERO
		b.initial_velocity_min = 9.0
		b.initial_velocity_max = 14.0
		b.scale_amount_min = 0.12
		b.scale_amount_max = 0.42
		b.emitting = false
		b.position = at
		add_child(b)
		var warm := _omni(Color(1.0, 0.72, 0.42), 9.0, 1.1)
		warm.position = at + Vector3(0, 2.0, 0)
		add_child(warm)
		_bursts.append(b)
	var stand_at: Vector3 = _things.crank
	var post := _shapes([SoftShape.shape(Vector3(0.7, 1.1, 0.7), Vector3(0, 0.5, 0), BRASS, Vector3.ZERO, SoftShape.BLOCK), SoftShape.shape(Vector3(0.9, 0.16, 0.9), Vector3(0, 1.08, 0), DARK, Vector3.ZERO, SoftShape.BLOCK)], 0.3)
	post.position = stand_at
	add_child(post)
	_crank = _shapes([SoftShape.shape(Vector3(0.14, 0.6, 0.14), Vector3(0, 0.2, 0), DARK), SoftShape.shape(Vector3(1.2, 0.14, 0.14), Vector3(0.45, 0.48, 0), DARK), SoftShape.shape(Vector3(0.18, 0.5, 0.18), Vector3(1.0, 0.68, 0), Color("#a8432f"))])
	_crank.position = Vector3(0, 1.1, 0)
	post.add_child(_crank)
	var harbour := DeepPlaces.spot(s, DeepPlaces.HARBOUR)
	_flame = _glow(Color(1.0, 0.86, 0.55), 0.62)
	_flame.position = harbour + Vector3(0, 7.5, 0)
	add_child(_flame)
	_lamp = _omni(Color(1.0, 0.84, 0.6), 34.0, 0.0)
	_lamp.position = _flame.position + Vector3(0, 0.2, 0)
	_lamp.omni_attenuation = 0.8
	add_child(_lamp)
	_bell = Node3D.new()
	_bell.position = DeepPlaces.great_bell(s) + Vector3(0, 5.9, 0)
	add_child(_bell)
	var cast := MeshInstance3D.new()
	cast.mesh = _cast_bell()
	var metal := _paint()
	metal.metallic = 0.4
	metal.roughness = 0.35
	cast.material_override = metal
	_bell.add_child(cast)
	for i in DeepPlaces.COUNT:
		var arm := Node3D.new()
		arm.position = DeepPlaces.great_bell(s) + Vector3(-2.1 + 1.4 * i, 5.95, 0.0)
		add_child(arm)
		var hammer := _shapes([SoftShape.shape(Vector3(0.12, 1.5, 0.12), Vector3(0, -0.75, 0), DARK), SoftShape.shape(Vector3(0.34, 0.34, 0.62), Vector3(0, -1.5, 0), NOTES[i].lerp(BRASS, 0.55), Vector3.ZERO, SoftShape.BLOCK)], 0.3)
		hammer.position.z = 1.45 if i % 2 == 0 else -1.45
		arm.add_child(hammer)
		_hammers.append(arm)
	_streaks = CPUParticles3D.new()
	var thin := BoxMesh.new()
	thin.size = Vector3(0.03, 0.03, 1.5)
	_streaks.mesh = thin
	var pale := StandardMaterial3D.new()
	pale.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pale.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pale.albedo_color = Color(0.6, 0.95, 1.0, 0.4)
	_streaks.material_override = pale
	_streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_streaks.amount = 60
	_streaks.lifetime = 0.9
	_streaks.local_coords = false
	_streaks.particle_flag_align_y = false
	_streaks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_streaks.emission_box_extents = Vector3(9, 5, 9)
	_streaks.direction = Vector3(0, 0, -1)
	_streaks.spread = 2.0
	_streaks.gravity = Vector3.ZERO
	_streaks.initial_velocity_min = 11.0
	_streaks.initial_velocity_max = 15.0
	_streaks.emitting = false
	add_child(_streaks)


## The lantern fish: gold, round and gentle, with a light in it that reaches far.
func _build_guide() -> void:
	_guide = Node3D.new()
	add_child(_guide)
	var gold := Color(1.0, 0.8, 0.42)
	var body := _shapes([SoftShape.shape(Vector3(0.62, 0.72, 1.1), Vector3.ZERO, gold), SoftShape.shape(Vector3(0.5, 0.4, 0.9), Vector3(0, -0.16, -0.02), Color(1.0, 0.95, 0.8)),
		SoftShape.shape(Vector3(0.07, 0.5, 0.6), Vector3(0, 0.44, 0.1), gold.lightened(0.25), Vector3(0.4, 0, 0)), SoftShape.shape(Vector3(0.5, 0.06, 0.3), Vector3(0.42, -0.08, 0.0), gold.lightened(0.25), Vector3(0, -0.5, -0.3)),
		SoftShape.shape(Vector3(0.5, 0.06, 0.3), Vector3(-0.42, -0.08, 0.0), gold.lightened(0.25), Vector3(0, 0.5, 0.3)),
		SoftShape.shape(Vector3(0.16, 0.18, 0.1), Vector3(0.24, 0.12, -0.36), Color(0.1, 0.08, 0.12)), SoftShape.shape(Vector3(0.16, 0.18, 0.1), Vector3(-0.24, 0.12, -0.36), Color(0.1, 0.08, 0.12)),
		SoftShape.shape(Vector3(0.05, 0.05, 0.04), Vector3(0.26, 0.16, -0.41), Color.WHITE), SoftShape.shape(Vector3(0.05, 0.05, 0.04), Vector3(-0.22, 0.16, -0.41), Color.WHITE)])
	var mat := body.material_override as StandardMaterial3D
	mat.emission_enabled = true
	mat.emission = Color(0.9, 0.6, 0.2)
	mat.emission_energy_multiplier = 0.55
	_guide.add_child(body)
	_guide_tail = Node3D.new()
	_guide_tail.position.z = 0.5
	_guide.add_child(_guide_tail)
	var fan := _shapes([SoftShape.shape(Vector3(0.06, 0.8, 0.6), Vector3(0, 0, 0.3), gold.lightened(0.25))])
	fan.material_override = mat
	_guide_tail.add_child(fan)
	_guide_light = _omni(Color(1.0, 0.82, 0.5), 18.0, 3.0)
	_guide_light.position.y = 0.9
	_guide.add_child(_guide_light)


static var _bubble_image: GradientTexture2D

static func _bubble() -> GradientTexture2D:
	if _bubble_image == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.7, 0.86, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0.12), Color(1, 1, 1, 0.2), Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.0)])
		_bubble_image = GradientTexture2D.new()
		_bubble_image.gradient = g
		_bubble_image.fill = GradientTexture2D.FILL_RADIAL
		_bubble_image.fill_from = Vector2(0.5, 0.5)
		_bubble_image.fill_to = Vector2(1.0, 0.5)
		_bubble_image.width = 48
		_bubble_image.height = 48
	return _bubble_image


## The great bell, hanging from the origin.
static func _cast_bell() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var line := PackedVector2Array([Vector2(0.0, -0.3), Vector2(0.5, -0.38), Vector2(0.72, -0.7), Vector2(0.78, -1.5), Vector2(0.95, -2.0), Vector2(1.28, -2.35), Vector2(1.3, -2.5), Vector2(1.12, -2.5), Vector2(0.8, -2.0), Vector2(0.62, -1.2), Vector2(0.0, -0.6)])
	for i in line.size() - 1:
		for k in 24:
			var a := TAU * k / 24
			var b := TAU * (k + 1) / 24
			var slope := line[i + 1] - line[i]
			for v: Array in [[i, a], [i + 1, a], [i, b], [i, b], [i + 1, a], [i + 1, b]]:
				var q := line[v[0]]
				st.set_normal(Vector3(-cos(v[1]) * slope.y, slope.x, -sin(v[1]) * slope.y).normalized())
				st.set_color(BRASS.lightened(0.18) if i in [2, 5] else BRASS if i < 7 else DARK)
				st.add_vertex(Vector3(cos(v[1]) * q.x, q.y, sin(v[1]) * q.x))
	return st.commit()


# --- What moves ---------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	var p: PlayerController = me.call() if me.is_valid() else null
	var near := p != null and Bellhaven.near(sync.world_seed, p.global_position, DRAWN)
	visible = near
	if not near:
		_hint.visible = false
		_streaks.emitting = false
		gloom = 0.0
		return
	var now := sync.now()
	var here := p.global_position
	_move_shells(delta, now)
	_move_guide(delta, p)
	for i in _bursts.size():
		var soon := DeepPlaces.burst_in(i, now)
		_bursts[i].emitting = soon < 0.25
		if soon <= 0.0 and not _blew[i] and here.distance_to(_bursts[i].position) < 40.0:
			BlockEffects.sound(self, _bursts[i].position, CombatSfx.pick("strong"), -2.0).pitch_scale = 0.4
		_blew[i] = soon <= 0.0
	_crank.rotation.y += delta * (2.4 if sync.won.has(DeepPlaces.CHIMNEY) else 0.0)
	var burns := sync.won.has(DeepPlaces.HARBOUR)
	var fought := sync.fighting()
	var bright := 2.6 if burns else 1.7 + 0.5 * sin(_time * 9.0) * sin(_time * 4.3) if fought else 0.0
	_lamp.light_energy = lerpf(_lamp.light_energy, bright, 1.0 - exp(-delta * 3.0))
	_flame.visible = burns or fought
	_flame.scale = Vector3.ONE * (1.0 + 0.07 * sin(_time * 7.0))
	for i in _hammers.size():
		_hammers[i].visible = sync.won.has(i)
		_hammers[i].rotation.x = sin(_time * 7.0 + i * PI) * 0.35 * clampf(_rings, 0.0, 1.0)
	_rings = maxf(_rings - delta * 0.28, 0.0)
	_bell.rotation.x = sin(_time * 3.4) * 0.3 * clampf(_rings, 0.0, 1.0)
	_currents(p, now)
	var what := aimed()
	_hint.visible = what != "" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if what != "":
		_hint.text = Strings.t("salvor.hint.call" if what == "harbour" and sync.won.has(DeepPlaces.HARBOUR) else "tide.hint.%s" % what.get_slice("_", 0))


func _move_shells(delta: float, now: float) -> void:
	_snap = maxf(_snap - delta, 0.0)
	for e: Array in _queue.duplicate():
		e[0] -= delta
		if e[0] <= 0.0:
			_queue.erase(e)
			_sing(e[1])
	for i in _lids.size():
		var open := DeepPlaces.shell_open(i, now) if _snap <= 0.0 else 0.0
		_lids[i].rotation.x = lerpf(_lids[i].rotation.x, 0.06 + 1.05 * open, 1.0 - exp(-delta * 16.0))
		_shine[i] = maxf(_shine[i] - delta * 1.6, 0.0)
		_pearls[i].scale = Vector3.ONE * (1.0 + 0.35 * _shine[i])
		_lights[i].light_energy = 0.7 * open + 2.6 * _shine[i]
	_pearl.position.y = DeepPlaces.spot(sync.world_seed, DeepPlaces.SHELLS).y + 1.7 + 0.08 * sin(_time * 1.6)


func _sing(i: int) -> void:
	_shine[i] = 1.0
	BlockEffects.sound(self, _pearls[i].global_position, StoneSong.ring(i), 4.0)
	(_pearl.material_override as StandardMaterial3D).albedo_color = NOTES[i].lerp(Color.WHITE, 0.35)


func _move_guide(delta: float, p: PlayerController) -> void:
	var over := sync.won.has(DeepPlaces.KELP)
	var led := DeepPlaces.path_long(sync.world_seed) if over else sync.led
	var to := DeepPlaces.guide_at(sync.world_seed, led)
	if over:  # (home: round and round over its shrine)
		to = DeepPlaces.spot(sync.world_seed, DeepPlaces.KELP) + Vector3(cos(_time * 0.5) * 2.6, 2.4 + 0.4 * sin(_time), sin(_time * 0.5) * 2.6)
	to.y += 0.25 * sin(_time * 1.4)
	var was := _guide.position
	_guide.position = to if was.distance_to(to) > 25.0 else was.lerp(to, 1.0 - exp(-delta * 5.0))
	var goes := _guide.position - was
	if goes.length() > 0.004:
		_guide.rotation.y = lerp_angle(_guide.rotation.y, atan2(-goes.x, -goes.z), 1.0 - exp(-delta * 4.0))
	elif p.global_position.distance_to(to) < 20.0:  # (it looks round for whoever follows)
		var off := p.global_position - to
		_guide.rotation.y = lerp_angle(_guide.rotation.y, atan2(-off.x, -off.z), 1.0 - exp(-delta * 2.0))
	_guide_tail.rotation.y = sin(_time * (16.0 if sync.shy > 0.0 else 5.0)) * 0.5
	_guide_light.light_energy = lerpf(_guide_light.light_energy, 0.35 if sync.shy > 0.0 else 3.0, 1.0 - exp(-delta * 5.0))
	var c := DeepPlaces.site(sync.world_seed, DeepPlaces.KELP)
	var way := Vector2(DeepPlaces.way(DeepPlaces.KELP))
	var from := Vector2(c) - way * 22.0
	var near := Geometry2D.get_closest_point_to_segment(Vector2(p.global_position.x, p.global_position.z), from, Vector2(c)).distance_to(Vector2(p.global_position.x, p.global_position.z))
	var dark := (1.0 - smoothstep(12.0, 24.0, near)) * (1.0 - smoothstep(-16.0, -6.0, p.global_position.y)) * (0.35 if over else 1.0)
	gloom = move_toward(gloom, dark if not Bellhaven.in_dome(sync.world_seed, p.global_position + Vector3.UP) else 0.0, delta * 0.6)


func _currents(p: PlayerController, now: float) -> void:
	var goes := DeepPlaces.current(sync.world_seed, now + 0.4, p.global_position, DeepPlaces.guide_at(sync.world_seed, sync.led)) if not sync.won.has(DeepPlaces.KELP) else Vector3.ZERO
	if goes == Vector3.ZERO and not sync.won.has(DeepPlaces.CHIMNEY):
		goes = DeepPlaces.rush(sync.world_seed, now, p.global_position)
	_streaks.emitting = goes.length() > 2.0
	if _streaks.emitting:
		_streaks.position = p.global_position - goes.normalized() * 4.0
		_streaks.look_at(_streaks.position + goes, Vector3.UP if absf(goes.normalized().y) < 0.95 else Vector3.RIGHT)


func _on_note(what: String, n: int) -> void:
	if not visible:
		return
	match what:
		"note":
			_sing(n)
		"wrong":
			_snap = TideSync.HUSH
			_queue.clear()
			for i in _pearls.size():
				BlockEffects.sound(self, _pearls[i].global_position, CombatSfx.pick("block"), -4.0).pitch_scale = 0.6 + 0.05 * i
		"tune":
			_queue.clear()
			var tune := TideSync.tune(sync.world_seed)
			for i in tune.size():
				_queue.append([0.1 + i * StoneSong.BEAT, tune[i]])
		"bell":
			_rings = 1.6
			for i in 4:
				var ring := BlockEffects.sound(self, _bell.global_position, StoneSong.ring(i), 9.0)
				ring.pitch_scale = 0.34


func _on_won(i: int) -> void:
	if visible:
		var at := DeepPlaces.spot(sync.world_seed, i) + Vector3(0, 2.0 if i != DeepPlaces.CHIMNEY else DeepPlaces.HIGHER * DeepPlaces.LEDGES + 1.0, 0)
		BlockEffects.burst(self, at, NOTES[i], 110, 9.0, 0.12, 0.6, true)
		BlockEffects.sound(self, at, StoneSong.ring(i), 9.0).pitch_scale = 0.5


# --- The mouse ----------------------------------------------------------------------------------------

## The thing in reach that the player here looks at, or "".
func aimed() -> String:
	var p: PlayerController = me.call() if me.is_valid() else null
	if p == null or p.riding or not visible:
		return ""
	var best := ""
	var most := 0.78
	for what: String in _things:
		var at: Vector3 = _things[what]
		if at.distance_to(p.global_position) > TideSync.REACH or not sync.in_use(what):
			continue
		var to := (at + Vector3(0, 1.1, 0) - p.head.global_position).normalized()
		if what == "great":  # (it hangs overhead)
			to = (at + Vector3(0, 3.8, 0) - p.head.global_position).normalized()
		if to.dot(-p.head.global_basis.z) > most:
			most = to.dot(-p.head.global_basis.z)
			best = what
	return best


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
