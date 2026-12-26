class_name ShadowView
extends Node3D
## What you see of the gloomwisps (S4-15), from ShadowSync.shown: a few soft dark puffs that swirl
## around each other with two pale eyes, bobbing gently; they fade in out of the dark and fade away
## with a few pale motes when driven off. No blood, no bodies.
##
## A left click with a gloomwisp in reach ahead is a swing at it (ShadowSync.request_drive_off)
## instead of breaking the block behind it.

const PUFFS := 5
const COLOR := Color(0.06, 0.04, 0.1)
const EYES := Color(0.75, 0.85, 1.0)
## The faint haze around each one, so its shape shows against the night sky and ground.
const HAZE := Color(0.32, 0.24, 0.5)
const HAZE_ALPHA := 0.32
## S13-5: a stillshade's eyes, and a flit's; and how large a flit is.
const STILL_EYES := Color(1.0, 0.95, 0.72)
const FLIT_EYES := Color(1.0, 0.5, 0.3)
const FLIT_SIZE := 0.42
const STILL_HAZE := Color(0.55, 0.5, 0.78)
const STILL_HAZE_ALPHA := 0.6

var sync: ShadowSync
## Callable() -> Camera3D or null.
var camera: Callable
## Optional: Callable() -> Camera3D or null: the player's eyes, to swing from (S8-15); null: they cannot aim now.
var eyes: Callable

var _bodies: Dictionary = {}  # id -> Node3D
var _time := 0.0
var _puff_tex: Texture2D


func setup(p_sync: ShadowSync, p_camera: Callable) -> void:
	sync = p_sync
	camera = p_camera
	_puff_tex = MistBanks._soft()


func _process(delta: float) -> void:
	if sync == null:
		return
	_time += delta
	for id: int in _bodies.keys():
		if not sync.shown.has(id):
			(_bodies[id] as Node3D).queue_free()
			_bodies.erase(id)
	for id: int in sync.shown:
		var s: Dictionary = sync.shown[id]
		var b: Node3D = _bodies.get(id)
		if b == null:
			b = make_body(str(s.get("kind", "")))
			b.position = s.pos
			add_child(b)
			_bodies[id] = b
		var was_fading: bool = b.get_meta("fading", false)
		if s.fading and not was_fading:
			_motes(b.global_position)
		b.set_meta("fading", s.fading)
		b.position = b.position.lerp(s.pos, minf(delta * 8.0, 1.0))
		_animate(b, float(s.alpha), id)


## A gloomwisp: dark puffs and two eyes; or another `kind` of them (ShadowRules.KINDS).
func make_body(kind := "") -> Node3D:
	var root := Node3D.new()
	root.set_meta("kind", kind)
	var small := FLIT_SIZE if kind == ShadowRules.FLIT else 1.0
	for i in PUFFS:
		var q := MeshInstance3D.new()
		q.name = "Puff%d" % i
		var m := QuadMesh.new()
		m.size = Vector2(2.4, 2.4) if i == 0 else Vector2(1.5, 1.5) * (1.0 - 0.1 * i)
		if kind == ShadowRules.STILLSHADE:  # (tall and thin, broadest at the shoulders)
			m.size = Vector2(2.7, 4.6) if i == 0 else Vector2([1.0, 1.15, 1.0, 0.75][i - 1], 1.35)
		m.size *= small
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.albedo_texture = _puff_tex
		mat.albedo_color = COLOR if i > 0 else STILL_HAZE if kind == ShadowRules.STILLSHADE else HAZE
		if i == 0:
			mat.render_priority = -1  # behind the dark puffs
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.material = mat
		q.mesh = m
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(q)
	for side: float in [-1.0, 1.0]:
		var e := MeshInstance3D.new()
		e.name = "Eye" if side < 0 else "Eye2"
		var sm := SphereMesh.new()
		sm.radius = 0.055 * (1.35 if kind == ShadowRules.STILLSHADE else 0.7 if kind == ShadowRules.FLIT else 1.0)
		sm.height = sm.radius * 2.0
		sm.radial_segments = 8
		sm.rings = 4
		var em := StandardMaterial3D.new()
		em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		em.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		em.albedo_color = STILL_EYES if kind == ShadowRules.STILLSHADE else FLIT_EYES if kind == ShadowRules.FLIT else EYES
		sm.material = em
		e.mesh = sm
		e.set_meta("side", side)
		root.add_child(e)
	return root


