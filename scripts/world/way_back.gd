class_name WayBack
extends Node3D
## S28-2: the thread of light that leads out of Underhaven again. As long as the player here is below, the way they have come is remembered (loops left out);
## whoever holds the glow thread sees it lie through the dark before them, its light running towards the way up. Only for the player here; never sent or
## saved: who wakes down there, or was carried there, is pointed straight at the nearest way instead.

const ITEM := "glow_thread"
const STEP := 2.5
const MEETS := 3.5
const JUMP := 14.0
const SHOWN := 46
const MOST := 4000

var world_seed := 0
var me: Callable
## Callable() -> String: what the player here holds.
var held: Callable
var trail := PackedVector3Array()
var _beads: MultiMeshInstance3D
var _t := 0.0


func setup(p_seed: int) -> void:
	world_seed = p_seed
	_beads = MultiMeshInstance3D.new()
	_beads.multimesh = MultiMesh.new()
	_beads.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_beads.multimesh.use_colors = true
	var ball := SphereMesh.new()
	ball.radius = 0.07
	ball.height = 0.14
	ball.radial_segments = 8
	ball.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.disable_fog = true
	ball.material = mat
	_beads.multimesh.mesh = ball
	_beads.multimesh.instance_count = SHOWN
	_beads.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beads.custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
	_beads.visible = false
	add_child(_beads)
	set_process(Underhaven.exists())


## `path` with somebody now at `at`: a point every STEP, and where the way crosses itself the loop is gone.
static func walked(path: PackedVector3Array, at: Vector3) -> PackedVector3Array:
	var n := path.size()
	if n == 0:
		return PackedVector3Array([at])
	var far := path[n - 1].distance_to(at)
	if far < STEP:
		return path
	if far > JUMP:
		return PackedVector3Array([at])
	for i in n - 2:
		if path[i].distance_to(at) < MEETS:
			return path.slice(0, i + 1)
	path.append(at)
	return path if path.size() <= MOST else path.slice(path.size() - MOST)


## Where the beads lie for somebody at `at`, from them on towards the way out, one to a block.
func line(at: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var knots := PackedVector3Array([at])
	if trail.size() > 1 and DeepWays.gloom(world_seed, trail[0]) < 1.0:
		for i in range(trail.size() - 1, -1, -1):
			if trail[i].distance_to(at) > 1.0:
				knots.append(trail[i])
	else:
		var ways := DeepWays.near(world_seed, Vector2(at.x, at.z), 420.0).filter(func(w: Dictionary) -> bool: return w.kind != "door" or DeepWays.opened)
		if ways.is_empty():
			return out
		ways.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return Vector2(a.center).distance_squared_to(Vector2(at.x, at.z)) < Vector2(b.center).distance_squared_to(Vector2(at.x, at.z)))
		knots.append(Vector3(ways[0].center.x + 0.5, float(ways[0].foot) + 1.0, ways[0].center.y + 0.5))
	var want := 1.5
	var gone := 0.0
	for i in knots.size() - 1:
		var long := knots[i].distance_to(knots[i + 1])
		while want <= gone + long and out.size() < SHOWN:
			out.append(knots[i].lerp(knots[i + 1], (want - gone) / long))
			want += 1.0
		gone += long
		if out.size() >= SHOWN:
			break
	return out


func _process(delta: float) -> void:
	var p: Node3D = me.call() if me.is_valid() else null
	if p == null:
		return
	var at := p.global_position
	var dark := DeepWays.gloom(world_seed, at)
	if dark <= 0.0:
		trail.clear()
	else:
		trail = walked(trail, at)
	_beads.visible = dark > 0.3 and held.is_valid() and str(held.call()) == ITEM
	if not _beads.visible:
		return
	_t += delta
	var beads := line(at)
	_beads.multimesh.visible_instance_count = beads.size()
	for i in beads.size():
		var wave := 0.5 + 0.5 * cos(i * 0.7 - _t * 7.0)  # (it runs away from the player: that is the way out)
		var size := (0.6 + 1.1 * wave * wave) * minf(1.0, (SHOWN - i) / 12.0)
		var sway := Vector3(sin(i * 0.9 + _t * 1.3), 0.6 * sin(i * 1.7 + _t), cos(i * 1.1 - _t * 1.1)) * 0.09
		_beads.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), beads[i] + Vector3(0, 1.0, 0) + sway))
		_beads.multimesh.set_instance_color(i, Color(0.5, 0.85, 1.0).lerp(Color(1.9, 2.1, 2.2), wave * wave))
