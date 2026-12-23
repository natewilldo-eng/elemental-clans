class_name FarPlaces
extends Node3D
## S5-2: brings the places of the wider world (Regions) to life as players come near: notes and chests
## (StructureSync; those in sea caves too, Coast), a waterfall's mist and sound, a glade's glow and fireflies. Every peer does this
## for every player it can see, from the seed, so nothing is sent. The blocks themselves are terrain.

## How near a player must come (blocks), and how often that is looked at (seconds). The furthest view
## is 128 blocks.
const REACH := 170.0
const CHECK_SECONDS := 1.0
## How much further than REACH is looked at in advance.
const AHEAD := 60.0

var world_seed := 0
var structures: StructureSync
var puzzles: PuzzleSync
var npcs: NpcSync
## S6-9: favors and news (null: none).
var villages: VillageSync
## The light blocks (BlockLights.chooser): the dark mist and gloomwisps keep out of every village (S5-12).
var lights: LightChooser
## Callable() -> float: the hour of day now.
var hour: Callable
## Callable() -> Dictionary: peer -> Node3D, the players' bodies.
var bodies: Callable
## The ids of the places already brought to life.
var awake: Dictionary = {}
## The middles of the villages awake -> how far the mist keeps from each.
var keep_out: Dictionary = {}

var _since := CHECK_SECONDS
var _task := -1


func _process(delta: float) -> void:
	_since += delta
	if _since < CHECK_SECONDS or (_task >= 0 and not WorkerThreadPool.is_task_completed(_task)):
		return
	_since = 0.0
	_end_task()
	var at: Array[Vector3] = []
	for body: Node3D in (bodies.call() as Dictionary).values():
		at.append(body.global_position)
		if wake_near(body.global_position, 1) > 0:
			_since = CHECK_SECONDS  # (one place a frame: there may be more)
			return
	# What is a little further on is worked out on a worker thread and remembered, so that it is quick when they get there (S6-7).
	_task = WorkerThreadPool.add_task(_look_ahead.bind(world_seed, at), false, "far places")


## WORKER THREAD. Asks the seed for all that wake_near() will ask of it, further out.
static func _look_ahead(p_seed: int, at: Array[Vector3]) -> void:
	for pos in at:
		var c := Vector2(pos.x, pos.z)
		for p: Dictionary in Regions.places_near(p_seed, c, REACH + AHEAD):
			if p.kind == Regions.VILLAGE and not (p.structures as Array).is_empty():
				VillagePeople.people(p_seed, p)
		for h: Dictionary in Ruins.hearts_near(p_seed, c, REACH + AHEAD):
			Ruins.heart_placement(p_seed, h)
		for g: Dictionary in Grottoes.near(p_seed, c, REACH + AHEAD):
			Grottoes.things_of(g)
		for cave: Dictionary in Coast.caves_near(p_seed, c, REACH + AHEAD):
			Coast.chest_of(cave)


func _end_task() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_end_task()
		Catacombs.finish_tasks()  # (nothing may be left running when the game closes)


## Brings the places near `pos` to life that are not yet, `most` of them (0: all). Returns how many.
func wake_near(pos: Vector3, most: int = 0) -> int:
	var before := awake.size()
	var enough := func() -> bool: return most > 0 and awake.size() - before >= most
	for p: Dictionary in Regions.places_near(world_seed, Vector2(pos.x, pos.z), REACH):
		if awake.has(p.id):
			continue
		awake[p.id] = true
		for s: StructurePlacer.Placement in p.structures:
			structures.add_placement(s)
		if p.kind == Regions.VILLAGE and not (p.structures as Array).is_empty():
			if npcs != null:
				var people := VillagePeople.people(world_seed, p)
				npcs.add_village(p.structures[0], people)
				if villages != null:
					villages.wake(p, people)
			keep_out[Vector3i(p.center.x, p.floor, p.center.y)] = Villages.PEACE
			if lights != null:
				lights.beacons.merge(keep_out)
		if p.has("falls"):
			add_child(WaterfallEffects.make(p.falls))
		if p.has("glade"):
			var fx := GladeEffects.make(p.glade)
			fx.hour = hour
			add_child(fx)
		if enough.call():
			return awake.size() - before
	for h: Dictionary in Ruins.hearts_near(world_seed, Vector2(pos.x, pos.z), REACH):
		if not awake.has(h.id):
			awake[h.id] = true
			var heart := Ruins.heart_placement(world_seed, h)
			structures.add_placement(heart)
			if puzzles != null:
				puzzles.add_placement(heart)
			if enough.call():
				return awake.size() - before
	for u: Dictionary in Catacombs.near(world_seed, Vector2(pos.x, pos.z), REACH, false):
		if not awake.has(u.id):
			awake[u.id] = true
			structures.add_placement(Catacombs.things_of(u))
			if enough.call():
				return awake.size() - before
	for g: Dictionary in Grottoes.near(world_seed, Vector2(pos.x, pos.z), REACH):
		if not awake.has(g.id):
			awake[g.id] = true
			structures.add_placement(Grottoes.things_of(g))
			add_child(GrottoEffects.make(world_seed, g))
			if enough.call():
				return awake.size() - before
	for cave: Dictionary in Coast.caves_near(world_seed, Vector2(pos.x, pos.z), REACH):
		if awake.has(cave.id):
			continue
		awake[cave.id] = true
		var chest := Coast.chest_of(cave)
		if chest != null:
			structures.add_placement(chest)
	return awake.size() - before
