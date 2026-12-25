class_name SleighView
extends Node3D
## S7-0: the Christmas sleigh and its reindeer as you see and hear them (SleighSync knows how they stand): all built of
## bevelled boxes in code. Only looks: each peer flies it over its own sky at night, once it is whole.

const RED := Color("#a3312f")
const GOLD := Color("#e2b04a")
const OLD := Color("#7d5a4a")
const WOOD := Color("#8a6238")
const SNOW := Color("#e9eff7")
const SACK := Color("#b58d5c")
const LAMP := Color("#ffe0a0")
const STRAP := Color("#5a3a2a")
const MIX_RATE := 22050
## Their bells are heard this far.
const HEARD := 42.0

var sync: SleighSync
## Callable() -> DayClock.
var clock: Callable

var _sleigh: Node3D
var _frame: Node3D
var _box: AnimatableBody3D
var _light: OmniLight3D
## Lit from below while it flies, so that it is seen against the night, and the glitter it leaves.
var _glow: OmniLight3D
var _glitter: CPUParticles3D
var _deer: Array[PetAnimator] = []
var _bells: Array[AudioStreamPlayer3D] = []
var _was_ready := false
var _job := -1

static var _jingle: AudioStreamWAV


func setup(p_sync: SleighSync, p_clock: Callable) -> void:
	sync = p_sync
	clock = p_clock
	sync.changed.connect(refresh)
	refresh()


func _exit_tree() -> void:
	if _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1


## Builds it as it is now (or takes it away).
func refresh() -> void:
	if not sync.here:
		for n: Node in [_sleigh] + _deer:
			if n != null:
				n.queue_free()
		_sleigh = null
		_frame = null
		_deer.clear()
		_bells.clear()
		return
	if _sleigh == null:
		_make()
	var done := sync.is_mended()
	if _frame != null:
		_frame.free()
	_frame = Node3D.new()
	_sleigh.add_child(_frame)
	_frame.add_child(JeepBody._mesh(PetShape.mesh(boxes(sync.rules, sync.parts, sync.is_ready())), JeepBody._paint(), true))
	_light.visible = done
	if done:
		var glow := StandardMaterial3D.new()
		glow.albedo_color = LAMP
		glow.emission_enabled = true
		glow.emission = LAMP
		glow.emission_energy_multiplier = 1.6
		_frame.add_child(JeepBody._mesh(PetShape.mesh([PetShape.box(Vector3(0.16, 0.2, 0.16), Vector3(0, 1.12, -1.02), LAMP)]), glow))
	if sync.is_ready() and not _was_ready:
		for a in _deer:
			a.be_happy()
	_was_ready = sync.is_ready()
	_stand()


func _make() -> void:
	_sleigh = Node3D.new()
	add_child(_sleigh)
	_box = AnimatableBody3D.new()
	_box.sync_to_physics = false
	_box.collision_layer = JeepBody.LAYER
	_box.collision_mask = 0
	var shape := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(1.3, 1.1, 2.4)
	shape.shape = b
	shape.position.y = 0.55
	_box.add_child(shape)
	_sleigh.add_child(_box)
	_light = OmniLight3D.new()
	_light.position = Vector3(0, 1.2, -1.2)
	_light.light_color = LAMP
	_light.light_energy = 1.2
	_light.omni_range = 7.0
	_sleigh.add_child(_light)
	_glow = OmniLight3D.new()
	_glow.position = Vector3(0, -3.5, -2.5)
	_glow.light_color = Color("#ffd9a0")
	_glow.light_energy = 5.0
	_glow.omni_range = 11.0
	_glow.visible = false
	_sleigh.add_child(_glow)
	_glitter = CPUParticles3D.new()
	var dot := BoxMesh.new()
	dot.size = Vector3.ONE * 0.16
	var gold := StandardMaterial3D.new()
	gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gold.albedo_color = Color("#ffe7a8")
	dot.material = gold
	_glitter.mesh = dot
	_glitter.amount = 60
	_glitter.lifetime = 2.6
	_glitter.local_coords = false
	_glitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_glitter.emission_box_extents = Vector3(0.6, 0.1, 0.4)
	_glitter.position = Vector3(0, 0.2, 1.4)
	_glitter.gravity = Vector3(0, -0.7, 0)
	_glitter.spread = 180.0
	_glitter.initial_velocity_max = 0.4
	var fade := Curve.new()
	fade.add_point(Vector2(0, 1))
	fade.add_point(Vector2(1, 0))
	_glitter.scale_amount_curve = fade
	_glitter.emitting = false
	_sleigh.add_child(_glitter)
	for i in sync.deer.size():
		var a := PetAnimator.new()
		var holder := Node3D.new()  # (the animator moves itself about its feet)
		holder.add_child(a)
		add_child(holder)
		holder.position = sync.deer[i].pos
		holder.rotation.y = sync.deer[i].yaw
		a.setup(Sleigh.species(), i)
		_deer.append(a)
		var s := AudioStreamPlayer3D.new()
		s.unit_size = 3.0
		s.max_distance = HEARD
		s.volume_db = -13.0
		s.position.y = 0.6
		holder.add_child(s)
		_bells.append(s)
	if _jingle == null and _job < 0:
		_job = WorkerThreadPool.add_task(func() -> void: _jingle = jingle(), false, "sleigh bells")


