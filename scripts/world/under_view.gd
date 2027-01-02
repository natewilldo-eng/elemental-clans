class_name UnderView
extends Node3D
## S28-1: Underhaven as you see and hear it: how much of the daylight is gone (`amount`, for DayNight and BlockLights), glowing dust in the air, the warm air
## that rises in the ways down, and the sounds: a deep hum, a far echo of drops, a draught in the shafts. All made in code. Only looks: every peer its own.

signal arrived
## The player here stands at the edge of a way down for the first time (since the world was opened).
signal at_edge(kind: String)
## S28-2: the player here has come to a country of DeepLands for the first time.
signal country(kind: String)

const AIR := {"woods": Color(0.07, 0.15, 0.19), "crystal": Color(0.1, 0.13, 0.27), "sea": Color(0.025, 0.05, 0.1), "ember": Color(0.14, 0.065, 0.055)}
const MIX_RATE := 22050
const HUM_SECONDS := 12.0
## How near to a way down one sees the dust in it and hears the draught.
const SEEN := 48.0

var world_seed := 0
var camera: Callable
## Callable() -> PlayerController: who plays here, or null.
var me: Callable
## What lies far off in the land above (FarLand): not drawn down there.
var far_land: Node3D
## 0 in the daylight, 1 down there.
var amount := 0.0
## S28-2: the colour of the air far off, by country.
var tint := AIR.woods as Color
var _kind := "woods"
var _countries: Dictionary = {}

var _spores: CPUParticles3D
var _dust: CPUParticles3D
var _hum := AudioStreamPlayer.new()
var _draught := AudioStreamPlayer3D.new()
var _way: Dictionary = {}
var _looked := 0.0
var _was_down := false
var _edges: Dictionary = {}
var _task := -1

static var _sounds: Dictionary = {}


func setup(p_seed: int) -> void:
	world_seed = p_seed
	if not Underhaven.exists():
		set_process(false)
		return
	_spores = _motes(150, Vector3(22, 11, 22), 7.0, Color(0.62, 0.95, 0.92), 0.075)
	_spores.gravity = Vector3(0, -0.05, 0)
	_spores.initial_velocity_min = 0.1
	_spores.initial_velocity_max = 0.45
	_spores.spread = 180.0
	_dust = _motes(110, Vector3(2.0, 14, 2.0), 4.0, Color(1.0, 0.88, 0.62), 0.07)
	_dust.direction = Vector3.UP
	_dust.spread = 6.0
	_dust.gravity = Vector3.ZERO
	_dust.initial_velocity_min = 2.5
	_dust.initial_velocity_max = 5.0
	_hum.volume_db = -60.0
	add_child(_hum)
	_draught.stream = WindSound.make_stream()
	_draught.pitch_scale = 0.55
	_draught.unit_size = 6.0
	_draught.max_distance = SEEN
	_draught.volume_db = -9.0
	add_child(_draught)
	if _sounds.is_empty():
		_task = WorkerThreadPool.add_task(func() -> void: _sounds["hum"] = make_hum(), false, "underhaven")


