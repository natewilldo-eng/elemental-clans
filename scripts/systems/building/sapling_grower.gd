class_name SaplingGrower
extends Node
## HOST ONLY. Saplings grow into trees: after a while each planted sapling is replaced by a trunk and
## a crown of leaves (the same shapes as generated trees, TerrainGenerator.tree_block). Each kind of
## sapling (BlockLibrary.SAPLING_KINDS) grows its own kind of tree, at a height picked from its spot. Growth is a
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

## How much of the wait is left for a sapling planted with a Sprout Charm in the pack (S5-33).
const QUICK := 0.5

## How near the middle of a trunk's place somebody may stand while it grows (blocks).
const CLEAR := 0.8
## S15-6: four elderwood saplings in a square grow into a giant like those of the Ancient Grove.
const SQUARE: Array[Vector3i] = [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(0, 0, 1), Vector3i(1, 0, 1)]

## Emitted when a sapling at `pos` has become a tree.
signal grew(pos: Vector3i)

var building: BuildingController
## Optional Callable(peer: int) -> bool: whether what this player plants grows quickly.
var quick: Callable
## Optional Callable() -> Array of Vector3: the feet of everybody a trunk must not grow around.
var occupied: Callable
## Saplings being watched: position -> seconds until they try to grow.
var waiting: Dictionary = {}


## Starts watching `p_building`: every sapling already in its edit log (a loaded world), and every
## sapling planted from now on.
func setup(p_building: BuildingController) -> void:
	building = p_building
	for key in building.edit_log.chunk_keys():
		var edits: Dictionary = building.edit_log.chunk_edits(key)
		for pos: Vector3i in edits:
			if BlockLibrary.SAPLING_KINDS.has(int(edits[pos])):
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
	var sapling := building.block_at(pos)
	if not BlockLibrary.SAPLING_KINDS.has(sapling):
		waiting.erase(pos)
		return false
	var corner: Variant = square_at(pos, building.block_at) if sapling == BlockLibrary.ELDER_SAPLING else null
	var tree := giant_for(corner) if corner != null else tree_for(pos, sapling)
	var cells := tree_cells(tree)
	var trunk := trunk_of(tree)
	# The trunk above the sapling must be clear; leaves just skip cells that are taken.
	var people: Array = occupied.call() if occupied.is_valid() else []
	for cell: Vector3i in cells:
		if cells[cell] == trunk and ((cell.y != pos.y and building.block_at(cell) != TerrainGenerator.AIR) or _stands_in(people, cell)):
			return false
	waiting.erase(pos)
	building.world_edit(pos, trunk)  # the sapling becomes the bottom of the trunk
	for cell: Vector3i in cells:
		if cell == pos:
			continue
		var current := building.block_at(cell)
		if current == TerrainGenerator.AIR or (current in BlockLibrary.PLANTS and cells[cell] == trunk):
			building.world_edit(cell, int(cells[cell]))  # out-of-bounds cells are simply refused
	grew.emit(pos)
	return true


static func _stands_in(people: Array, cell: Vector3i) -> bool:
	for at: Vector3 in people:
		if absf(at.x - cell.x - 0.5) < CLEAR and absf(at.z - cell.z - 0.5) < CLEAR and at.y > cell.y - 1.8 and at.y < cell.y + 1.0:
			return true
	return false


## The corner (lowest x and z) of a square of four elderwood saplings that the one at `pos` is in, or null.
static func square_at(pos: Vector3i, block_at: Callable) -> Variant:
	for back in SQUARE:
		var corner := pos - back
		if SQUARE.all(func(d: Vector3i) -> bool: return block_at.call(corner + d) == BlockLibrary.ELDER_SAPLING):
			return corner
	return null


## The giant that grows from the square at `corner`: the same every time for the same spot, 9 to 13 blocks of trunk.
static func giant_for(corner: Vector3i) -> Dictionary:
	return {"x": corner.x, "z": corner.z, "base": corner.y, "height": 9 + mini(4, int(TerrainGenerator.roll(corner.y, corner.x, corner.z) * 5.0)),
		"kind": "elder", "radius": 4 + int(TerrainGenerator.roll(corner.x, corner.z, corner.y) * 1.99), "giant": true}