## The sleigh where it lies: on its side a little until it is mended.
func _stand() -> void:
	_sleigh.global_transform = Transform3D(Basis(Vector3.UP, sync.yaw) * (Basis.IDENTITY if sync.is_mended() else Basis(Vector3.BACK, 0.2) * Basis(Vector3.RIGHT, -0.07)), sync.pos)
	_box.collision_layer = JeepBody.LAYER
	_glow.visible = false
	_glitter.emitting = false


func _process(delta: float) -> void:
	if _job >= 0 and WorkerThreadPool.is_task_completed(_job):
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
		for s in _bells:
			s.stream = _jingle
	if _sleigh == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var now: DayClock = clock.call() if clock.is_valid() else null
	if sync.ride != null and sync.ride.is_flying() and sync.is_ready():
		_put(sync.ride.at, sync.ride.seconds() / Sleigh.RIDE_SECONDS, delta)
		return
	var share := Sleigh.flight(now.hour) if now != null and sync.is_away() else -1.0
	if share >= 0.0:
		_fly(cam.global_position, now.day, share, delta)
		return
	if _box.collision_layer == 0:
		_stand()
		for i in _deer.size():
			_holder(i).global_position = sync.deer[i].pos
	for i in _deer.size():
		_walk(i, cam.global_position, delta)


func _holder(i: int) -> Node3D:
	return _deer[i].get_parent()


func _walk(i: int, eye: Vector3, delta: float) -> void:
	var h := _holder(i)
	var d := sync.deer[i]
	var to: Vector3 = d.pos
	var before := h.global_position
	h.global_position = to if before.distance_to(to) > 8.0 else before.lerp(to, clampf(delta * 10.0, 0.0, 1.0))
	h.rotation = Vector3(0, lerp_angle(h.rotation.y, d.yaw, clampf(delta * 6.0, 0.0, 1.0)), 0)
	var away := eye.distance_to(to)
	h.visible = away < PetAnimator.DRAW_DISTANCE + 8.0
	_ring(i, away < HEARD and d.state != SleighSync.HOME)
	if h.visible:
		var speed := float(d.speed) if d.state == SleighSync.LED else 0.0
		_deer[i].animate(delta, "walk" if speed > 0.0 else "stand", speed, false, h.global_transform.affine_inverse() * eye)


func _ring(i: int, on: bool) -> void:
	var s := _bells[i]
	if s.stream != null and s.playing != on:
		if on:
			s.play(randf() * 1.5)
		else:
			s.stop()


## Over the sky it goes, reindeer first.
func _fly(eye: Vector3, day: int, share: float, delta: float) -> void:
	if _box.collision_layer != 0 or not has_meta("anchor"):
		set_meta("anchor", eye)  # (its way stays put while you walk under it)
	var at := Sleigh.farewell(get_meta("anchor"), day, share) if sync.last else Sleigh.in_the_sky(get_meta("anchor"), day, share)
	_put(Transform3D(Basis(Vector3.UP, at.yaw), at.pos), share, delta)


## In the air at `at`, its reindeer in front.
func _put(at: Transform3D, share: float, delta: float) -> void:
	_box.collision_layer = 0
	_glow.visible = true
	_glitter.emitting = true
	_sleigh.global_transform = at
	for i in _deer.size():
		var h := _holder(i)
		h.global_transform = Transform3D(at.basis, at * (Sleigh.HARNESS[i] as Vector3) + Vector3(0, sin(share * 90.0 + i) * 0.12, 0))
		h.visible = true
		_ring(i, true)
		_deer[i].animate(delta, "walk", 9.0, false, null)


