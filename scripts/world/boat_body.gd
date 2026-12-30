class_name BoatBody
extends Node3D
## S7-18: a rowboat as you see and hear it: planks (PetShape's bevelled boxes), two oars that pull in time with how fast it
## goes and a soft wash of water at each stroke. It rocks on the water, more in a storm. A plain box stands
## where it is, so that players bump into it. Everything here is worked out on each peer.

const WOOD := Color("#a5774a")
const RIM := Color("#6d4527")
const FLOOR := Color("#8a6038")
const OAR := Color("#c49a66")
const DRAW_DISTANCE := 140.0
## Seconds from one pull of the oars to the next, at full speed.
const STROKE := 1.15
## Different strokes to hear.
const VARIANTS := 4

## How hard it rocks (1: calm). BoatSync sets it from the weather.
var swell := 1.0
var _oars: Array[Node3D] = []
var _box: AnimatableBody3D
var _sound: AudioStreamPlayer3D
var _phase := 0.0
var _age := 0.0

static var _mesh: ArrayMesh
static var _oar_mesh: ArrayMesh
static var _mat: StandardMaterial3D
static var _strokes: Array[AudioStreamWAV] = []


func _ready() -> void:
	top_level = true
	if _mesh == null:
		_mesh = PetShape.mesh(hull())
		_oar_mesh = PetShape.mesh([PetShape.box(Vector3(0.06, 0.06, 1.5), Vector3(0, 0, -0.35), OAR), PetShape.box(Vector3(0.05, 0.2, 0.42), Vector3(0, 0, -1.2), OAR.darkened(0.1))])
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.9
	add_child(_part(_mesh, true))
	for side: float in [-1.0, 1.0]:
		var o := Node3D.new()
		o.position = Vector3(side * 0.66, 0.5, 0.0)
		o.set_meta(&"side", side)
		o.add_child(_part(_oar_mesh, false))
		add_child(o)
		_oars.append(o)
	_box = AnimatableBody3D.new()
	_box.sync_to_physics = false
	_box.collision_layer = JeepBody.LAYER
	_box.collision_mask = 0
	var shape := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(1.25, 0.6, 2.5)
	shape.shape = b
	shape.position.y = 0.15
	_box.add_child(shape)
	add_child(_box)
	_sound = AudioStreamPlayer3D.new()
	_sound.volume_db = -15.0
	_sound.max_distance = 30.0
	add_child(_sound)
	_age = randf() * 10.0


var _sail: Node3D


## S23-5: a mast with a wind sail before the rower, or none.
func set_sail(on: bool) -> void:
	if on == (_sail != null):
		return
	if not on:
		_sail.queue_free()
		_sail = null
		return
	_sail = _part(PetShape.mesh([PetShape.box(Vector3(0.09, 2.9, 0.09), Vector3(0, 1.6, -0.5), RIM), PetShape.box(Vector3(1.9, 0.07, 0.07), Vector3(0, 2.95, -0.5), RIM),
		PetShape.box(Vector3(1.7, 1.45, 0.04), Vector3(0, 2.2, -0.58), Color("#cfe6ee")), PetShape.box(Vector3(0.34, 1.45, 0.05), Vector3(0, 2.2, -0.585), Color("#7fb4cf")),
		PetShape.box(Vector3(1.75, 0.06, 0.06), Vector3(0, 1.45, -0.52), RIM)]), true)
	add_child(_sail)


static func _part(m: Mesh, shadow: bool) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = m
	out.material_override = _mat
	out.visibility_range_end = DRAW_DISTANCE
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


## The boat's boxes, from the middle of the water's surface under it, bow along -z. Its floor lies just over the water, or
## the water would show inside.
static func hull() -> Array:
	var out := [
		PetShape.box(Vector3(1.06, 0.4, 1.7), Vector3(0, -0.08, 0.2), FLOOR),
		PetShape.box(Vector3(0.8, 0.38, 0.5), Vector3(0, -0.07, -0.85), FLOOR),
		PetShape.box(Vector3(0.4, 0.34, 0.3), Vector3(0, -0.04, -1.15), FLOOR),
		PetShape.box(Vector3(1.14, 0.42, 0.1), Vector3(0, 0.24, 1.08), WOOD),                           # stern
		PetShape.box(Vector3(1.22, 0.07, 0.15), Vector3(0, 0.47, 1.08), RIM),
		PetShape.box(Vector3(0.14, 0.5, 0.16), Vector3(0, 0.3, -1.32), RIM),                            # stem
		PetShape.box(Vector3(1.08, 0.08, 0.34), Vector3(0, 0.31, 0.22), WOOD.lightened(0.12)),          # seats
		PetShape.box(Vector3(1.08, 0.08, 0.3), Vector3(0, 0.31, 0.88), WOOD.lightened(0.12))]
	for side: float in [-1.0, 1.0]:
		out.append(PetShape.box(Vector3(0.09, 0.42, 1.75), Vector3(side * 0.57, 0.24, 0.24), WOOD))
		out.append(PetShape.box(Vector3(0.15, 0.07, 1.8), Vector3(side * 0.58, 0.47, 0.24), RIM))
		var in_turn := Vector3(0, side * 0.72, 0)
		out.append(PetShape.box(Vector3(0.09, 0.42, 0.82), Vector3(side * 0.31, 0.24, -0.96), WOOD, in_turn))
		out.append(PetShape.box(Vector3(0.14, 0.07, 0.86), Vector3(side * 0.31, 0.47, -0.96), RIM, in_turn))
		out.append(PetShape.box(Vector3(0.08, 0.12, 0.08), Vector3(side * 0.62, 0.55, 0.0), RIM.darkened(0.2)))  # what the oars turn in
	return out


