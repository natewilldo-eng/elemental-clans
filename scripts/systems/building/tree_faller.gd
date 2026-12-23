class_name TreeFaller
extends Node
## HOST ONLY (S6-15). A tree whose trunk has been cut through does not hang in the air: what is over the cut fades away, a
## few blocks at a time, as ordinary world edits (BuildingController.world_edit).
##
## Which blocks are one tree is known exactly: a wild tree from the seed (TerrainGenerator.column_at), a grown one from
## where its sapling stood (SaplingGrower.tree_for). So leaves a player put up are never touched, nor is a neighbour's
## crown. Each level of the trunk holds what is over it while anything solid stands there (a post put in its place will
## do). A tree that somebody built onto is left as it is.
##
## Nothing is saved: after Continue, every place where a block was taken away is looked at again.

## Seconds after the last cut before the top goes: with trunk left hanging (time to fetch it), and with none.
const HANGING_SECONDS := 25.0
const BARE_SECONDS := 3.0
const STEP_SECONDS := 0.15
## Most blocks that go in one step, over all trees; and places looked at in one frame.
const BLOCKS_PER_STEP := 4
const LOOKS_PER_FRAME := 6
const NEAR := 48.0  # (the land is loaded that far at every setting)
## No more is looked at in a frame, and no more of a big tree worked out, once this much time has gone.
const FRAME_USEC := 2000
## From the lowest block of a tree that grows from a sapling to its tip, at most.
const GROWN_REACH := 11
## How much of a crown must be there to know a grown tree by it.
const LIKENESS := 0.5

## Emitted when the last loose block of a tree is gone.
signal fell(base: Vector3i)

var building: BuildingController
## Callable() -> Array of positions of the players: trees further than NEAR from them all wait until somebody comes (the
## seed takes its time over land that nobody is near, S6-7). Not set: none wait.
var players: Callable
## Places to look at (a set, in order).
var to_look: Dictionary = {}
## Trees that were cut: _key() -> {tree, cells, trunk, wild, left: seconds, cut: the level it was cut at, rest: what is
## still to go, the next one last}.
var falling: Dictionary = {}

var _since := 0.0
## Trees whose loose blocks are being worked out, a little each frame: _key() -> {one, left: cells to look at, out}.
var _sorting: Dictionary = {}
## The last few trees looked at (a big one is cut many times): _key() -> as trees_at() gives them.
var _known: Dictionary = {}
var _task := -1
var _far: Dictionary = {}  # places to look at once somebody is near (a set)
var _since_far := 0.0
var _job: Dictionary = {"stop": false, "answer": []}  # the worker thread's until its task is done
var _mine := false  # true while this node takes a block away


## Starts watching `p_building`, and looks at everything already taken away (a loaded world). `aside`: which of those
## places had a wild tree is found out on a worker thread (the seed takes its time over land nobody is near).
func setup(p_building: BuildingController, aside: bool = false) -> void:
	building = p_building
	var ask: Array[Vector3i] = []
	for key in building.edit_log.chunk_keys():
		var edits: Dictionary = building.edit_log.chunk_edits(key)
		for pos: Vector3i in edits:
			if int(edits[pos]) != TerrainGenerator.AIR:
				continue
			if aside and _leaf_over(pos) == TerrainGenerator.AIR:
				ask.append(pos)
			else:
				to_look[pos] = true
	if not ask.is_empty():
		_task = WorkerThreadPool.add_task(_ask_seed.bind(building.edit_log.world_seed, ask, _job), false, "Trees cut before")
	building.block_changed.connect(func(pos: Vector3i, old_id: int, new_id: int) -> void:
		if not _mine and is_trunk(old_id) and new_id == TerrainGenerator.AIR:
			to_look[pos] = true)


## WORKER THREAD (static: this node may go while it runs). Leaves in job.answer the places of `ask` where the seed has a trunk. The crowns around those are asked for
## too, so that they are remembered.
static func _ask_seed(world_seed: int, ask: Array[Vector3i], job: Dictionary) -> void:
	for pos in ask:
		if job.stop:
			return
		if not is_trunk(TerrainGenerator.block_at(world_seed, pos.x, pos.y, pos.z)):
			continue
		(job.answer as Array).append(pos)
		for dx: int in [-6, 0, 6]:
			for dz: int in [-6, 0, 6]:
				TerrainGenerator.column_at(world_seed, pos.x + dx, pos.z + dz)


