class_name BaronView
extends Node3D
## S20-5: the Sky Baron's evening as you see and hear it (BaronSync.fight): the airship Black Kestrel, its engines, hawks and searchlight, the
## flares, him on his kite, what he says, and the letters that come down like snow; and right click, which fires a flare.

const HIS_COLOUR := Color(0.95, 0.62, 0.55)
const HEARD := 260.0
const LETTERS := 220
const HULL := Color("#201d26")
const TRIM := Color("#7d2230")
const BRASS := Color("#b98f45")

var sync: BaronSync
var bodies: Callable
var swing: Callable
## Callable() -> bool: the player here is busy with something else (a panel, sleeping).
var kept: Callable

var _body: Node3D
var _glow: Array[StandardMaterial3D] = []
var _props: Array[Node3D] = []
var _smoke: Array[CPUParticles3D] = []
var _hawks: Array[Node3D] = []
var _flares: Array[Node3D] = []
var _cone: MeshInstance3D
var _man: Node3D
var _letters: MultiMeshInstance3D
var _letters_t := -1.0
var _hum: AudioStreamPlayer3D
var _dark: Array[Node3D] = []
var _layer := CanvasLayer.new()
var _his := Label.new()
var _his_left := 0.0
var _hint := Label.new()
var _act := ""
var _out := 0
var _were: Array[int] = [0, 0, 0, 0, 0]
var _said := 0
var _time := 0.0
var _hint_left := 0.0
static var _pop: AudioStreamWAV


func setup(p_sync: BaronSync) -> void:
	sync = p_sync
	_layer.layer = 4
	add_child(_layer)
	for l: Label in [_his, _hint]:
		HeartView._words_look(l)
		l.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_layer.add_child(l)
		l.visible = false
	_his.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_his.offset_top = 216
	_his.add_theme_color_override("font_color", HIS_COLOUR)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hint.offset_top = 105
	_hint.add_theme_font_size_override("font_size", 18)


func _me() -> PlayerController:
	return (bodies.call() as Dictionary).get(sync.local_peer) as PlayerController if bodies.is_valid() else null


func _process(delta: float) -> void:
	_time += delta
	_his_left -= delta
	_his.visible = _his_left > 0.0
	_fall_letters(delta)
	var f := sync.fight
	if f == null:
		_put_away()
		return
	if _body == null:
		_make(f)
	_move(f, delta)
	_watch(f)
	_say_hint(f, delta)


# --- What it is made of -----------------------------------------------------------------------------

static func _ball(size: Vector3, color: Color, glow := 0.0) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	m.radial_segments = 20
	m.rings = 12
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = glow
	var out := MeshInstance3D.new()
	out.mesh = m
	out.material_override = mat
	out.scale = size
	return out


## A little light of its own, so that it stands out against the night sky.
static func _moonlit(what: MeshInstance3D, color: Color) -> void:
	var mat := what.material_override as StandardMaterial3D
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.55
	what.visibility_range_end = 0.0  # (seen from far off)


