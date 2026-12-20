class_name SaplingGrower
extends Node
## HOST ONLY. Saplings grow into trees: after a while each planted sapling is replaced by a trunk and
## a crown of leaves (the same shape as generated trees, TerrainGenerator.tree_block). Growth is a
## world edit (BuildingController.world_edit), so it is recorded, saved and sent to every player
## like a player's edit.
##
## Leaves only fill empty cells: a tree never overwrites anything a player built. If the trunk's
## space is blocked, the sapling waits and tries again later.
##
## Growth timers are saved with the world (to_save / load_timers), so a half-grown sapling keeps its
## progress after Continue. A sapling the save does not list starts its wait again.

## Seconds of play before a sapling grows, plus up to GROW_JITTER more so a row of saplings planted
## together does not grow in the same instant.
const GROW_SECONDS := 90.0
const GROW_JITTER := 30.0
## Seconds before a blocked sapling tries again.
const RETRY_SECONDS := 20.0

## Emitted when a sapling at `pos` has become a tree.
signal grew(pos: Vector3i)

var building: BuildingController
## Saplings being watched: position -> seconds until they try to grow.
var waiting: Dictionary = {}


## Starts watching `p_building`: every sapling already in its edit log (a loaded world), and every
## sapling planted from now on.
func setup(p_building: BuildingController) -> void:
	building = p_building
	for key in building.edit_log.chunk_keys():
		var edits: Dictionary = building.edit_log.chunk_edits(key)
		for pos: Vector3i in edits:
			if int(edits[pos]) == BlockLibrary.SAPLING:
				_watch(pos)
	building.edit_applied.connect(_on_edit)


func _process(delta: float) -> void:
	advance(delta)


## Moves every timer on by `seconds` and grows the saplings whose time has come. Returns how many
## grew.
func advance(seconds: float) -> int:
	var due: Array[Vector3i] = []
	for pos: Vector3i in waiting:
		waiting[pos] = float(waiting[pos]) - seconds
		if float(waiting[pos]) <= 0.0:
			due.append(pos)
	var count := 0
	for pos in due:
		if grow(pos):
			count += 1
		elif waiting.has(pos):
			waiting[pos] = RETRY_SECONDS
	return count


## Grows the sapling at `pos` now, if it is still there and its trunk has room. Returns true if a tree
## grew. (Also used by the /grow debug command.)
func grow(pos: Vector3i) -> bool:
	if building.block_at(pos) != BlockLibrary.SAPLING:
		waiting.erase(pos)
		return false
	var tree := tree_for(pos)
	var cells := tree_cells(tree)
	# The trunk above the sapling must be clear; leaves just skip cells that are taken.
	for cell: Vector3i in cells:
		if cells[cell] == TerrainGenerator.LOG and cell != pos and building.block_at(cell) != TerrainGenerator.AIR:
			return false
	waiting.erase(pos)
	building.world_edit(pos, TerrainGenerator.LOG)  # the sapling becomes the bottom of the trunk
	for cell: Vector3i in cells:
		if cell == pos:
			continue
		var current := building.block_at(cell)
		if current == TerrainGenerator.AIR or (current == TerrainGenerator.FLOWER and cells[cell] == TerrainGenerator.LOG):
			building.world_edit(cell, int(cells[cell]))  # out-of-bounds cells are simply refused
	grew.emit(pos)
	return true


## Grows every sapling being watched now. Returns how many grew.
func grow_all() -> int:
	var count := 0
	for pos: Vector3i in waiting.keys():
		if grow(pos):
			count += 1
	return count


## The tree a sapling at `pos` becomes: {x, z, base, height} as TerrainGenerator.tree_block() takes.
## The height (4-6) is the same every time for the same spot.
static func tree_for(pos: Vector3i) -> Dictionary:
	var span := TerrainGenerator.TREE_MAX_HEIGHT - TerrainGenerator.TREE_MIN_HEIGHT + 1
	var height := TerrainGenerator.TREE_MIN_HEIGHT + mini(span - 1, int(TerrainGenerator.roll(pos.y, pos.x, pos.z) * span))
	return {"x": pos.x, "z": pos.z, "base": pos.y, "height": height}


## Every LOG and LEAVES cell of `tree`: position -> block id.
static func tree_cells(tree: Dictionary) -> Dictionary:
	var out := {}
	var top: int = int(tree.base) + int(tree.height) + 1
	for y in range(int(tree.base), top + 1):
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				var x: int = int(tree.x) + dx
				var z: int = int(tree.z) + dz
				var id := TerrainGenerator.tree_block(tree, x, y, z)
				if id != TerrainGenerator.AIR:
					out[Vector3i(x, y, z)] = id
	return out


## How long each watched sapling still has: [[x, y, z, seconds_left], ...] (WorldSaver `saplings`).
func to_save() -> Array:
	var out: Array = []
	for pos: Vector3i in waiting:
		out.append([pos.x, pos.y, pos.z, snappedf(float(waiting[pos]), 0.1)])
	return out


## Restores saved timers (WorldSaver.saplings_from) for saplings already being watched. Call after
## setup(). Entries for spots with no sapling are ignored; times are kept within the normal wait.
func load_timers(timers: Array) -> void:
	for e: Array in timers:
		var pos := Vector3i(int(e[0]), int(e[1]), int(e[2]))
		if waiting.has(pos):
			waiting[pos] = clampf(float(e[3]), 0.0, GROW_SECONDS + GROW_JITTER)


func _on_edit(delta: Dictionary) -> void:
	var pos := Vector3i(int(delta.x), int(delta.y), int(delta.z))
	if int(delta.id) == BlockLibrary.SAPLING:
		_watch(pos)
	else:
		waiting.erase(pos)


func _watch(pos: Vector3i) -> void:
	waiting[pos] = GROW_SECONDS + TerrainGenerator.roll(pos.x, pos.y, pos.z) * GROW_JITTER