func _exit_tree() -> void:
	_job.stop = true
	_end_task()


func _end_task() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _process(delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		_end_task()
		for pos: Vector3i in _job.answer:
			to_look[pos] = true
	_since_far += delta
	if _since_far >= 1.0:
		_since_far = 0.0
		come_near()
	look(LOOKS_PER_FRAME, FRAME_USEC)
	_since += delta
	if _since >= STEP_SECONDS:
		advance(_since)
		_since = 0.0


## Has the places looked at that somebody has come near.
func come_near() -> void:
	for pos: Vector3i in _far.keys():
		if _somebody_near(Vector4i(pos.x, pos.y, pos.z, 0)):
			_far.erase(pos)
			to_look[pos] = true


## Looks at up to `count` places of `to_look`: which tree was cut there? Then works out what of those trees is loose. Stops
## after `usec` (0: never), to go on next time.
func look(count: int, usec: int = 0) -> void:
	var until := Time.get_ticks_usec() + usec if usec > 0 else 0
	var now_at: Array[Vector3i] = []
	for pos: Vector3i in to_look:
		if now_at.size() >= count:
			break
		now_at.append(pos)
	for pos in now_at:
		if until > 0 and Time.get_ticks_usec() >= until:
			return
		to_look.erase(pos)
		if not _somebody_near(Vector4i(pos.x, pos.y, pos.z, 0)):
			_far[pos] = true
			continue
		if building.block_at(pos) != TerrainGenerator.AIR:
			continue
		for found in trees_at(pos):
			_wait(found)
	for key: Vector4i in _sorting.keys():
		if not _somebody_near(key):
			continue
		if not _sort(key, until):
			return


## Has the tree `one` wait its time, if anything of it is loose (_sort finds out).
func _wait(one: Dictionary) -> void:
	falling.erase(_key(one))
	_sorting.erase(_key(one))
	one.cut = _cut_level(one.tree)
	if one.cut >= 0:
		_sorting[_key(one)] = {"one": one, "left": one.cells.keys(), "out": [] as Array[Vector3i]}


## Goes on working out what of a tree in `_sorting` nothing holds up any more, until `until` (0: to the end). True when done.
## Nothing is, if somebody built onto the tree.
func _sort(key: Vector4i, until: int) -> bool:
	var work: Dictionary = _sorting[key]
	var one: Dictionary = work.one
	var left: Array = work.left
	var out: Array[Vector3i] = work.out
	while not left.is_empty():
		if until > 0 and Time.get_ticks_usec() >= until:
			return false
		var cell: Vector3i = left.pop_back()
		if _built_beside(cell):
			_sorting.erase(key)
			return true
		if cell.y >= int(one.cut) and _is_own(one, cell) and not (one.wild and _held_by_another(one, cell)):
			out.append(cell)
	_sorting.erase(key)
	if out.is_empty():
		return true
	# The highest last: they go from the end.
	out.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		return a.y < b.y if a.y != b.y else TerrainGenerator.roll(a.x, a.y, a.z) < TerrainGenerator.roll(b.x, b.y, b.z))
	one.rest = out
	var hanging := out.any(func(c: Vector3i) -> bool: return one.cells[c] == one.trunk)
	one.left = HANGING_SECONDS if hanging else BARE_SECONDS
	falling[key] = one
	return true


func _somebody_near(key: Vector4i) -> bool:
	if not players.is_valid():
		return true
	return (players.call() as Array).any(func(at: Vector3) -> bool: return Vector2(at.x - key.x, at.z - key.z).length() < NEAR)


static func _key(one: Dictionary) -> Vector4i:
	return Vector4i(int(one.tree.x), int(one.tree.base), int(one.tree.z), 1 if one.wild else 0)


