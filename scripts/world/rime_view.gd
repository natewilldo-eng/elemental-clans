class_name RimeView
extends Node3D
## S25-3: the top of Hoarfell while the Rimewarden is there (RimeSync), besides herself and her giant (RimeBody, drawn by CombatView): the slabs of ice in
## the air, which also carry the player here, her lances, the avalanche, what she says, how she leaves; the beacon once it burns; and right click.

const HEARD := 150.0
const WARN := Color(1.0, 0.62, 0.3)
const FLAME := Color(1.0, 0.72, 0.34)
const LUMPS := 330
## How wide the avalanche is, to each side.
const WIDE := 27.0

var sync: RimeSync
var me: Callable
var swing: Callable

var _slabs: Array[Node3D] = []
var _slab_mats: Array[StandardMaterial3D] = []
var _bodies: Array[StaticBody3D] = []
var _how: Array[int] = []
var _since: Array[float] = []
var _lumps: MultiMeshInstance3D
var _dust: CPUParticles3D
var _rumble := AudioStreamPlayer.new()
var _line: MeshInstance3D
var _line_mat := StandardMaterial3D.new()
var _aimed := Vector3.INF
var _aimed_by := 0
var _aimed_left := 0.0
var _spear: MeshInstance3D
var _spear_left := 0.0
var _burns: Node3D
var _tongues: Array[Node3D] = []
var _beams: Node3D
var _glow: OmniLight3D
var _wave: MeshInstance3D
var _wave_t := 99.0
var _bright := 0.0
var _leaves: Node3D
var _leaves_t := 0.0
var _leaves_way := Vector3.FORWARD
var _time := 0.0
var _layer := CanvasLayer.new()
var _hers := Label.new()
var _hers_left := 0.0
var _hint := Label.new()
var _last_seen := Vector3.INF

static var _puff: GradientTexture2D


## A soft white puff.
static func puff() -> GradientTexture2D:
	if _puff == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0.0)])
		_puff = GradientTexture2D.new()
		_puff.gradient = g
		_puff.fill = GradientTexture2D.FILL_RADIAL
		_puff.fill_from = Vector2(0.5, 0.5)
		_puff.fill_to = Vector2(1.0, 0.5)
		_puff.width = 64
		_puff.height = 64
	return _puff


func setup(p_sync: RimeSync) -> void:
	sync = p_sync
	if not Hoarfell.exists():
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
	_rumble.pitch_scale = 0.42
	_rumble.volume_db = -60.0
	add_child(_rumble)
	_build_slabs()
	_build_snow()
	_build_lance()
	_build_flame()
	sync.told.connect(_says)
	sync.slab_changed.connect(_on_slab)
	sync.combat.happened.connect(_on_events)
	_bright = 1.0 if sync.lit else 0.0


# --- What it is made of ---------------------------------------------------------------------------------

func _build_slabs() -> void:
	var h := Rimewarden.SLAB
	for i in sync.spots.size():
		var n := Node3D.new()
		n.position = sync.spots[i]
		n.visible = false
		add_child(n)
		var ice: Array = [FrostBody._s(Vector3(h.x, h.y * 0.8, h.z), Vector3(0, -h.y * 0.55, 0), FrostBody.DEEP_ICE.lightened(0.24), Vector3.ZERO, Vector2(0.2, 0.3), 1.0, 0.86)]
		for k in 9:
			var a := k * 2.4 + i
			var off := Vector2.from_angle(a) * (0.5 + 0.26 * k)
			ice.append(FrostBody._s(Vector3(0.7, 0.9 + 0.35 * ((k * 5 + i) % 4), 0.7), Vector3(clampf(off.x, -2.3, 2.3), -h.y - 0.25 - 0.12 * ((k * 5 + i) % 4), clampf(off.y, -2.3, 2.3)), FrostBody.ICE.lightened(0.05 * (k % 4)), Vector3(0.15 * sin(a), a, 0.15 * cos(a)), SoftShape.BLOCK, 1.0, 0.12))
		var body := FrostBody._part(ice, true)
		var mat := FrostBody.skin(true).duplicate() as StandardMaterial3D
		body.material_override = mat
		n.add_child(body)
		_slab_mats.append(mat)
		var snow: Array = [FrostBody._s(Vector3(h.x - 0.15, 0.36, h.z - 0.15), Vector3(0, -0.17, 0), FrostBody.SNOW, Vector3.ZERO, Vector2(0.25, 0.6))]
		n.add_child(FrostBody._part(snow))
		_slabs.append(n)
		var stop := StaticBody3D.new()
		var c := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = h
		c.shape = box
		c.disabled = true
		stop.add_child(c)
		stop.position = sync.spots[i] - Vector3(0, h.y / 2.0, 0)
		add_child(stop)
		_bodies.append(stop)
		_how.append(Rimewarden.FALLEN)
		_since.append(99.0)