func _animate(b: Node3D, alpha: float, id: int) -> void:
	var t := _time + id * 1.7
	var cam: Camera3D = camera.call() if camera.is_valid() else null
	var face := Vector3.FORWARD
	if cam != null:
		var to := cam.global_position - b.global_position
		to.y = 0
		if to.length() > 0.01:
			face = to.normalized()
	var right := face.cross(Vector3.UP).normalized()
	var kind := str(b.get_meta("kind", ""))
	var small := FLIT_SIZE if kind == ShadowRules.FLIT else 1.0
	for c: Node in b.get_children():
		var mi := c as MeshInstance3D
		if c.name.begins_with("Puff"):
			var i := int(str(c.name).substr(4))
			var a := t * (0.9 + 0.15 * i) + i * TAU / PUFFS
			mi.position = Vector3(0, 0.25, 0) if i == 0 else Vector3(cos(a) * 0.35, sin(t * 1.3 + i) * 0.18 + 0.1 * i, sin(a) * 0.35) * small
			if kind == ShadowRules.STILLSHADE:
				mi.position = Vector3(0, 0.4, 0) if i == 0 else Vector3(sin(t * 0.7 + i) * 0.03, [1.45, 0.75, 0.0, -0.7][i - 1], 0)
			var pa := (STILL_HAZE_ALPHA if kind == ShadowRules.STILLSHADE else HAZE_ALPHA) * (0.85 + 0.15 * sin(t * 2.3)) if i == 0 else 0.9
			(mi.mesh.surface_get_material(0) as StandardMaterial3D).albedo_color.a = pa * alpha
		else:
			var side: float = c.get_meta("side")
			mi.position = face * 0.45 - right * side * 0.16 + Vector3(0, 0.25 + sin(t * 1.3) * 0.18, 0)
			if kind != "":
				mi.position = face * 0.42 - right * side * 0.13 + Vector3(0, 1.5, 0) if kind == ShadowRules.STILLSHADE else (face * 0.4 - right * side * 0.17 + Vector3(0, 0.25, 0)) * small
			(mi.mesh.surface_get_material(0) as StandardMaterial3D).albedo_color.a = alpha
	b.position.y += sin(t * 2.0) * 0.002


## A few pale motes rising where a gloomwisp is driven off.
func _motes(at: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 20
	p.lifetime = 1.2
	p.explosiveness = 0.8
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.6
	p.gravity = Vector3(0, 0.4, 0)
	var m := SphereMesh.new()
	m.radius = 0.04
	m.height = 0.08
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.95, 0.93, 0.8)
	m.material = mat
	p.mesh = m
	p.position = at  # before it is added: that is when the particles start
	add_child(p)
	p.global_position = at
	p.emitting = true
	p.finished.connect(p.queue_free)


func _input(event: InputEvent) -> void:
	if sync == null or not (event is InputEventMouseButton) or not event.pressed \
			or event.button_index != MOUSE_BUTTON_LEFT or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var cam: Camera3D = eyes.call() if eyes.is_valid() else (camera.call() if camera.is_valid() else null)
	if cam == null:
		return
	var forward := -cam.global_transform.basis.z
	var id := sync.swing_target(cam.global_position, forward)
	if id >= 0:
		sync.request_drive_off(id, forward)
		get_viewport().set_input_as_handled()  # a swing, not a dig
