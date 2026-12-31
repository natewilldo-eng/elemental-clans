class_name WaterFlow
extends Node
## HOST ONLY. Flowing water: water runs into the world when the world is changed next to it.
##
## Still water (TerrainGenerator.WATER, the lakes and rivers, and WATERFALL columns) never moves by
## itself. When a block next to water is taken away (or water arrives somewhere new), the open place
## is looked at: water pours down into it from above, or runs in sideways from water that rests on
## something, up to MAX_SPREAD blocks from where it started; falling water starts afresh where it
## lands, so a dug pit fills and a channel cut from a lake fills along its length. Each step moves the
## water one block, so it visibly runs.
##
## Every new water block is an ordinary world edit (BuildingController.world_edit, player id 0) of
## BlockLibrary.FLOWING_WATER: it is broadcast, saved, and reaches late joiners like any other edit,
## so clients never simulate anything. Water never runs back out (no draining) and never washes
## blocks away: it only fills air. A disturbance can fill at most MAX_CELLS before it rests.
##
## Debug: /flow shows what it is doing.

## How far water runs sideways from still water or from where it landed.
const MAX_SPREAD := 4
## Seconds per step (one block of running).
const STEP_SECONDS := 0.25
## Most places looked at in one step.
const MAX_PER_STEP := 96
## Most water blocks one disturbance can make before the water rests.
const MAX_CELLS := 600

var building: BuildingController
## S24-1. Callable(cell) -> bool: water keeps out there (Bellhaven's dome). Optional.
var keeps_dry: Callable
## How far each flowing water block is from where it started (0 = falling or still). Flowing water
## from a saved world has no level: it counts as MAX_SPREAD (it can still fall, not spread).
var levels: Dictionary = {}
## Places to look at next step (in order).
var queue: Dictionary = {}
## Water blocks this disturbance may still make; refilled once the water has rested.
var budget := MAX_CELLS
## Water blocks made since the world started (for /flow).
var made := 0

var _since := 0.0
var _mine := false  # true while this node is making an edit


func setup(p_building: BuildingController) -> void:
	building = p_building
	building.block_changed.connect(_on_block_changed)


func _process(delta: float) -> void:
	_since += delta
	if _since >= STEP_SECONDS:
		_since = 0.0
		step()


const SIDES: Array[Vector3i] = [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]
const AROUND: Array[Vector3i] = [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1),
	Vector3i(0, 1, 0), Vector3i(0, -1, 0)]


## How far water at a block with id `id` (at `pos`) has run: 0 for still or falling water, -1 for
## anything that is not water.
static func level_of(id: int, pos: Vector3i, p_levels: Dictionary) -> int:
	if id == TerrainGenerator.WATER or id == TerrainGenerator.WATERFALL or id == TerrainGenerator.SURF:
		return 0
	if id == BlockLibrary.FLOWING_WATER:
		return int(p_levels.get(pos, MAX_SPREAD))
	return -1


## The level water would have if it ran into `cell` now, or -1 if it does not. `block_at`:
## Callable(Vector3i) -> int.
static func fill_level(cell: Vector3i, block_at: Callable, p_levels: Dictionary) -> int:
	if int(block_at.call(cell)) != TerrainGenerator.AIR:
		return -1
	var above := cell + Vector3i.UP
	if level_of(int(block_at.call(above)), above, p_levels) >= 0:
		return 0  # pouring down
	var best := -1
	for s: Vector3i in SIDES:
		var n := cell + s
		var l := level_of(int(block_at.call(n)), n, p_levels)
		if l < 0 or l >= MAX_SPREAD:
			continue
		if int(block_at.call(n + Vector3i.DOWN)) == TerrainGenerator.AIR:
			continue  # water over a drop falls rather than running sideways
		if best < 0 or l + 1 < best:
			best = l + 1
	return best


## Looks at a place next step, the places around it, and the places beside the one above it (water
## above that was over a drop may now rest on this and run sideways).
func disturb(pos: Vector3i) -> void:
	queue[pos] = true
	for a: Vector3i in AROUND:
		queue[pos + a] = true
	for s: Vector3i in SIDES:
		queue[pos + Vector3i.UP + s] = true


## One step: fills the places water runs into now. Returns how many it filled.
func step() -> int:
	if building == null:
		return 0
	if queue.is_empty():
		budget = MAX_CELLS  # the water has rested
		return 0
	var cells: Array = queue.keys().slice(0, MAX_PER_STEP)
	for c: Vector3i in cells:
		queue.erase(c)
	# Decide every place from the world as it was before this step, so water runs one block a step.
	var at := building.block_at
	var fills: Array = []
	for c: Vector3i in cells:
		var l := fill_level(c, at, levels)
		if l >= 0 and not (keeps_dry.is_valid() and keeps_dry.call(c)):
			fills.append([c, l])
	var n := 0
	for fl: Array in fills:
		if budget <= 0:
			queue.clear()
			break
		var c: Vector3i = fl[0]
		var l: int = fl[1]
		_mine = true
		var r := building.world_edit(c, BlockLibrary.FLOWING_WATER)
		_mine = false
		if r.ok:
			levels[c] = l
			budget -= 1
			made += 1
			n += 1
			disturb(c)
	return n


func _on_block_changed(pos: Vector3i, _old: int, new_id: int) -> void:
	if new_id != BlockLibrary.FLOWING_WATER:
		levels.erase(pos)
	if _mine:
		return  # step() disturbs around its own water
	# Something changed: water next to it may run in (only matters if water is about).
	for a: Vector3i in AROUND:
		if BlockLibrary.is_water(building.block_at(pos + a)):
			disturb(pos)
			return