func _build_snow() -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = SoftShape.mesh([FrostBody._s(Vector3(1.0, 0.85, 1.0), Vector3.ZERO, FrostBody.SNOW), FrostBody._s(Vector3(0.6, 0.55, 0.6), Vector3(0.4, 0.2, 0.1), FrostBody.SNOW.lerp(FrostBody.SHADE, 0.3))])
	many.instance_count = LUMPS
	_lumps = MultiMeshInstance3D.new()
	_lumps.multimesh = many
	_lumps.material_override = FrostBody.skin(false)
	_lumps.custom_aabb = AABB(Vector3(-50, -30, -50), Vector3(100, 60, 100))
	_lumps.visible = false
	add_child(_lumps)
	_dust = CPUParticles3D.new()
	_dust.amount = 170
	_dust.lifetime = 1.5
	_dust.local_coords = false
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust.emission_box_extents = Vector3(WIDE * 0.9, 1.6, 3.0)
	_dust.direction = Vector3(0, 0.7, -1)
	_dust.spread = 30.0
	_dust.gravity = Vector3(0, -0.5, 0)
	_dust.initial_velocity_min = 5.0
	_dust.initial_velocity_max = 13.0
	_dust.scale_amount_min = 1.5
	_dust.scale_amount_max = 4.0
	var q := QuadMesh.new()
	q.size = Vector2(1.5, 1.5)
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	white.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	white.albedo_color = Color(0.93, 0.96, 1.0, 0.3)
	white.albedo_texture = puff()
	q.material = white
	_dust.mesh = q
	_dust.emitting = false
	add_child(_dust)


func _build_lance() -> void:
	_line = MeshInstance3D.new()
	var bar := BoxMesh.new()
	bar.size = Vector3(0.09, 0.09, 1.0)
	_line.mesh = bar
	_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_line.material_override = _line_mat
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_line.visible = false
	add_child(_line)
	_spear = MeshInstance3D.new()
	var ice := BoxMesh.new()
	ice.size = Vector3(0.28, 0.28, 1.0)
	_spear.mesh = ice
	var cold := StandardMaterial3D.new()
	cold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cold.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cold.albedo_color = Color(0.75, 0.95, 1.0, 0.9)
	_spear.material_override = cold
	_spear.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spear.visible = false
	add_child(_spear)