## Grows every sapling being watched now. Returns how many grew.
func grow_all() -> int:
	var count := 0
	for pos: Vector3i in waiting.keys():
		if grow(pos):
			count += 1
	return count


## The tree a `sapling` (block id) at `pos` becomes, as TerrainGenerator.tree_block() takes it. The
## height is the same every time for the same spot: oak 4-6, birch 5-7, pine 6-9, elderwood 5-7.
static func tree_for(pos: Vector3i, sapling: int = BlockLibrary.SAPLING) -> Dictionary:
	var kind: String = BlockLibrary.SAPLING_KINDS.get(sapling, "oak")
	if kind == "palm":  # (S27-5: its shape is in tree_cells)
		return {"x": pos.x, "z": pos.z, "base": pos.y, "height": 6 + int(TerrainGenerator.roll(pos.y, pos.x, pos.z) * 2.99), "kind": kind}
	if kind.begins_with("shroom"):  # (S28-5: the same)
		return {"x": pos.x, "z": pos.z, "base": pos.y, "height": 6 + int(TerrainGenerator.roll(pos.y, pos.x, pos.z) * 5.99), "kind": kind}
	if kind != "oak":
		var size := TerrainGenerator.roll(pos.y, pos.x, pos.z)
		var spans := {"birch": [5, 3, 2], "pine": [6, 4, 3], "elder": [5, 3, 2]}  # min height, range, radius
		var s: Array = spans[kind]
		return {"x": pos.x, "z": pos.z, "base": pos.y, "height": int(s[0]) + mini(int(s[1]) - 1, int(size * int(s[1]))),
			"kind": kind, "radius": int(s[2])}
	var span := TerrainGenerator.TREE_MAX_HEIGHT - TerrainGenerator.TREE_MIN_HEIGHT + 1
	var height := TerrainGenerator.TREE_MIN_HEIGHT + mini(span - 1, int(TerrainGenerator.roll(pos.y, pos.x, pos.z) * span))
	return {"x": pos.x, "z": pos.z, "base": pos.y, "height": height}


## Every trunk and leaf cell of `tree`: position -> block id.
static func tree_cells(tree: Dictionary) -> Dictionary:
	if tree.get("kind", "") == "palm":
		return Sandhallow.palm_cells(Vector3i(int(tree.x), int(tree.base), int(tree.z)), int(tree.height), int(tree.x) * 3 + int(tree.z))
	if str(tree.get("kind", "")).begins_with("shroom"):
		return Underhaven.shroom_cells(Vector3i(int(tree.x), int(tree.base), int(tree.z)), int(tree.height), int(trunk_of(tree, 1)))
	var out := {}
	var top: int = int(tree.base) + int(tree.height) + 1
	var r := 2
	if tree.has("kind"):
		top = TerrainGenerator.tree_top(tree)
		r = int(tree.get("radius", 2)) + 1
	for y in range(int(tree.base), top + 1):
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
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
	if BlockLibrary.SAPLING_KINDS.has(int(delta.id)):
		_watch(pos)
		if quick.is_valid() and quick.call(int(delta.get("by", 0))):
			waiting[pos] = float(waiting[pos]) * QUICK
	else:
		waiting.erase(pos)


func _watch(pos: Vector3i) -> void:
	waiting[pos] = GROW_SECONDS + TerrainGenerator.roll(pos.x, pos.y, pos.z) * GROW_JITTER


## The trunk block of `tree` (LOG for an oak), or (`part` 1) the block of its crown.
static func trunk_of(tree: Dictionary, part := 0) -> int:
	return TerrainGenerator.TREE_BLOCKS.get(tree.get("kind", "oak"), TerrainGenerator.TREE_BLOCKS.oak)[part]
