class_name LandScout
extends Node
## S22-3: the land is ready where a player is going, not only where they are. In a plane, on a kite or in a fast jeep the
## place the land is loaded round (their VoxelViewer) runs ahead of them and stays down near the ground, instead of high up
## where most of what it loads is sky; and one more thread works out the columns that come next, only then.
## Only for the player here; nothing is sent.

## Slower than this (blocks a second) the viewer stays with the player; from FAST on it runs LEAD seconds ahead.
const SLOW := 8.0
const FAST := 14.0
const LEAD := 2.0
const MOST_LEAD := 44.0
## At speed only a layer this far up and down round the ground is loaded: the sky above and the rock below take as long to make.
## The viewer is held over the ground by this share of how far it loads.
const LAYER := 30.0
const ABOVE := 0.4
const HELPERS := 1
const SQUARE := 16

## Callable() -> the player here, or null.
var who: Callable
var viewer: VoxelViewer
var generator: SeedVoxelGenerator
var world_seed := 0

## S28-1: see depth(); looked at now and then.
var _depth := INF
var _look := 0.0
var _fast := false
var speed := Vector3.ZERO
var _ratio := 0.0  # (the viewer's own share of up and down)
var _last := Vector3.INF
var _tasks: Array[int] = []
var _taken: Dictionary = {}  # squares given to a helper: Vector2i -> true


func setup(p_who: Callable, p_generator: SeedVoxelGenerator, p_seed: int) -> void:
	who = p_who
	generator = p_generator
	world_seed = p_seed


## Where the land is to be loaded round for somebody at `at` who moves at `v`. `ground`: Callable(x, z) -> its height;
## `reach`: how far up and down is loaded.
## A height nobody has worked out yet is null.
static func aim(at: Vector3, v: Vector3, reach: float, ground: Callable) -> Vector3:
	var flat := Vector3(v.x, 0, v.z)
	var fast := smoothstep(SLOW, FAST, flat.length())
	var out := at + (flat * LEAD * fast).limit_length(MOST_LEAD)
	var here: Variant = ground.call(floori(at.x), floori(at.z))
	var there: Variant = ground.call(floori(out.x), floori(out.z))
	if here == null and there == null:
		here = TerrainGenerator.BASE_HEIGHT
	out.y = minf(at.y, maxf(here if here != null else there, there if there != null else here) + reach * ABOVE)
	return out


## The squares a helper should work out next, the nearest to where they are needed first: those round `at`, moving at `v`.
static func squares(at: Vector3, v: Vector3, view: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var way := Vector2(v.x, v.z).normalized()
	var mid := Vector2(at.x, at.z)
	var r := ceili(view / SQUARE) + 2
	var c := Vector2i((mid / SQUARE).floor())
	for z in range(c.y - r, c.y + r + 1):
		for x in range(c.x - r, c.x + r + 1):
			var off := (Vector2(x, z) + Vector2(0.5, 0.5)) * SQUARE - mid
			if off.dot(way) > -SQUARE and off.length() < view + SQUARE * 2:
				out.append(Vector2i(x, z) * SQUARE)
	mid -= Vector2.ONE * (SQUARE / 2.0)  # (from their middles)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return Vector2(a).distance_squared_to(mid) < Vector2(b).distance_squared_to(mid))
	return out


## S28-1: how far down (and up) the land is loaded round somebody at `at`, who had `was` until now: not as far as the caverns of Underhaven, whose tops would be
## drawn without anybody seeing them, unless they are near a way down or deep in the ground. It changes in steps: one who walks up and down hills loads nothing anew.
static func depth(world_seed_: int, at: Vector3, view: float, was: float) -> float:
	if not Underhaven.exists() or at.y < -24.0 or not DeepWays.near(world_seed_, Vector2(at.x, at.z), 30.0).is_empty():
		return view
	var want := clampf(at.y - Underhaven.FROM - 6.0, minf(64.0, view), view)
	return want if absf(want - was) > 14.0 or was > view else was


func _process(delta: float) -> void:
	var player: Node3D = who.call()
	if player == null or delta <= 0.0:
		return
	if viewer == null or not is_instance_valid(viewer):
		viewer = player.get_node_or_null("VoxelViewer")
		if viewer == null:
			return
		_ratio = viewer.view_distance_vertical_ratio
	var at := player.global_position
	var step := (at - _last) / delta if _last != Vector3.INF else Vector3.ZERO
	_last = at
	# (being carried off somewhere else at once is not speed)
	speed = speed.lerp(step, 1.0 - exp(-delta * 3.0)) if step.length() < 60.0 else Vector3.ZERO
	_look -= delta
	if _look <= 0.0:
		_look = 0.3
		_depth = depth(world_seed, at, viewer.view_distance, _depth)
	var fast := Vector2(speed.x, speed.z).length() > (SLOW if _fast else FAST)
	_fast = fast and not DeepWays.on_the_way(world_seed, at)
	var ratio := minf(_ratio, (minf(LAYER, _depth) if _fast else _depth) / viewer.view_distance)
	if not is_equal_approx(ratio, viewer.view_distance_vertical_ratio):
		viewer.view_distance_vertical_ratio = ratio
	var high := StormIsles.here(world_seed, at)  # (S23-2: up there the isles are the ground)
	viewer.global_position = aim(at, speed, viewer.view_distance * ratio,
		func(x: int, z: int) -> Variant: return StormIsles.LEVEL - 8 if high else TerrainGenerator.known_height(world_seed, x, z))
	_help()


func _help() -> void:
	for id: int in _tasks.duplicate():
		if WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			_tasks.erase(id)
	if generator == null or Vector2(speed.x, speed.z).length() < FAST - 2.0:
		_taken.clear()
		return
	if _tasks.size() >= HELPERS:
		return
	if _taken.size() > 600:
		_taken.clear()
	for square: Vector2i in squares(viewer.global_position + Vector3(speed.x, 0, speed.z), speed, viewer.view_distance):
		if _taken.has(square) or generator.knows(square):
			continue
		_taken[square] = true
		_tasks.append(WorkerThreadPool.add_task(generator.prepare.bind(square), false, "land ahead"))
		if _tasks.size() >= HELPERS:
			return


func _exit_tree() -> void:
	for id: int in _tasks:
		WorkerThreadPool.wait_for_task_completion(id)
	_tasks.clear()