func _build_flame() -> void:
	_burns = Node3D.new()
	_burns.position = RimeSync.middle(sync.world_seed) + Vector3(0, 13.0, 0)
	_burns.visible = false
	add_child(_burns)
	for part: Array in [[Color(1.0, 0.44, 0.12, 0.5), 1.5], [Color(1.0, 0.7, 0.22, 0.8), 1.1], [Color(1.0, 0.95, 0.7, 1.0), 0.65]]:
		var t := MeshInstance3D.new()
		t.mesh = SoftShape.mesh([FrostBody._s(Vector3(1.9, 3.6, 1.9) * float(part[1]), Vector3(0, 1.5 * float(part[1]), 0), Color.WHITE, Vector3.ZERO, SoftShape.BALL, 0.1, 1.0)])
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = part[0]
		mat.render_priority = int(4.0 - 2.0 * float(part[1]))
		mat.disable_fog = true
		t.material_override = mat
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_burns.add_child(t)
		_tongues.append(t)
	_glow = OmniLight3D.new()
	_glow.light_color = FLAME
	_glow.omni_range = 46.0
	_glow.position.y = 3.0
	_burns.add_child(_glow)
	_beams = Node3D.new()
	_beams.position.y = 1.6
	_burns.add_child(_beams)
	for k in 2:
		var beam := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.bottom_radius = 0.9
		cone.top_radius = 11.0
		cone.height = 190.0
		cone.cap_top = false
		cone.cap_bottom = false
		cone.radial_segments = 24
		beam.mesh = cone
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://scripts/world/spire_beam.gdshader")
		mat.set_shader_parameter("strength", 0.6)
		beam.material_override = mat
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.basis = Basis(Vector3.UP, PI * k) * Basis(Vector3.RIGHT, PI / 2.0)
		beam.position = beam.basis * Vector3(0, 95.0, 0)
		_beams.add_child(beam)
	_wave = MeshInstance3D.new()  # (the warmth, on its way down the mountain)
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	_wave.mesh = ball
	var warm := StandardMaterial3D.new()
	warm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	warm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	warm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	warm.cull_mode = BaseMaterial3D.CULL_DISABLED
	warm.albedo_color = Color(1.0, 0.66, 0.28, 0.25)
	_wave.material_override = warm
	_wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wave.visible = false
	add_child(_wave)


# --- What moves ---------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	_hers_left -= delta
	_hers.visible = _hers_left > 0.0
	_hers.modulate.a = clampf(_hers_left * 2.0, 0.0, 1.0)
	_show_slabs(delta)
	_show_surge(delta)
	_show_lance(delta)
	_show_flame(delta)
	_go_away(delta)
	for s: Dictionary in sync.combat.shown.values():
		if s.kind in [Rimewarden.KIND, Rimewarden.GIANT]:
			_last_seen = s.pos
	var what := aimed()
	_hint.visible = what != "" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if what != "":
		_hint.text = Strings.t("rime.hint.%s" % what)


func _show_slabs(delta: float) -> void:
	for i in _slabs.size():
		var how: int = sync.slabs[i] if i < sync.slabs.size() else Rimewarden.FALLEN
		_since[i] += delta
		if how != _how[i]:
			_how[i] = how
			_since[i] = 0.0
			(_bodies[i].get_child(0) as CollisionShape3D).set_deferred("disabled", how == Rimewarden.FALLEN)
		var t := _since[i]
		var n := _slabs[i]
		var at := sync.spots[i]
		n.visible = how != Rimewarden.FALLEN or t < 2.2
		if not n.visible:
			continue
		match how:
			Rimewarden.WHOLE_NOW:
				var up := smoothstep(0.0, 0.8, t)
				n.scale = Vector3.ONE * lerpf(0.05, 1.0, up)
				n.position = at + Vector3(0, -6.0 * (1.0 - up), 0)
				n.rotation = Vector3.ZERO
				_slab_mats[i].emission = Color(0.05, 0.14, 0.22)
				_slab_mats[i].albedo_color = Color.WHITE
			Rimewarden.CRACKING:
				n.position = at + Vector3(sin(_time * 57.0), sin(_time * 71.0) * 0.4, sin(_time * 63.0)) * 0.055 * minf(1.0 + t, 2.4)
				var hot := 0.65 + 0.35 * sin(_time * 24.0)
				_slab_mats[i].emission = Color(0.8, 0.26, 0.03) * hot
				_slab_mats[i].albedo_color = Color(1.0, 0.55, 0.3)
				if int(t * 7.0) != int((t - delta) * 7.0):
					BlockEffects.burst(self, at - Vector3(0, 1.0, 0) + Vector3(randf() - 0.5, 0, randf() - 0.5) * 5.0, FrostBody.ICE, 8, 3.0, 0.1, 0.8)
			_:
				n.position = at - Vector3(0, 9.0 * t * t, 0)
				n.rotation = Vector3(0.6 * t, 0, 0.45 * t)