## `seconds` pass: takes away up to BLOCKS_PER_STEP loose blocks of the trees whose time has come. Returns how many went.
func advance(seconds: float) -> int:
	var count := 0
	var keys := falling.keys()
	keys.reverse()  # the tree somebody just cut before those that have hung there since before
	for key: Vector4i in keys:
		if not _somebody_near(key):
			continue
		var one: Dictionary = falling[key]
		one.left = float(one.left) - seconds
		if float(one.left) > 0.0 or count >= BLOCKS_PER_STEP:
			continue
		if _cut_level(one.tree) != int(one.cut):  # cut again lower down, or mended
			_wait(one)
			continue
		var rest: Array[Vector3i] = one.rest
		_mine = true
		while not rest.is_empty() and count < BLOCKS_PER_STEP:
			var cell: Vector3i = rest.pop_back()
			if _is_own(one, cell) and building.block_at(cell) == int(one.cells[cell]) and not _built_beside(cell) and building.world_edit(cell, TerrainGenerator.AIR).ok:
				count += 1
		_mine = false
		if rest.is_empty():
			falling.erase(key)
			fell.emit(Vector3i(key.x, key.y, key.z))
	return count


## The trees with a trunk block at `pos`, standing or cut: {tree, cells: {position: id}, trunk: id, wild: bool} each. (Two,
## where a sapling grew on the place of a wild tree.)
func trees_at(pos: Vector3i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if is_trunk(int(building.edit_log.terrain_getter.call(pos))):
		for t in _wild_trees(pos.x, pos.z):
			if is_trunk(TerrainGenerator.tree_block(t, pos.x, pos.y, pos.z)):
				out.append(_entry(t, true))
	var grown := _grown_tree(pos)
	if not grown.is_empty():
		out.append(grown)
	return out


## S6-21, on every peer: the trunk blocks of the tree at `pos` that come down when its trunk is cut there with an axe, the
## highest first. None if the trunk is still held beside `pos` (a giant's is two wide), or somebody built onto the tree.
func trunk_over(pos: Vector3i) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	if not is_trunk(building.block_at(pos)):
		return out
	for one in trees_at(pos):
		if not _is_own(one, pos):
			continue
		var held := false
		for cell: Vector3i in one.cells:
			if one.cells[cell] != one.trunk or cell == pos or cell.y < pos.y or not _is_own(one, cell):
				continue
			if cell.y == pos.y:
				held = true
				break
			out.append(cell)
		if held:
			out.clear()
			continue
		for cell: Vector3i in one.cells:
			if _built_beside(cell):
				out.clear()
				return out
		break
	out.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return a.y > b.y)
	return out


static func is_trunk(id: int) -> bool:
	return id == TerrainGenerator.LOG or id == TerrainGenerator.BIRCH_LOG or id == TerrainGenerator.PINE_LOG or id == TerrainGenerator.ELDER_LOG


## Whether what is at `cell` is still this tree's: untouched land for a wild tree, what the sapling made for a grown one.
func _is_own(one: Dictionary, cell: Vector3i) -> bool:
	var edit := building.edit_log.get_block(cell)
	if one.wild:  # (block_at is slow for untouched land, so a wall or rock in the crown's place is told apart in advance())
		return edit == WorldEditLog.NO_EDIT
	return edit == int(one.cells[cell])


## The lowest level of `tree`'s trunk where nothing solid is left, or -1 while it stands.
func _cut_level(tree: Dictionary) -> int:
	var wide := 2 if tree.get("giant", false) else 1
	for y in range(int(tree.base), int(tree.base) + int(tree.height)):
		var held := false
		for dx in wide:
			for dz in wide:
				var id := building.block_at(Vector3i(int(tree.x) + dx, y, int(tree.z) + dz))
				held = held or (BuildingController.is_solid(id) and not BlockLibrary.is_leaves(id))
		if not held:
			return y
	return -1


## Whether another wild tree than `one` has a block at `cell` and still holds it.
func _held_by_another(one: Dictionary, cell: Vector3i) -> bool:
	var column := Vector2i(cell.x, cell.z)
	var near: Dictionary = one.near
	if not near.has(column):  # (asking the seed takes a while, and a crown has many blocks over one another)
		near[column] = _wild_trees(cell.x, cell.z).filter(func(t: Dictionary) -> bool:
			return int(t.x) != int(one.tree.x) or int(t.z) != int(one.tree.z) or int(t.base) != int(one.tree.base))
	for t: Dictionary in near[column]:
		if TerrainGenerator.tree_block(t, cell.x, cell.y, cell.z) != TerrainGenerator.AIR:
			var cut := _cut_level(t)
			if cut < 0 or cell.y < cut:
				return true
	return false