func _make(f: SkyBaron) -> void:
	_body = Node3D.new()
	add_child(_body)
	var bag := _ball(Vector3(12.5, 11.0, 36.0), HULL)
	_moonlit(bag, Color("#4a4260"))
	bag.position = Vector3(0, 5.5, 0)
	_body.add_child(bag)
	for z: float in [-10.0, -3.5, 3.5, 10.0]:  # (red bands round it)
		var r := sqrt(maxf(0.0, 1.0 - pow(z / 18.0, 2.0)))
		var band := MeshInstance3D.new()
		var ring := TorusMesh.new()
		ring.inner_radius = 0.96
		ring.outer_radius = 1.02
		ring.rings = 28
		ring.ring_segments = 6
		band.mesh = ring
		band.material_override = _ball(Vector3.ONE, TRIM).material_override
		_moonlit(band, Color("#8a2a38"))
		band.rotation.x = PI / 2
		band.scale = Vector3(6.25 * r, 6.0, 5.5 * r)
		band.position = Vector3(0, 5.5, z)
		_body.add_child(band)
	var parts: Array = [PetShape.box(Vector3(5.0, 2.6, 15.0), Vector3(0, -2.6, 0), Color("#3a2a24")), PetShape.box(Vector3(5.6, 0.4, 15.8), Vector3(0, -1.2, 0), TRIM), PetShape.box(Vector3(3.6, 1.6, 4.0), Vector3(0, -2.4, -8.4), Color("#4a372e")),
		PetShape.box(Vector3(0.4, 9.0, 8.0), Vector3(0, 6.5, 16.5), TRIM), PetShape.box(Vector3(13.0, 0.4, 7.0), Vector3(0, 5.5, 16.5), TRIM), PetShape.box(Vector3(17.0, 0.5, 0.7), Vector3(0, -2.2, -9), Color("#3a2a24")), PetShape.box(Vector3(17.0, 0.5, 0.7), Vector3(0, -2.2, 8), Color("#3a2a24"))]
	for z: float in [-5.0, -2.0, 1.0, 4.0]:
		for x: float in [-2.55, 2.55]:
			var pane := _ball(Vector3.ONE, Color("#f2c46a"), 2.2)
			var square := BoxMesh.new()
			square.size = Vector3(0.12, 0.9, 1.3)
			pane.mesh = square
			pane.position = Vector3(x, -2.3, z)
			_body.add_child(pane)
	for x: float in [-2.0, 2.0]:
		for z: float in [-6.0, 6.0]:
			parts.append(PetShape.box(Vector3(0.2, 3.0, 0.2), Vector3(x, 0.0, z), BRASS))
	var cabin := JeepBody._mesh(PetShape.mesh(parts), JeepBody._paint(), true)
	_moonlit(cabin, Color("#5a3038"))
	_body.add_child(cabin)
	_glow.clear()
	_props.clear()
	_smoke.clear()
	for at in SkyBaron.ENGINES:
		var e := JeepBody._mesh(PetShape.mesh([PetShape.box(Vector3(2.2, 2.2, 3.4), Vector3.ZERO, Color("#3b3b44")), PetShape.box(Vector3(2.5, 0.4, 3.6), Vector3(0, 1.0, 0), BRASS)]), JeepBody._paint(), true)
		e.position = at
		_moonlit(e, Color("#4a4650"))
		_body.add_child(e)
		var hot := _ball(Vector3(1.9, 1.7, 1.0), Color(1.0, 0.5, 0.18), 3.0)
		hot.position = Vector3(0, 0, -1.7)
		e.add_child(hot)
		_glow.append(hot.material_override as StandardMaterial3D)
		var prop := JeepBody._mesh(PetShape.mesh([PetShape.box(Vector3(4.4, 0.4, 0.14), Vector3.ZERO, Color("#5a4632")), PetShape.box(Vector3(0.4, 4.4, 0.14), Vector3.ZERO, Color("#5a4632"))]), JeepBody._paint())
		prop.position = Vector3(0, 0, 2.0)
		e.add_child(prop)
		_props.append(prop)
		var s := _smoke_of()
		e.add_child(s)
		_smoke.append(s)
	for i in SkyBaron.HAWKS:
		_hawks.append(_hawk())
		add_child(_hawks[i])
	for i in SkyBaron.FLARES:
		var fl := _ball(Vector3.ONE * 0.75, Color(1.0, 0.82, 0.45), 6.0)
		(fl.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var tail := _ball(Vector3(0.6, 0.6, 4.5), Color(1.0, 0.55, 0.2), 4.0)
		(tail.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		(tail.material_override as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		(tail.material_override as StandardMaterial3D).albedo_color.a = 0.55
		tail.position = Vector3(0, 0, 2.4)
		fl.add_child(tail)
		fl.visible = false
		add_child(fl)
		_flares.append(fl)
	_cone = _beam()
	add_child(_cone)
	_man = _flier()
	_man.visible = false
	add_child(_man)
	for l in f.lamps:  # (a lamp that is out)
		var d := JeepBody._mesh(PetShape.mesh([PetShape.box(Vector3(0.36, 0.36, 0.36), Vector3.ZERO, Color("#1b1a20"))]), JeepBody._paint())
		d.position = sync.center() + l
		d.visible = false
		add_child(d)
		_dark.append(d)
	_hum = AudioStreamPlayer3D.new()
	_hum.stream = JeepBody.hum()
	_hum.pitch_scale = 0.42
	_hum.max_distance = HEARD
	_hum.unit_size = 34.0
	_body.add_child(_hum)
	_hum.play()
	_act = ""
	_out = f.engines_out()
	_were = f.counts.duplicate()
	_place(f)


static func _smoke_of() -> CPUParticles3D:
	var s := CPUParticles3D.new()
	s.amount = 26
	s.lifetime = 2.6
	s.emitting = false
	s.local_coords = false
	s.direction = Vector3.UP
	s.spread = 25.0
	s.initial_velocity_min = 1.0
	s.initial_velocity_max = 3.0
	s.gravity = Vector3(0, 1.0, 0)
	s.scale_amount_min = 1.0
	s.scale_amount_max = 2.6
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 1.6)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = MistBanks._soft()
	m.albedo_color = Color(0.13, 0.12, 0.14, 0.7)
	q.material = m
	s.mesh = q
	return s


## A clockwork hawk: brass, with wings that beat.
static func _hawk() -> Node3D:
	var out := Node3D.new()
	out.add_child(JeepBody._mesh(PetShape.mesh([PetShape.box(Vector3(0.55, 0.5, 1.5), Vector3.ZERO, BRASS), PetShape.box(Vector3(0.42, 0.42, 0.5), Vector3(0, 0.16, -0.9), Color("#d4aa5a")), PetShape.box(Vector3(0.14, 0.16, 0.3), Vector3(0, 0.08, -1.25), Color("#33303a")),
		PetShape.box(Vector3(0.5, 0.07, 0.24), Vector3(0, 0.26, -1.0), Color("#ff5038")), PetShape.box(Vector3(0.7, 0.06, 0.7), Vector3(0, 0, 1.0), Color("#8a6a35"))]), JeepBody._paint(), true))
	for side: float in [-1.0, 1.0]:
		var wing := Node3D.new()
		wing.position = Vector3(side * 0.25, 0.15, 0)
		wing.add_child(JeepBody._mesh(PetShape.mesh([PetShape.box(Vector3(1.5, 0.07, 0.8), Vector3(side * 0.75, 0, 0), Color("#8a6a35")), PetShape.box(Vector3(0.7, 0.06, 0.5), Vector3(side * 1.7, 0, 0.12), Color("#6d5229"))]), JeepBody._paint(), true))
		out.add_child(wing)
	out.visible = false
	return out


## Him: a red coat, brass goggles and white gloves, hanging from a one-man kite.
static func _flier() -> Node3D:
	var out := Node3D.new()
	var red := Color("#a3262f")
	out.add_child(JeepBody._mesh(PetShape.mesh([
		PetShape.box(Vector3(6.4, 0.1, 1.8), Vector3(0, 1.9, 0), HULL), PetShape.box(Vector3(1.0, 0.12, 2.6), Vector3(0, 1.95, 0.6), TRIM), PetShape.box(Vector3(0.08, 1.2, 0.08), Vector3(-0.5, 1.3, 0), BRASS), PetShape.box(Vector3(0.08, 1.2, 0.08), Vector3(0.5, 1.3, 0), BRASS),
		PetShape.box(Vector3(0.52, 0.8, 0.32), Vector3(0, 0.1, 0), red), PetShape.box(Vector3(0.6, 0.6, 0.12), Vector3(0, -0.45, 0.22), red.darkened(0.2)), PetShape.box(Vector3(0.18, 0.7, 0.2), Vector3(-0.14, -0.7, 0), Color("#e8e2d4")), PetShape.box(Vector3(0.18, 0.7, 0.2), Vector3(0.14, -0.7, 0), Color("#e8e2d4")),
		PetShape.box(Vector3(0.2, 0.25, 0.3), Vector3(-0.14, -1.1, -0.04), Color("#1d1a1c")), PetShape.box(Vector3(0.2, 0.25, 0.3), Vector3(0.14, -1.1, -0.04), Color("#1d1a1c")),
		PetShape.box(Vector3(0.36, 0.38, 0.36), Vector3(0, 0.74, 0), Color("#e2b799")), PetShape.box(Vector3(0.4, 0.2, 0.4), Vector3(0, 0.94, 0.03), Color("#39302c")), PetShape.box(Vector3(0.36, 0.12, 0.08), Vector3(0, 0.8, -0.19), BRASS), PetShape.box(Vector3(0.26, 0.05, 0.05), Vector3(0, 0.64, -0.2), Color("#39302c")),
		PetShape.box(Vector3(0.15, 0.7, 0.16), Vector3(-0.4, 0.45, 0), red), PetShape.box(Vector3(0.15, 0.7, 0.16), Vector3(0.4, 0.45, 0), red), PetShape.box(Vector3(0.17, 0.17, 0.17), Vector3(-0.45, 0.88, 0), Color.WHITE), PetShape.box(Vector3(0.17, 0.17, 0.17), Vector3(0.45, 0.88, 0), Color.WHITE)]),
		JeepBody._paint(), true))
	return out


## The searchlight: a long pale cone from the origin down -y, one block long.
static func _beam() -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = 0.6
	c.bottom_radius = SkyBaron.LIGHT_WIDE
	c.height = 1.0
	c.radial_segments = 20
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(0.95, 0.9, 0.7, 0.16)
	var out := MeshInstance3D.new()
	out.mesh = c
	out.material_override = m
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.visible = false
	return out


func _put_away() -> void:
	_hint.visible = false
	if _body == null:
		return
	for n: Node in [_body, _cone, _man] + _hawks + _flares + _dark:
		n.queue_free()
	_body = null
	_hawks.clear()
	_flares.clear()
	_dark.clear()


# --- How it moves -------------------------------------------------------------------------------------

func _place(f: SkyBaron) -> void:
	_body.position = sync.center() + f.ship()
	_body.rotation = Vector3(0, f.ship_yaw(), 0)


func _move(f: SkyBaron, delta: float) -> void:
	var c := sync.center()
	var soft := 1.0 - exp(-delta * 9.0)
	var to := c + f.ship()
	_body.position = to if _body.position.distance_to(to) > 25.0 else _body.position.lerp(to, soft)
	var down := f.act in ["sink", "chase", "done"]
	_body.rotation = Vector3(lerpf(_body.rotation.x, 0.22 if down else sin(_time * 0.6) * 0.02, delta), lerp_angle(_body.rotation.y, f.ship_yaw(), soft), lerpf(_body.rotation.z, 0.16 if down else sin(_time * 0.43) * 0.03, delta))
	for i in 4:
		var alive := f.engines[i] > 0.0
		var open := f.is_open(i)
		_glow[i].emission_energy_multiplier = lerpf(_glow[i].emission_energy_multiplier, 5.0 + sin(_time * 9.0) * 1.2 if open else 0.0, 1.0 - exp(-delta * 7.0))
		_glow[i].albedo_color = _glow[i].albedo_color.lerp(Color(1.0, 0.5, 0.18) if open else Color(0.16, 0.15, 0.17), 1.0 - exp(-delta * 7.0))
		if alive and not f.act in ["chase", "done"]:
			_props[i].rotation.z += delta * 17.0
		_smoke[i].emitting = f.engines[i] < 0.5 and f.act != "away"
	_hum.volume_db = -30.0 if f.act in ["chase", "done"] else -4.0
	for i in _hawks.size():
		var h := _hawks[i]
		if i >= f.hawks.size():
			h.visible = false
			continue
		var at: Vector3 = c + f.hawks[i].pos
		h.position = at if not h.visible or h.position.distance_to(at) > 9.0 else h.position.lerp(at, soft)
		h.visible = true
		var dir: Vector3 = f.hawks[i].dir
		if absf(dir.y) < 0.98:
			h.basis = h.basis.orthonormalized().slerp(Basis.looking_at(dir), soft)
		for k in 2:
			(h.get_child(1 + k) as Node3D).rotation.z = (sin(_time * 13.0 + i) * 0.65 + 0.1) * (1.0 if k == 1 else -1.0)
	for i in _flares.size():
		var fl := _flares[i]
		if i >= f.flares.size():
			fl.visible = false
			continue
		var at: Vector3 = c + f.flares[i].pos
		# (Sent ten times a second: between two words of it, it flies on by itself.)
		var dir: Vector3 = f.flares[i].dir
		var on := fl.position + dir * SkyBaron.FLARE_FLIES * delta
		fl.position = at if not fl.visible or on.distance_to(at) > 9.0 else on.lerp(at, 0.25)
		fl.visible = true
		if absf(dir.y) < 0.98:
			fl.basis = Basis.looking_at(dir).scaled(Vector3.ONE * 0.75)
	_cone.visible = f.light
	if f.light:
		var from := _body.position + Vector3(0, -5, 0)
		var on := (c + f.spot - from).normalized()
		AirfieldView._stretch(_cone, from + on * 80.0, from)
	_man.visible = f.act in ["chase", "done"]
	if _man.visible:
		var at := c + f.kite
		var before := _man.position
		_man.position = at if before.distance_to(at) > 25.0 else before.lerp(at, soft)
		var moved := _man.position - before
		if Vector2(moved.x, moved.z).length() > 0.005 and moved.length() < 5.0:
			_man.rotation.y = lerp_angle(_man.rotation.y, atan2(-moved.x, -moved.z), 1.0 - exp(-delta * 3.0))
		_man.rotation.z = sin(_time * (9.0 if f.nerve < 0.4 else 2.0)) * (0.35 if f.nerve < 0.4 else 0.15)
	for i in _dark.size():
		_dark[i].visible = not f.lit[i]


## What has just happened: sounds, sparks, and what he says.
func _watch(f: SkyBaron) -> void:
	var at := sync.center() + f.hit_at
	if f.counts[0] > _were[0]:
		BlockEffects.burst(self, at, Color(1.0, 0.66, 0.25), 26, 7.0, 0.5)
		_sound(at, 0.7, 4.0)
	elif f.counts[1] > _were[1]:
		BlockEffects.burst(self, at, Color(0.7, 0.72, 0.8), 8, 4.0, 0.2)
		_sound(at, 1.9, -4.0)
		if _said % 4 == 0:
			_say("shut")
		_said += 1
	if f.counts[2] > _were[2]:
		BlockEffects.burst(self, at, BRASS, 22, 6.0, 0.3)
		_sound(at, 1.3, 2.0)
	if f.counts[3] > _were[3]:
		BlockEffects.burst(self, at, BRASS, 16, 5.0, 0.3)
		_sound(at, 0.9, 4.0)
		_say("caught")
	if f.counts[4] > _were[4]:
		_say("lamp")
	_were = f.counts.duplicate()
	if f.engines_out() > _out:
		_out = f.engines_out()
		if _out < 4:
			_say("engine_%d" % _out)
	if f.act != _act:
		_act = f.act
		match _act:
			"come":
				_say("come")
				_hint_left = 14.0
			"sink":
				_say("sink")
				_letters_t = 0.0
			"chase":
				_say("chase")
			"done":
				_say("done")
			"away":
				_say("dark" if f.over == "dark" else "left")


func _say(what: String) -> void:
	var me := _me()
	if me == null or me.global_position.distance_to(sync.center()) > HEARD:
		return
	_his.text = Strings.t("baron.he.%s" % what)
	_his_left = 5.0


func _say_hint(f: SkyBaron, delta: float) -> void:
	_hint_left -= delta
	var me := _me()
	var key := ""
	if me != null and f.over == "" and f.act in ["come", "fight", "chase"]:
		if f.is_dazzled(sync.local_peer):
			key = "baron.hint.light"
		elif _hint_left > 0.0:
			key = "baron.hint.fire"
	_hint.visible = key != "" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if key != "":
		_hint.text = Strings.t(key)


# --- The letters --------------------------------------------------------------------------------------

## A winter of letters comes down over the field.
func _fall_letters(delta: float) -> void:
	if _letters_t < 0.0:
		return
	_letters_t += delta
	if _letters == null:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var paper := BoxMesh.new()
		paper.size = Vector3(0.55, 0.02, 0.36)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("#fbf5e6")
		m.emission_enabled = true
		m.emission = Color(0.35, 0.33, 0.28)
		paper.material = m
		mm.mesh = paper
		mm.instance_count = LETTERS
		_letters = MultiMeshInstance3D.new()
		_letters.multimesh = mm
		_letters.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_letters)
	if _letters_t > 50.0 or sync.field.field.is_empty():
		_letters_t = -1.0
		_letters.queue_free()
		_letters = null
		return
	_letters.position = sync.center()
	for i in LETTERS:
		var a := i * 2.399
		var r := sqrt(float(i) / LETTERS) * 62.0
		var begun := _letters_t - fposmod(i * 0.618, 1.0) * 14.0
		var y := 36.0 - maxf(begun, 0.0) * (1.6 + fposmod(i * 0.37, 1.0) * 1.2)
		var sway := _time * 1.3 + i
		var size := 0.0 if begun < 0.0 or y < -1.0 else 1.0
		_letters.multimesh.set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(sin(sway) * 0.8, a + sway * 0.4, cos(sway * 0.8) * 0.8)).scaled(Vector3.ONE * maxf(size, 0.001)),
			Vector3(cos(a) * r + sin(sway) * 1.4, y, sin(a) * r + cos(sway * 0.7) * 1.4)))