func _on_slab(i: int, how: int) -> void:
	if not _near() or i >= sync.spots.size():
		return
	var at := sync.spots[i]
	match how:
		Rimewarden.CRACKING:
			BlockEffects.sound(self, at, CombatSfx.pick("glance"), 6.0).pitch_scale = 0.55
		Rimewarden.FALLEN:
			BlockEffects.burst(self, at, FrostBody.ICE, 50, 8.0, 0.2, 0.8)
			BlockEffects.sound(self, at, CombatSfx.pick("shatter"), 4.0).pitch_scale = 0.7


func _show_surge(delta: float) -> void:
	var it := {}
	for s: Dictionary in sync.combat.shown.values():
		if s.kind == Rimewarden.KIND and s.act == "surge":
			it = s
	_lumps.visible = not it.is_empty()
	var loud := 0.0
	if not it.is_empty():
		var t: float = it.t + sync.combat._silent
		var way := Vector3(sin(it.yaw), 0, cos(it.yaw))
		var side := way.cross(Vector3.UP)
		var mid := RimeSync.middle(sync.world_seed)
		var front := Rimewarden.front_of(t)
		var rises := smoothstep(0.3, Rimewarden.SURGE_AT, t)
		var ends := 1.0 - smoothstep(Rimewarden.SURGE - 1.0, Rimewarden.SURGE, t)
		loud = smoothstep(0.0, 1.4, t) * ends
		_lumps.position = mid
		front = maxf(front, Rimewarden.SURGE_FROM)
		for i in LUMPS:
			var u := fposmod(i * 0.61803, 1.0)
			var v := fposmod(i * 0.75488, 1.0)
			var w := fposmod(i * 0.56984, 1.0)
			var back := v * Rimewarden.SURGE_DEEP
			var across := (u - 0.5) * 2.0 * WIDE
			var along := front - back - 0.06 * absf(across)
			var high := Rimewarden.SURGE_HIGH * (1.0 - 0.5 * v) * (0.6 + 0.6 * w)
			var y := high * absf(sin(_time * (2.5 + 2.0 * w) + i)) - 9.0 * (1.0 - rises)
			var out := Vector2(across, along).length()
			if out > Hoarfell.EDGES[3]:  # (over the edge, and down)
				y -= 0.09 * pow(out - Hoarfell.EDGES[3], 2.0) * (1.0 if along > 0.0 else 0.4)
			var size := (1.8 + 2.3 * w) * ends
			_lumps.multimesh.set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(_time * (3.0 + 3.0 * u), i, 0)).scaled(Vector3.ONE * maxf(size, 0.01)), side * across + way * along + Vector3(0, y, 0)))
		_dust.position = mid + way * (front - 2.0) + Vector3(0, 1.5 - 7.0 * (1.0 - rises), 0)
		_dust.look_at(_dust.position + way, Vector3.UP)
	_dust.emitting = loud > 0.2
	if loud > 0.01 and not _rumble.playing:
		_rumble.play()
	elif loud <= 0.0 and _rumble.volume_db < -45.0:
		_rumble.stop()
	_rumble.volume_db = lerpf(_rumble.volume_db, linear_to_db(maxf(loud, 0.001)) + 8.0, 1.0 - exp(-delta * 5.0))


func _show_lance(delta: float) -> void:
	_aimed_left -= delta
	_spear_left -= delta
	_spear.visible = _spear_left > 0.0
	if _spear.visible:
		((_spear.material_override) as StandardMaterial3D).albedo_color.a = clampf(_spear_left / 0.25, 0.0, 1.0)
	var she: Variant = sync.combat.shown.get(_aimed_by)
	_line.visible = _aimed_left > 0.0 and she is Dictionary and she.act == "lance"
	if _line.visible:
		var from: Vector3 = (she.pos as Vector3) + Vector3(0, 1.5, 0)
		_between(_line, from, from + from.direction_to(_aimed) * maxf(from.distance_to(_aimed) + 3.0, 1.0))
		_line_mat.albedo_color = Color(WARN, 0.55 + 0.4 * sin(_time * 34.0))


