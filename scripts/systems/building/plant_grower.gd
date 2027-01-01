class_name PlantGrower
extends Node
## HOST ONLY (S5-6). Slow growth in the world players have changed, one block at a time:
## - grass (or moss) spreads onto bare dirt beside it that is open to the sky,
## - vines a player hung, or cut short, grow down their wall,
## - a berry bush whose berries were picked bears new ones,
## - crops grow on wet soil, and fields get wet from water near them or rain, and dry out without (S9-4, Farming).
## Each change is an ordinary world edit (BuildingController.world_edit): saved, sent to everyone, and
## clients work nothing out. Land nobody has touched never changes, so a world stays its seed plus its edits.
##
## Every edit has the places around it looked at (a few per frame, `to_look`); those where something can
## grow wait their time in `waiting`. The waits are not saved: after Continue they start again.
## Saplings have their own node (SaplingGrower).

## Seconds of play before each thing grows, plus up to as much again (by place, so it is never all at once).
const GRASS_SECONDS := 60.0
const VINE_SECONDS := 90.0
const BERRY_SECONDS := 240.0
const CACTUS_SECONDS := 200.0  # for each block, and for the fruit (S27-5)
const CACTUS_HIGH := 3
const CROP_SECONDS := 100.0  # for each stage
const SOAK_SECONDS := 3.0
const DRY_SECONDS := 260.0
## Fields are looked at again this often: water may have come or gone, or rain.
const FIELD_SECONDS := 10.0
## Seconds before a place where nothing could grow yet (dirt under a roof) is tried again.
const RETRY_SECONDS := 60.0
const STEP_SECONDS := 0.25
## Most places tried in one step (looking for open sky takes a little time), and looked at in one frame.
const TRIES_PER_STEP := 2
const LOOKS_PER_FRAME := 10
## No more is looked at in a frame once this much time has gone.
const FRAME_USEC := 400
## Water reaches a field this far (Farming.water_near).
const AROUND := 4
const NEAR := 64.0
## Vines grow until this many hang under one another.
const VINE_LENGTH := 10

## Emitted when something has grown: the cell, and what is there now.
signal grew(pos: Vector3i, id: int)

var building: BuildingController
## The highest thing the seed itself puts in column x, z (tests replace it).
var top_of: Callable
## Places to look at (a set, in order), and places where something is growing -> when it is due (`_now`).
var to_look: Dictionary = {}
## The fields there are (a set of cells).
var fields: Dictionary = {}
## Callable() -> bool: whether it rains now. Optional.
var raining: Callable
## S23-5: Callable(pos: Vector3) -> String: what a small wind tower makes of the weather there ("": nothing). Optional.
var tower_weather: Callable
var waiting: Dictionary = {}

## HOST. Callable() -> Array of positions of the players. Not set (tests): everything is looked at, wherever it is.
var players: Callable
var _far: Dictionary = {}  # chunk -> places to look at once somebody is near
var _since_far := 0.0
var _soil: Dictionary = {}  # what was growing when the world was saved, until _known is there
var _known: Dictionary = {}  # the worker thread's until its task is done
var _stop: Dictionary = {}
var _task := -1
var _now := 0.0
var _round: Array = []  # fields still to look at this time round
var _round_at := 0.0
var _since := 0.0


## Starts watching `p_building`, and everything players have already changed (a loaded world).
func setup(p_building: BuildingController) -> void:
	building = p_building
	if not top_of.is_valid():
		var world_seed := building.edit_log.world_seed
		top_of = func(x: int, z: int) -> int: return int(TerrainGenerator.column_at(world_seed, x, z).top)
	for key in building.edit_log.chunk_keys():
		var edits: Dictionary = building.edit_log.chunk_edits(key)
		for pos: Vector3i in edits:
			var id := int(edits[pos])
			if id == TerrainGenerator.AIR:  # something was taken away: from over dirt, or from under vines
				for at: Vector3i in [pos + Vector3i.DOWN, pos + Vector3i.UP]:
					if players.is_valid():
						var c := WorldEditLog.chunk_of(at)
						if not _far.has(c):
							_far[c] = []
						_far[c].append(at)
					else:
						to_look[at] = true
			elif _grows(id):
				if players.is_valid():
					_soil[pos] = true
				else:
					to_look[pos] = true
			if Farming.is_farmland(id):
				fields[pos] = true
	if not _soil.is_empty():
		var columns := {}
		for pos: Vector3i in _soil:
			for dx in range(-AROUND, AROUND + 1):
				for dz in range(-AROUND, AROUND + 1):
					if fields.has(pos) or absi(dx) + absi(dz) <= 1:
						columns[Vector2i(pos.x + dx, pos.z + dz)] = true
		_task = WorkerThreadPool.add_task(_ask_seed.bind(building.edit_log.world_seed, columns.keys().slice(0, BuildingController.COLUMNS_KEPT / 2), _known, _stop), false, "gardens")
	building.edit_applied.connect(_on_edit)
	building.watered.connect(watered)