# --- The mouse, and sound -----------------------------------------------------------------------------

## True if right click fires now: from a plane always; on the ground only while looking up, so that everything else can still be done.
func can_fire() -> bool:
	var f := sync.fight
	var me := _me()
	if f == null or me == null or f.over != "" or f.act not in ["come", "fight", "chase"] or kept.is_valid() and kept.call():
		return false
	if me.global_position.distance_to(sync.center()) > BaronSync.SEEN:
		return false
	return sync.field.planes != null and sync.field.planes.is_riding(sync.local_peer) or (-me.head.global_basis.z).y > 0.1


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED) or not can_fire():
		return
	var me := _me()
	var dir := -me.head.global_basis.z
	sync.request_fire(me.head.global_position + dir * 1.5, dir)
	_sound(me.head.global_position + dir, 1.6, -8.0)
	if swing.is_valid():
		swing.call()
	get_viewport().set_input_as_handled()


func _sound(at: Vector3, pitch: float, loud: float) -> void:
	if _pop == null:
		_pop = _make_pop()
	var p := BlockEffects.sound(self, at, _pop, loud)
	if p != null:
		p.pitch_scale = pitch * randf_range(0.93, 1.07)
		p.max_distance = HEARD
		p.unit_size = 22.0


## A soft thud with a hiss after it.
static func _make_pop() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.5)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var low := 0.0
	for i in n:
		var t := float(i) / rate
		low = lerpf(low, rng.randf_range(-1.0, 1.0), 0.18)
		data.encode_s16(i * 2, int(clampf(sin(TAU * (95.0 - 60.0 * t) * t) * exp(-t * 14.0) * 0.8 + low * exp(-t * 7.0) * 0.9, -1.0, 1.0) * 26000.0))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = rate
	out.data = data
	return out