static func _between(n: Node3D, from: Vector3, to: Vector3) -> void:
	var way := from.direction_to(to)
	if way == Vector3.ZERO:
		return
	n.position = (from + to) * 0.5
	n.basis = Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.98 else Vector3.RIGHT) * Basis.from_scale(Vector3(1, 1, from.distance_to(to)))


func _show_flame(delta: float) -> void:
	_bright = move_toward(_bright, 1.0 if sync.lit else 0.0, delta * 0.4)
	var cam := get_viewport().get_camera_3d()
	_burns.visible = _bright > 0.0 and cam != null and cam.global_position.distance_to(_burns.position) < 700.0
	if _burns.visible:
		for i in _tongues.size():
			var beat := 1.0 + 0.09 * sin(_time * (9.0 + 4.0 * i) + i)
			_tongues[i].scale = Vector3(2.0 - beat, beat, 2.0 - beat) * maxf(_bright, 0.01)
			_tongues[i].rotation = Vector3(0.05 * sin(_time * 5.0 + i), _time * (1.0 + i), 0.05 * sin(_time * 7.0))
		_beams.rotation.y += delta * 0.35
		_beams.visible = _bright > 0.6
		_glow.light_energy = 3.2 * _bright * (1.0 + 0.06 * sin(_time * 11.0))
	_wave_t += delta
	_wave.visible = _wave_t < 6.0
	if _wave.visible:
		_wave.position = _burns.position
		_wave.scale = Vector3.ONE * (1.0 + 120.0 * smoothstep(0.0, 6.0, _wave_t))
		(_wave.material_override as StandardMaterial3D).albedo_color.a = 0.3 * (1.0 - _wave_t / 6.0)


func _near() -> bool:
	var p: PlayerController = me.call() if me.is_valid() else null
	return p != null and p.global_position.distance_to(RimeSync.middle(sync.world_seed)) < HEARD


func _on_events(events: Array) -> void:
	for e: Array in events:
		var at: Vector3 = e[2]
		match str(e[0]):
			"points":
				_aimed = at
				_aimed_by = e[1]
				_aimed_left = 0.7
			"lanced":
				var she: Variant = sync.combat.shown.get(e[1])
				_aimed_left = 0.0
				if she is Dictionary:
					_between(_spear, (she.pos as Vector3) + Vector3(0, 1.5, 0), at)
					_spear_left = 0.35
				BlockEffects.burst(self, at, FrostBody.ICE, 26, 7.0, 0.13, 0.7)
				BlockEffects.sound(self, at, CombatSfx.pick("shatter"), 3.0).pitch_scale = 1.3
			"lance", "nova", "hurl", "slam", "sweep":
				BlockEffects.sound(self, at + Vector3(0, 2, 0), CombatSfx.pick("charge" if e[0] != "lance" else "warn"), 4.0).pitch_scale = 0.7 if e[0] in ["hurl", "slam", "sweep"] else 1.0
			"breath":
				BlockEffects.sound(self, at + Vector3(0, 4, 0), CombatSfx.pick("gulp"), 5.0).pitch_scale = 0.7
			"surge":
				BlockEffects.sound(self, at, CombatSfx.pick("crack"), 10.0).pitch_scale = 0.4
			"leap":
				BlockEffects.burst(self, at, FrostBody.SNOW, 20, 5.0, 0.1, 0.6)
				BlockEffects.sound(self, at, CombatSfx.pick("strong"), 0.0)
			"alights":
				BlockEffects.burst(self, at, FrostBody.SNOW, 26, 5.0, 0.12, 0.5)
				BlockEffects.sound(self, at, CombatSfx.pick("stick"), 3.0).pitch_scale = 0.6
			"swept":
				BlockEffects.burst(self, at + Vector3(0, 2.0, 0), FrostBody.SNOW, 90, 17.0, 0.14, 0.9)
				BlockEffects.sound(self, at, CombatSfx.pick("strong"), 9.0).pitch_scale = 0.5
			"topple":
				BlockEffects.burst(self, at + Vector3(0, 0.6, 0), FrostBody.SNOW, 140, 13.0, 0.2, 0.9)
				BlockEffects.sound(self, at, CombatSfx.pick("boom"), 9.0).pitch_scale = 0.6
			"fling":
				BlockEffects.sound(self, at, CombatSfx.pick("strong"), 6.0).pitch_scale = 0.7