## What the sleigh is built of with `parts` in it so far: forward is -z.
static func boxes(rules: JeepRules, parts: Dictionary, whole: bool) -> Array:
	var done := rules.is_mended(parts)
	var paint := RED if done else RED.lerp(OLD, 0.55)
	var trim := GOLD if done else OLD.lightened(0.15)
	var boards := done or _all_in(rules, parts, "planks")
	var out := [
		PetShape.box(Vector3(1.1, 0.12, 2.2), Vector3(0, 0.42, 0), WOOD),                           # floor
		PetShape.box(Vector3(1.14, 0.78, 0.12), Vector3(0, 0.86, 1.08), paint, Vector3(0.16, 0, 0)),  # high back
		PetShape.box(Vector3(1.2, 0.09, 0.16), Vector3(0, 1.26, 1.15), trim),
		PetShape.box(Vector3(1.1, 0.5, 0.1), Vector3(0, 0.68, -1.04), paint, Vector3(-0.3, 0, 0)),   # curled front
		PetShape.box(Vector3(1.16, 0.09, 0.2), Vector3(0, 0.95, -1.14), trim),
		PetShape.box(Vector3(1.0, 0.16, 0.5), Vector3(0, 0.64, 0.12), WOOD.lightened(0.12)),        # seat
		PetShape.box(Vector3(1.0, 0.44, 0.1), Vector3(0, 0.88, 0.4), paint.darkened(0.15), Vector3(0.12, 0, 0))]
	for side: float in [-1.0, 1.0]:
		var there := boards or side < 0.0
		if there:
			out.append(PetShape.box(Vector3(0.08, 0.42, 2.1), Vector3(side * 0.56, 0.68, 0.02), paint))
			out.append(PetShape.box(Vector3(0.12, 0.07, 1.2), Vector3(side * 0.56, 0.91, -0.4), trim))
			out.append(PetShape.box(Vector3(0.1, 0.36, 0.9), Vector3(side * 0.56, 0.98, 0.66), paint))
			out.append(PetShape.box(Vector3(0.13, 0.07, 0.94), Vector3(side * 0.56, 1.17, 0.66), trim))
		if done or side < 0.0 or _all_in(rules, parts, "stick"):
			_runner(out, Vector3(side * 0.5, 0, 0), trim, 0.0)
		else:  # broken off, lying beside it
			_runner(out, Vector3(1.25, 0.1, 0.3), trim, 0.5)
	if done:
		out.append(PetShape.box(Vector3(0.8, 0.56, 0.5), Vector3(0, 0.78, 0.74), SACK))             # a sack, and what looks out of it
		out.append(PetShape.box(Vector3(0.26, 0.26, 0.26), Vector3(-0.2, 1.16, 0.74), Color("#3f7f56"), Vector3(0, 0.4, 0.1)))
		out.append(PetShape.box(Vector3(0.06, 0.28, 0.28), Vector3(-0.2, 1.16, 0.74), GOLD, Vector3(0, 0.4, 0.1)))
		out.append(PetShape.box(Vector3(0.22, 0.2, 0.22), Vector3(0.16, 1.13, 0.7), Color("#4b76b8"), Vector3(0, -0.3, 0)))
		out.append(PetShape.box(Vector3(0.24, 0.05, 0.24), Vector3(0.16, 1.13, 0.7), SNOW, Vector3(0, -0.3, 0)))
		out.append(PetShape.box(Vector3(0.05, 0.2, 0.05), Vector3(0, 1.0, -1.04), STRAP))           # the lantern's stand
	else:
		for m: Array in [[Vector3(0.9, 0.1, 0.6), Vector3(0.05, 0.52, -0.5)], [Vector3(0.8, 0.12, 0.44), Vector3(-0.05, 0.76, 0.1)], [Vector3(0.9, 0.1, 0.24), Vector3(0, 1.32, 1.15)], [Vector3(0.7, 0.2, 0.4), Vector3(0.1, 0.56, 0.76)]]:
			out.append(PetShape.box(m[0], m[1], SNOW))
	if whole:
		for side: float in [-1.0, 1.0]:
			out.append(PetShape.box(Vector3(0.05, 0.05, 3.1), Vector3(side * 0.22, 0.72, -2.7), STRAP))
			out.append(PetShape.box(Vector3(0.5, 0.05, 0.05), Vector3(side * 0.42, 0.72, -2.7), GOLD))
	return out


static func _runner(out: Array, at: Vector3, color: Color, turned: float) -> void:
	var turn := Basis(Vector3.UP, turned)
	for b: Array in [[Vector3(0.09, 0.08, 2.4), Vector3(0, 0.05, 0.05), 0.0], [Vector3(0.09, 0.08, 0.42), Vector3(0, 0.15, -1.28), 0.6],
			[Vector3(0.09, 0.3, 0.08), Vector3(0, 0.38, -1.46), 0.0], [Vector3(0.09, 0.08, 0.2), Vector3(0, 0.52, -1.38), 0.0],
			[Vector3(0.07, 0.34, 0.07), Vector3(0, 0.22, -0.7), 0.0], [Vector3(0.07, 0.34, 0.07), Vector3(0, 0.22, 0.8), 0.0]]:
		out.append(PetShape.box(b[0], at + turn * (b[1] as Vector3), color, Vector3(b[2], turned, 0)))


## True once all of `item` is in.
static func _all_in(rules: JeepRules, parts: Dictionary, item: String) -> bool:
	return int(parts.get(item, 0)) >= int(rules.parts.get(item, 0))


## Little bells, in step with a trot. Made in code (on a worker thread): nothing to license.
static func jingle() -> AudioStreamWAV:
	var n := MIX_RATE * 3 / 2
	var data := PackedByteArray()
	data.resize(n * 2)
	var step := n / 6
	for i in n:
		var k := i / step
		var t := float(i % step) / MIX_RATE
		var loud := 1.0 if k % 2 == 0 else 0.55
		var tone := 2093.0 if k % 3 == 0 else 2349.0
		var s := (sin(TAU * tone * t) + 0.6 * sin(TAU * tone * 1.503 * t) + 0.4 * sin(TAU * tone * 2.17 * t)) * exp(-t * 17.0) * loud * minf(t * 400.0, 1.0)
		data.encode_s16(i * 2, int(clampf(s * 0.3, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	return wav