## Stands it as `at` says ({pos, yaw, speed}); `rowed`: somebody is at the oars.
func show_at(at: Dictionary, delta: float, rowed: bool) -> void:
	_age += delta
	global_transform = placed(at)
	var fast := clampf(absf(float(at.speed)) / BoatMotion.SPEED, 0.0, 1.0)
	var rowing := rowed and fast > 0.05
	var was := _phase
	if rowing:
		_phase = fposmod(_phase + delta / STROKE * (0.55 + 0.45 * fast) * signf(at.speed), 1.0)
		if absf(_phase - was) > 0.5 and _sound.is_inside_tree():
			_sound.stream = strokes()[(strokes().find(_sound.stream) + 1 + randi() % (VARIANTS - 1)) % VARIANTS]  # (never the same twice running)
			_sound.pitch_scale = randf_range(0.94, 1.06)
			_sound.play()
	for o in _oars:
		var side: float = o.get_meta(&"side")
		var pull := sin(_phase * TAU) * 0.55 if rowing else 0.0
		var dip := -0.42 - 0.16 * cos(_phase * TAU) if rowing else (-0.3 if rowed else -0.12)
		# At rest they lie along the sides; in use they reach out over the water.
		var out := -side * (PI / 2.0 + pull * 1.0) if rowed else -side * 0.12
		var goal := Quaternion(Basis(Vector3.UP, out) * Basis(Vector3.RIGHT, dip))
		o.quaternion = o.quaternion.slerp(goal, clampf(delta * 12.0, 0.0, 1.0))


## Where it is with its rocking.
func placed(at: Dictionary) -> Transform3D:
	var rock := swell * 0.022
	var basis := Basis(Vector3.UP, at.yaw) * Basis(Vector3.RIGHT, sin(_age * 1.3) * rock + float(at.speed) * 0.006) * Basis(Vector3.BACK, sin(_age * 0.9 + 1.0) * rock * 1.6)
	return Transform3D(basis, (at.pos as Vector3) + Vector3(0, sin(_age * 1.1) * 0.02 * swell, 0))


## The sounds of a stroke, made in code (nothing to license): the blade drawn slowly through the water, which swells and
## sinks with no edge to it, and a few drops falling off as it lifts. (S8-14: it was a short burst of noise, which
## sounded like a block breaking.)
static func strokes() -> Array[AudioStreamWAV]:
	if _strokes.is_empty():
		for n in VARIANTS:
			var rng := RandomNumberGenerator.new()
			rng.seed = 700 + n
			var s := EatingSfx._noise(rng, 1.15, rng.randf_range(300.0, 380.0), 0.7, func(t: float) -> float: return _swell(t, 0.0, 0.95))
			EatingSfx._add(s, EatingSfx._noise(rng, 0.8, rng.randf_range(700.0, 900.0), 0.9, func(t: float) -> float: return _swell(t, 0.0, 0.75)), 0.12, 0.22)
			var at := rng.randf_range(0.6, 0.68)
			while at < 1.0:
				EatingSfx._add(s, _drop(rng.randf_range(520.0, 980.0)), at, rng.randf_range(0.05, 0.13))
				at += rng.randf_range(0.06, 0.15)
			_strokes.append(EatingSfx._wav(s, 0.4))
	return _strokes


## Evenly up and down again, from `start` for `long` seconds.
static func _swell(t: float, start: float, long: float) -> float:
	var u := (t - start) / long
	return pow(sin(PI * u), 2.0) if u > 0.0 and u < 1.0 else 0.0


## One drop on the water: a tiny round note that slides up.
static func _drop(hz: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(0.07 * EatingSfx.RATE))
	var phase := 0.0
	for i in out.size():
		var t := float(i) / EatingSfx.RATE
		phase += TAU * hz * (1.0 + t * 7.0) / EatingSfx.RATE
		out[i] = sin(phase) * minf(1.0, t * 250.0) * exp(-55.0 * t)
	return out