# --- What she says ------------------------------------------------------------------------------------------

func _says(what: String) -> void:
	if what == "lit":
		_wave_t = 0.0
		if _near():
			var at := _burns.position
			for k in 5:
				BlockEffects.burst(self, at + Vector3(0, k, 0), FLAME, 90, 16.0, 0.14, 1.0, true)
				BlockEffects.sound(self, at, StoneSong.ring(k), 9.0).pitch_scale = 0.5
		return
	if not _near():
		return
	_hers.text = Strings.t("rime.she.%s" % what)
	_hers_left = 6.5
	if what in ["beaten", "peace"]:
		_leave()


## In the end she goes: over the edge on a slip of ice, down to the sea, without looking back.
func _leave() -> void:
	if _leaves != null:
		_leaves.queue_free()
	_leaves = RimeBody.make_her()
	_leaves.add_child(FrostBody._part([FrostBody._s(Vector3(0.8, 0.14, 2.0), Vector3(0, 0.02, 0), FrostBody.ICE, Vector3.ZERO, SoftShape.CUSHION)], true))
	add_child(_leaves)
	var mid := RimeSync.middle(sync.world_seed)
	var from := _last_seen if _last_seen.is_finite() and Hoarfell.near(sync.world_seed, _last_seen, Hoarfell.EDGES[3]) else mid + Vector3(7, 0, 0)
	_leaves.position = Vector3(from.x, Hoarfell.TOP + 0.1, from.z)
	_leaves_way = CrystalFight._flat(from - mid).normalized() if CrystalFight._flat(from - mid).length() > 1.0 else Vector3.RIGHT
	_leaves.rotation.y = atan2(-_leaves_way.x, -_leaves_way.z)
	_leaves_t = 0.0


func _go_away(delta: float) -> void:
	if _leaves == null:
		return
	_leaves_t += delta
	var t := _leaves_t - 3.0  # (she stands a while first)
	if t > 0.0:
		_leaves.position += _leaves_way * minf(4.0 * t, 17.0) * delta
		var over := Vector2(_leaves.position.x, _leaves.position.z).distance_to(Hoarfell.center(sync.world_seed)) - Hoarfell.EDGES[3]
		if over > 0.0:
			_leaves.position.y -= (6.0 + over * 0.35) * delta
			_leaves.rotation.x = lerpf(_leaves.rotation.x, -0.35, delta)
		if int(t * 9.0) != int((t - delta) * 9.0):
			BlockEffects.burst(self, _leaves.position, FrostBody.SNOW, 9, 3.0, 0.1, 0.6)
	if _leaves_t > 11.0:
		_leaves.queue_free()
		_leaves = null


# --- The mouse ------------------------------------------------------------------------------------------------

## What a right click on the beacon would do for the player here, who looks at it: "call", "light", "again", or "".
func aimed() -> String:
	var what := sync.use_now()
	var p: PlayerController = me.call() if me.is_valid() and what != "" else null
	if p == null or p.riding or p.hook != Vector3.ZERO:
		return ""
	var at := FrostTrials.beacon(sync.world_seed)
	var to := at + Vector3(0, 1.2, 0) - p.head.global_position
	return what if at.distance_to(p.global_position) < RimeSync.REACH and to.normalized().dot(-p.head.global_basis.z) > 0.7 else ""


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED) or aimed() == "":
		return
	sync.request_use()
	if swing.is_valid():
		swing.call()
	get_viewport().set_input_as_handled()