## WORKER THREAD. What the seed has round everything that was growing when the world was saved (S18-1: the first look at a garden far off
## held the game up for up to 440 ms).
static func _ask_seed(world_seed: int, columns: Array, out: Dictionary, stop: Dictionary) -> void:
	for c: Vector2i in columns:
		if stop.has("now"):
			return
		out[c] = TerrainGenerator.column_at(world_seed, c.x, c.y)


func _end_task() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _exit_tree() -> void:
	_stop["now"] = true
	_end_task()


func _process(delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		_end_task()
		building.remember_columns(_known)
		_known = {}
		to_look.merge(_soil)
		_soil = {}
	_since_far += delta
	if _since_far >= 1.0:
		_since_far = 0.0
		come_near()
	look(LOOKS_PER_FRAME, FRAME_USEC)
	look_at_fields()
	_since += delta
	if _since >= STEP_SECONDS:
		advance(_since)
		_since = 0.0


## S18-1: the places where something was dug away before wait until somebody comes near: a world that has been played for long
## has tens of thousands, and the seed takes its time over land that is not loaded.
func come_near() -> void:
	if _far.is_empty():
		return
	var all: Array = players.call()
	for c: Vector3i in _far.keys():
		var middle := (Vector3(c) + Vector3.ONE * 0.5) * WorldEditLog.CHUNK_SIZE
		if all.any(func(at: Vector3) -> bool: return at.distance_to(middle) < NEAR) and building.is_land_there(Vector3i(middle), WorldEditLog.CHUNK_SIZE / 2 + 2):
			for at: Vector3i in _far[c]:
				to_look[at] = true
			_far.erase(c)


## Looks at up to `count` places of `to_look`; stops after `usec` (0: never).
func look(count: int, usec: int = 0) -> void:
	var until := Time.get_ticks_usec() + usec
	var now_at: Array[Vector3i] = []
	for pos: Vector3i in to_look:
		if now_at.size() >= count:
			break
		now_at.append(pos)
	for pos in now_at:
		if usec > 0 and Time.get_ticks_usec() > until:
			return
		to_look.erase(pos)
		if waiting.has(pos):
			continue
		var wait := _wait_for(building.block_at(pos))
		if wait > 0.0 and not what_grows(pos).is_empty():
			waiting[pos] = _now + wait * (1.0 + TerrainGenerator.roll(pos.x, pos.y, pos.z))


## One field a frame, and all of them again after FIELD_SECONDS.
func look_at_fields() -> void:
	if not _round.is_empty():
		to_look[_round.pop_back()] = true
	elif not fields.is_empty() and _now >= _round_at:
		_round = fields.keys()
		_round_at = _now + FIELD_SECONDS


## Somebody watered the field at `pos`: it is as wet as can be.
func watered(pos: Vector3i) -> void:
	waiting.erase(pos)
	to_look[pos] = true


## `seconds` pass: grows what is due, at most TRIES_PER_STEP places. Returns how many grew.
func advance(seconds: float) -> int:
	_now += seconds
	var due: Array[Vector3i] = []
	for pos: Vector3i in waiting:
		if float(waiting[pos]) <= _now:
			due.append(pos)
			if due.size() >= TRIES_PER_STEP:
				break
	var count := 0
	for pos in due:
		if grow(pos):
			count += 1
	return count


## Grows what can grow at `pos` now. Returns true if something did.
func grow(pos: Vector3i) -> bool:
	waiting.erase(pos)
	var made := what_grows(pos)
	if made.is_empty():
		return false  # dug up, built over or eaten into since: an edit there will have it looked at again
	if building.block_at(pos) == TerrainGenerator.DIRT and not open_sky(pos):
		waiting[pos] = _now + RETRY_SECONDS
		return false
	if not building.world_edit(made.at, int(made.id)).ok:
		return false
	grew.emit(made.at, int(made.id))
	return true


## Grows everything waiting now, whatever its time (the /grow debug command). Returns how many grew.
func grow_all() -> int:
	look(to_look.size())
	var count := 0
	for pos: Vector3i in waiting.keys():
		if building.block_at(pos) != Farming.FARMLAND_WET and grow(pos):
			count += 1
	return count


func _rains_on(pos: Vector3i) -> bool:
	var made: String = tower_weather.call(Vector3(pos)) if tower_weather.is_valid() else ""
	return made == Weather.RAIN if made != "" else raining.is_valid() and bool(raining.call())


## What the block at `pos` would grow: {at: the cell that changes, id: into what}, or {}. (Whether dirt has
## open sky is left to grow(): it takes longer.)
func what_grows(pos: Vector3i) -> Dictionary:
	var id := building.block_at(pos)
	if id == TerrainGenerator.BERRY_BUSH:
		return {"at": pos, "id": TerrainGenerator.RIPE_BERRY_BUSH}
	if id == TerrainGenerator.CACTUS:
		return cactus_grows(pos, building.block_at)
	if Farming.is_crop(id):
		return {"at": pos, "id": id + 1} if not Farming.is_ripe(id) and building.block_at(pos + Vector3i.DOWN) == Farming.FARMLAND_WET else {}
	if Farming.is_farmland(id):
		var wet: bool = Farming.water_near(pos, building.block_at) or (_rains_on(pos) and open_sky(pos))
		if wet == (id == Farming.FARMLAND_WET):
			return {}
		return {"at": pos, "id": Farming.FARMLAND_WET if wet else Farming.FARMLAND}
	if id == TerrainGenerator.DIRT:
		var spread := _green_beside(pos) if _bare(building.block_at(pos + Vector3i.UP)) else TerrainGenerator.AIR
		return {"at": pos, "id": spread} if spread != TerrainGenerator.AIR else {}
	if BlockLibrary.is_vine(id):
		var below := pos + Vector3i.DOWN
		if building.block_at(below) != TerrainGenerator.AIR \
				or not BuildingController.is_solid(building.block_at(below + BlockLibrary.DIRS[BlockLibrary.way_of(id)])):
			return {}
		var length := 1
		while length < VINE_LENGTH and BlockLibrary.is_vine(building.block_at(pos + Vector3i(0, length, 0))):
			length += 1
		return {"at": below, "id": id} if length < VINE_LENGTH else {}
	return {}


## S27-5: what the cactus at `pos` does next: {at, id} or {}. Only its tip grows, only on sand: up to CACTUS_HIGH, then it bears fruit.
static func cactus_grows(pos: Vector3i, block_at: Callable) -> Dictionary:
	if int(block_at.call(pos + Vector3i.UP)) != TerrainGenerator.AIR:
		return {}
	var high := 1
	while high <= 8 and int(block_at.call(pos + Vector3i.DOWN * high)) == TerrainGenerator.CACTUS:
		high += 1
	if not int(block_at.call(pos + Vector3i.DOWN * high)) in BlockLibrary.BEACH:
		return {}
	return {"at": pos + Vector3i.UP, "id": TerrainGenerator.CACTUS} if high < CACTUS_HIGH else {"at": pos, "id": TerrainGenerator.FRUIT_CACTUS}


## True if nothing over the dirt at `pos` keeps the sky off it. Glass, leaves and plants let it through.
func open_sky(pos: Vector3i) -> bool:
	var top: int = top_of.call(pos.x, pos.z)
	for y in range(pos.y + 1, building.edit_log.max_y + 1):
		var at := Vector3i(pos.x, y, pos.z)
		var id := building.block_at(at) if y <= top else building.edit_log.get_block(at)
		if id != WorldEditLog.NO_EDIT and not _lets_sky_through(id):
			return false
	return true


static func _lets_sky_through(id: int) -> bool:
	return (BlockLibrary.walk_through(id) and not BlockLibrary.is_water(id)) or id == BlockLibrary.GLASS or id in LEAVES

const LEAVES := [TerrainGenerator.LEAVES, TerrainGenerator.BIRCH_LEAVES, TerrainGenerator.PINE_NEEDLES,
	TerrainGenerator.ELDER_LEAVES, TerrainGenerator.SILVER_LEAVES]


## True if `id`, right on top of dirt, leaves it bare enough for grass.
static func _bare(id: int) -> bool:
	return BlockLibrary.walk_through(id) and not BlockLibrary.is_water(id)


## GRASS or MOSS if there is some beside `pos` (level with it, or one up or down),
## else AIR.
func _green_beside(pos: Vector3i) -> int:
	for dy: int in [0, 1, -1]:
		for d: Vector3i in WaterFlow.SIDES:
			var id := building.block_at(pos + d + Vector3i(0, dy, 0))
			if id == TerrainGenerator.GRASS or id == TerrainGenerator.MOSS:
				return id
	return TerrainGenerator.AIR


static func _grows(id: int) -> bool:
	return _wait_for(id) > 0.0


static func _wait_for(id: int) -> float:
	if id == TerrainGenerator.DIRT:
		return GRASS_SECONDS
	if id == TerrainGenerator.BERRY_BUSH:
		return BERRY_SECONDS
	if id == TerrainGenerator.CACTUS:
		return CACTUS_SECONDS
	if Farming.is_crop(id):
		return CROP_SECONDS if not Farming.is_ripe(id) else 0.0
	if Farming.is_farmland(id):
		return SOAK_SECONDS if id == Farming.FARMLAND else DRY_SECONDS
	return VINE_SECONDS if BlockLibrary.is_vine(id) else 0.0


## An edit can matter to its own cell, the ones over and under it, and the dirt around it.
func _on_edit(delta: Dictionary) -> void:
	var pos := Vector3i(int(delta.x), int(delta.y), int(delta.z))
	var id := int(delta.id)
	if _wait_for(id) <= 0.0 or Farming.is_farmland(id) or Farming.is_crop(id):  # (what waits there was for the block before it)
		waiting.erase(pos)
	if Farming.is_farmland(id):
		fields[pos] = true
	else:
		fields.erase(pos)
	to_look[pos] = true
	to_look[pos + Vector3i.DOWN] = true
	to_look[pos + Vector3i.UP] = true
	if id == TerrainGenerator.GRASS or id == TerrainGenerator.MOSS:
		for d: Vector3i in WaterFlow.SIDES:
			for dy in [-1, 0, 1]:
				to_look[pos + d + Vector3i(0, dy, 0)] = true