func _motes(n: int, box: Vector3, seconds: float, c: Color, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = n
	p.lifetime = seconds
	p.preprocess = seconds
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = box
	p.color_ramp = Gradient.new()
	p.color_ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	p.color_ramp.colors = PackedColorArray([Color(c, 0.0), c, c, Color(c, 0.0)])
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = WaterfallEffects._puff_texture()
	mat.albedo_color = Color(1.6, 1.6, 1.6)
	quad.material = mat
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = false
	p.visible = false
	add_child(p)
	return p


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _process(delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	var cam: Camera3D = camera.call() if camera.is_valid() else null
	if cam == null:
		return
	var at := cam.global_position
	amount = move_toward(amount, DeepWays.gloom(world_seed, at), delta * 0.8)
	tint = tint.lerp(AIR[_kind] as Color, 1.0 - exp(-delta * 0.8))
	if is_instance_valid(far_land):
		far_land.visible = amount < 0.9
	_spores.visible = amount > 0.05
	_spores.emitting = at.y < Underhaven.FROM - 20.0
	_spores.global_position = at + Vector3(0, 1, 0)
	_looked -= delta
	if _looked <= 0.0:
		_looked = 0.5
		_look_round(at)
	_air_in(at)
	_sound(delta)


## Which way down is near, and whether the player here has come somewhere new.
func _look_round(at: Vector3) -> void:
	var near := DeepWays.near(world_seed, Vector2(at.x, at.z), SEEN)
	_way = near[0] if not near.is_empty() else {}
	var p: PlayerController = me.call() if me.is_valid() else null
	if p == null:
		return
	var feet := p.global_position
	var down := feet.y < Underhaven.FROM - 30.0
	if down and not _was_down:
		arrived.emit()
	_kind = DeepLands.kind_at(world_seed, floori(feet.x), floori(feet.z)) if down else "woods"
	if _kind != "woods" and not _countries.has(_kind):
		_countries[_kind] = true
		country.emit(_kind)
	_was_down = down or _was_down and feet.y < 0.0
	if not _way.is_empty() and _way.kind != "door" and not _edges.has(_way.kind) and absf(feet.y - float(_way.top)) < 6.0 \
			and Vector2(feet.x, feet.z).distance_to(Vector2(_way.center)) < 10.0:
		_edges[_way.kind] = true
		at_edge.emit(str(_way.kind))


func _air_in(at: Vector3) -> void:
	var on: bool = not _way.is_empty() and (_way.kind != "door" or DeepWays.opened and not DeepWays.covered)
	_dust.visible = on
	_dust.emitting = on
	if not on:
		_draught.stop()
		return
	var c := Vector3(_way.center.x + 0.5, clampf(at.y, float(_way.foot) + 10.0, float(_way.top) - 9.0), _way.center.y + 0.5)
	_dust.global_position = c
	_draught.global_position = Vector3(c.x, clampf(at.y, float(_way.foot), float(_way.top)), c.z)
	if not _draught.playing:
		_draught.play()


func _sound(delta: float) -> void:
	var to := lerpf(-60.0, -13.0, smoothstep(0.4, 1.0, amount)) if amount > 0.4 else -60.0
	_hum.volume_db = move_toward(_hum.volume_db, to, delta * 22.0)
	if _hum.volume_db > -55.0 and not _hum.playing and _sounds.has("hum"):
		_hum.stream = _sounds.hum
		_hum.play()
	elif _hum.volume_db <= -55.0 and _hum.playing:
		_hum.stop()


## A very low chord that swells and sinks, and drops that fall far away, each with its echo. Loops without a seam.
static func make_hum() -> AudioStreamWAV:
	var n := int(HUM_SECONDS * MIX_RATE)
	var raw := PackedFloat32Array()
	raw.resize(n)
	var turns: Array = []
	for one: Array in [[55.0, 0.2, 1.0, 0.0], [82.5, 0.13, 2.0, 1.7], [110.25, 0.07, 3.0, 3.1], [165.0, 0.035, 2.0, 4.4]]:
		# (whole turns in the loop, so that the end meets the start)
		turns.append([TAU * roundf(float(one[0]) * HUM_SECONDS) / n, one[1], TAU * float(one[2]) / n, one[3]])
	for i in n:
		var v := 0.0
		for t: Array in turns:
			v += sin(float(t[0]) * i) * float(t[1]) * (0.6 + 0.4 * sin(float(t[2]) * i + float(t[3])))
		raw[i] = v
	var rng := RandomNumberGenerator.new()
	rng.seed = 2801
	for k in 9:
		var from := int((k + rng.randf_range(0.1, 0.9)) / 9.0 * n)
		var tone := rng.randf_range(620.0, 1450.0)
		var loud := rng.randf_range(0.08, 0.2)
		for echo in 4:
			var start := from + int(echo * 0.31 * MIX_RATE)
			var size := loud * pow(0.45, echo)
			for i in int(0.16 * MIX_RATE):
				var t := float(i) / MIX_RATE
				raw[(start + i) % n] += sin(TAU * (tone + 900.0 * t) * t) * size * exp(-t * 32.0) * minf(t * 900.0, 1.0)
	return PlaceSounds._loop(raw, n, 0)