## Whether somebody made something in `cell` or right beside it. Earth and stone (heaped up to climb), ladders, plants
## and other trees do not count.
func _built_beside(cell: Vector3i) -> bool:
	if _is_made(building.edit_log.get_block(cell)):
		return true
	for d: Vector3i in WaterFlow.AROUND:
		if _is_made(building.edit_log.get_block(cell + d)):
			return true
	return false


static func _is_made(id: int) -> bool:
	if id == WorldEditLog.NO_EDIT or id == TerrainGenerator.AIR or is_trunk(id) or BlockLibrary.is_leaves(id):
		return false
	if id == TerrainGenerator.GRASS or id == TerrainGenerator.DIRT or id == TerrainGenerator.STONE or id == TerrainGenerator.SAND or id == TerrainGenerator.MOSS:
		return false
	return not (id in BlockLibrary.PLANTS or BlockLibrary.is_vine(id) or BlockLibrary.is_water(id) or BlockLibrary.is_ladder(id))


func _wild_trees(x: int, z: int) -> Array[Dictionary]:
	var col: Dictionary = TerrainGenerator.column_at(building.edit_log.world_seed, x, z)
	var out: Array[Dictionary] = []
	if col.has("trees"):
		out.assign(col.trees)
	elif not (col.tree as Dictionary).is_empty():
		out.append(col.tree)
	return out


func _entry(tree: Dictionary, wild: bool) -> Dictionary:
	var key := Vector4i(int(tree.x), int(tree.base), int(tree.z), 1)
	if wild and _known.has(key):
		return _known[key]
	var cells := SaplingGrower.tree_cells(tree)
	var one := {"tree": tree, "cells": cells, "trunk": int(cells[Vector3i(int(tree.x), int(tree.base), int(tree.z))]), "wild": wild, "left": 0.0, "near": {}}
	if wild:
		if _known.size() >= 8:
			_known.clear()
		_known[key] = one
	return one


## The tree grown from a sapling whose trunk went through `pos`, or {}. It is known by its crown: the leaves straight over
## `pos` tell the kind, and the place of the sapling is where the tree that would grow there fits best.
func _grown_tree(pos: Vector3i) -> Dictionary:
	var leaf := _leaf_over(pos)
	if leaf == TerrainGenerator.AIR:
		return {}
	var best := {}
	var most := LIKENESS
	for sapling: int in BlockLibrary.SAPLING_KINDS:
		if int(TerrainGenerator.TREE_BLOCKS[BlockLibrary.SAPLING_KINDS[sapling]][1]) != leaf:
			continue
		for down in GROWN_REACH:
			if building.edit_log.get_block(pos + Vector3i(0, -down, 0)) == WorldEditLog.NO_EDIT:
				break  # a grown trunk is all edits, so it did not start any lower
			var tree := SaplingGrower.tree_for(pos + Vector3i(0, -down, 0), sapling)
			if pos.y >= int(tree.base) + int(tree.height):
				continue
			var one := _entry(tree, false)
			var like := _likeness(one)
			if like > most:
				most = like
				best = one
	return best


## The first leaves somebody (or a sapling) put straight over `pos`, with nothing but trunk between, or AIR.
func _leaf_over(pos: Vector3i) -> int:
	for up in range(1, GROWN_REACH + 1):
		var id := building.edit_log.get_block(pos + Vector3i(0, up, 0))
		if BlockLibrary.is_leaves(id):
			return id
		if id != TerrainGenerator.AIR and not is_trunk(id):
			break
	return TerrainGenerator.AIR


## How much of the crown of `one` is there, 0..1; 0 if its trunk was never all there.
func _likeness(one: Dictionary) -> float:
	var there := 0
	var all := 0
	for cell: Vector3i in one.cells:
		var id := building.edit_log.get_block(cell)
		if one.cells[cell] == one.trunk:
			if id == WorldEditLog.NO_EDIT:
				return 0.0
		else:
			all += 1
			there += 1 if id == int(one.cells[cell]) else 0
	return float(there) / maxi(all, 1)
