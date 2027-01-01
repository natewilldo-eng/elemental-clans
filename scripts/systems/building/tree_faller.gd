class_name TreeFaller
extends Node
## S6-15, HOST: a tree whose trunk has been cut through does not hang in the air. S7-19: it tips over, away from whoever cut it,
## and its logs lie on the ground to be chopped one by one (BlockLibrary.LYING). Leaves with no trunk under them any more fade
## away, a few blocks at a time. All of it is ordinary world edits (BuildingController.world_edit); every peer sees the fall
## itself (tree_falls, TreeFallView).
##
##   H -> C   tree_falls(cut, way, wide, down, blocks)   this tree tips over now: [x, y, z, id, ...] from the cut
##
## Logs come down on open ground or water, never in a wall, on what somebody made, or on anyone (`occupied`). If the way it
## would fall is not free it falls another way, and a log that finds no room there lands near the stump. None is lost.
##
## Which blocks are one tree is known exactly: a wild tree from the seed (TerrainGenerator.column_at), a grown one from
## where its sapling stood (SaplingGrower.tree_for). So leaves a player put up are never touched, nor is a neighbour's
## crown. Each level of the trunk holds what is over it while anything solid stands there (a post put in its place will
## do). A tree that somebody built onto is left as it is.
##
## Nothing is saved: after Continue, every place where a block was taken away is looked at again.

## Seconds from the last cut until the tree tips over, and how long that takes.
const FALL_DELAY := 0.3
const FALL_SECONDS := 1.5
## How many blocks of falling trees are taken away in a frame.
const BLOCKS_PER_FRAME := 60
## How far down a log may drop, how much the ground may rise from one to the next, and how far from the stump one that found
## no room may land.
const DROP := 40
const RISE := 2
const PILE_REACH := 6
## How far from a falling tree players still see it.
const SEEN_FROM := 120.0
## Seconds after the last cut before leaves with no trunk go.
const BARE_SECONDS := 3.0
const STEP_SECONDS := 0.15
## Most blocks that go in one step, over all trees; and places looked at in one frame.
const BLOCKS_PER_STEP := 4
const LOOKS_PER_FRAME := 6
const NEAR := 48.0  # (the land is loaded that far at every setting)
## No more is looked at in a frame, and no more of a big tree worked out, once this much time has gone.
const FRAME_USEC := 1000
## From the lowest block of a tree that grows from a sapling to its tip, at most.
const GROWN_REACH := 14
## How much of a crown must be there to know a grown tree by it.
const LIKENESS := 0.5
## Most logs one palm has (a house made of them does not fall over).
const PALM_LOGS := 14

## Emitted when the last loose block of a tree is gone.
signal fell(base: Vector3i)

var building: BuildingController
## HOST. Callable() -> Array of Vector3: where nobody wants a log (the feet of players and creatures). Optional.
var occupied: Callable
## Optional (tests): Callable(method, args) instead of RPCs to every guest.
var transport: Callable
## HOST. Logs on their way down: {logs: [[cell, id], ...], left: seconds}; and the blocks that went with them, still to go.
var landing: Array[Dictionary] = []
var _going: Array = []  # [cell, id] each
var _people: Array = []  # what `occupied` said last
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
var _aside := false
var _crowns: Dictionary = {}  # grown tree -> its cells, for the last few asked about
var _crown_task := -1
var _crown: Dictionary = {}  # {one: the tree it is about, near: the worker thread's until its task is done}
var _far: Dictionary = {}  # places to look at once somebody is near (a set)
var _since_far := 0.0
var _job: Dictionary = {"stop": false, "answer": [], "known": {}}  # the worker thread's until its task is done
var _mine := false  # true while this node takes a block away


## Starts watching `p_building`, and looks at everything already taken away (a loaded world). `aside`: which of those
## places had a wild tree is found out on a worker thread (the seed takes its time over land nobody is near).
func setup(p_building: BuildingController, aside: bool = false) -> void:
	building = p_building
	_aside = aside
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
		if not _mine and not building.clearing and old_id == TerrainGenerator.PALM_LOG and new_id == TerrainGenerator.AIR:
			_fell_palm(pos)
		elif not _mine and not building.clearing and is_trunk(old_id) and new_id == TerrainGenerator.AIR:
			to_look[pos] = _way_from_players(pos))


## WORKER THREAD (static: this node may go while it runs). Leaves in job.answer the places of `ask` where the seed has a trunk. The crowns around those are asked for
## too, so that they are remembered.
static func _ask_seed(world_seed: int, ask: Array[Vector3i], job: Dictionary) -> void:
	for pos in ask:
		if job.stop:
			return
		if not is_trunk(TerrainGenerator.block_at(world_seed, pos.x, pos.y, pos.z)):
			continue
		(job.answer as Array).append(pos)
		job.known[Vector2i(pos.x, pos.z)] = TerrainGenerator.column_at(world_seed, pos.x, pos.z)
		for dx: int in [-6, 0, 6]:
			for dz: int in [-6, 0, 6]:
				TerrainGenerator.column_at(world_seed, pos.x + dx, pos.z + dz)


func _exit_tree() -> void:
	_job.stop = true
	_end_task()
	_end_crown_task()


func _end_task() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _process(delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		_end_task()
		building.remember_columns(_job.known)
		for pos: Vector3i in _job.answer:
			to_look[pos] = true
	_since_far += delta
	if _since_far >= 1.0:
		_since_far = 0.0
		come_near()
	look(LOOKS_PER_FRAME, FRAME_USEC)
	fall(delta)
	_since += delta
	if _since >= STEP_SECONDS:
		advance(_since)
		_since = 0.0


## Has the places looked at that somebody has come near.
func come_near() -> void:
	if _far.is_empty():
		return
	var them: Array = players.call() if players.is_valid() else [null]
	for pos: Vector3i in _far.keys():
		if them.any(func(at: Variant) -> bool: return at == null or Vector2(at.x - pos.x, at.z - pos.z).length() < NEAR):
			to_look[pos] = _far[pos]
			_far.erase(pos)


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
		var way: Variant = to_look[pos]
		to_look.erase(pos)
		if not _somebody_near(Vector4i(pos.x, pos.y, pos.z, 0)) or (_aside and not building.is_land_there(pos, 8)):  # (that is slow until the land has come)
			_far[pos] = way
			continue
		if building.block_at(pos) != TerrainGenerator.AIR:
			continue
		for found in trees_at(pos):
			found.way = way if way is Vector3i else BlockLibrary.DIRS[int(TerrainGenerator.roll(pos.x, pos.y, pos.z) * 4.0) % 4]
			_wait(found)
	if _sorting.is_empty():
		return
	var them: Array = players.call() if players.is_valid() else [null]
	for key: Vector4i in _sorting.keys():
		if not them.any(func(at: Variant) -> bool: return at == null or Vector2(at.x - key.x, at.z - key.z).length() < NEAR):
			continue
		if not _knows_around(_sorting[key].one):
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


## True once the wild trees over every column of this one's crown are known. The seed takes some milliseconds for each, so a worker
## thread asks it, for one tree at a time (S18-1; `aside`: else they are asked as they are needed).
func _knows_around(one: Dictionary) -> bool:
	if not _aside or not one.wild or one.get("asked", false):
		return true
	if _crown_task < 0:
		var columns := {}
		for cell: Vector3i in one.cells:
			columns[Vector2i(cell.x, cell.z)] = true
		_crown = {"one": one, "near": {}}
		_crown_task = WorkerThreadPool.add_task(_ask_around.bind(building.edit_log.world_seed, columns.keys(), _crown.near), false, "Trees around")
		return false
	if not WorkerThreadPool.is_task_completed(_crown_task):
		return false
	_end_crown_task()
	return one.get("asked", false)


func _end_crown_task() -> void:
	if _crown_task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_crown_task)
	_crown_task = -1
	var one: Dictionary = _crown.one
	for column: Vector2i in _crown.near:
		one.near[column] = _others(one, _crown.near[column])
	one["asked"] = true
	_crown = {}


## WORKER THREAD.
static func _ask_around(world_seed: int, columns: Array, out: Dictionary) -> void:
	for c: Vector2i in columns:
		out[c] = _trees_of(TerrainGenerator.column_at(world_seed, c.x, c.y))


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
	one.left = FALL_DELAY if hanging else BARE_SECONDS
	one.falls = hanging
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
		if one.falls:
			_topple(one)
			falling.erase(key)
			fell.emit(Vector3i(key.x, key.y, key.z))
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


## Which way a tree cut at `pos` falls: away from the nearest player, or null (nobody near: the seed says).
func _way_from_players(pos: Vector3i) -> Variant:
	var best: Variant = null
	for at: Vector3 in (players.call() if players.is_valid() else []):
		if best == null or at.distance_to(Vector3(pos)) < (best as Vector3).distance_to(Vector3(pos)):
			best = at
	return BuildingController.bed_direction(best, pos) if best != null and (best as Vector3).distance_to(Vector3(pos)) < 12.0 else null


## The tree `one` tips over: finds its logs a place, tells everyone, and takes its blocks away. The logs land in fall().
func _topple(one: Dictionary) -> void:
	_people = occupied.call() if occupied.is_valid() else []
	var cut := Vector3i(int(one.tree.x), int(one.cut), int(one.tree.z))
	var wide := 2 if one.tree.get("giant", false) else 1
	var logs: Array[Vector3i] = []
	var blocks := PackedInt32Array()
	for cell: Vector3i in one.rest:
		if not _is_own(one, cell) or building.block_at(cell) != int(one.cells[cell]) or _built_beside(cell):
			continue
		_going.append([cell, int(one.cells[cell])])
		blocks.append_array([cell.x - cut.x, cell.y - cut.y, cell.z - cut.z, int(one.cells[cell])])
		if int(one.cells[cell]) == int(one.trunk):
			logs.append(cell)
	var going := {}  # (the tree's own blocks are no obstacle: they are on their way)
	for g: Array in _going:
		going[g[0]] = true
	var ahead: Vector3i = one.way
	var side := Vector3i(ahead.z, 0, ahead.x)
	if TerrainGenerator.roll(cut.x, cut.y, cut.z) < 0.5:
		side = -side
	var best := {}
	for way: Vector3i in [ahead, side, -side, -ahead]:
		var plan := _landing(logs, cut, wide, way, going)
		if best.is_empty() or (plan.left as Array).size() < (best.left as Array).size():
			best = plan
		if (plan.left as Array).is_empty():
			break
	_pile(best, cut, going)
	var lying: int = int(BlockLibrary.LYING[int(one.trunk)]) + (0 if best.way.x != 0 else 1)
	var first := cut.y
	if not (best.cells as Dictionary).is_empty():
		first = (best.cells as Dictionary).keys()[0].y
	landing.append({"logs": (best.cells as Dictionary).keys().map(func(c: Vector3i) -> Array: return [c, lying]), "left": FALL_SECONDS, "cut": cut, "way": best.way})
	var args := [cut, best.way, wide, clampi(cut.y - first, 0, 12), blocks]
	receive_fall.callv(args)
	if transport.is_valid():
		transport.call(&"tree_falls", args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer():
		for peer in multiplayer.get_peers():
			callv(&"rpc_id", [peer, &"tree_falls"] + args)


## Where `logs` come to lie if the tree falls `way`: {way, cells: a set, in order from the stump, left: those with no room}.
func _landing(logs: Array[Vector3i], cut: Vector3i, wide: int, way: Vector3i, going: Dictionary) -> Dictionary:
	var out := {"way": way, "cells": {}, "left": []}
	var ahead := way.x + way.z > 0
	var order := logs.duplicate()
	# From the cut to the tip, and of a wide trunk the side it falls to first: it is underneath.
	order.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		if a.y != b.y:
			return a.y < b.y
		return a.x * way.x + a.z * way.z > b.x * way.x + b.z * way.z)
	var last := {}  # by row beside one another: how high the one before lies
	var shut := {}  # rows that met something
	for cell: Vector3i in order:
		var d := cell - cut
		var row := d.z if way.x != 0 else d.x
		var along := d.y + (wide if ahead else 1)
		var at := Vector2i(cut.x + way.x * along, cut.z + way.z * along)
		if way.x != 0:
			at.y += row
		else:
			at.x += row
		var spot: Variant = null if shut.has(row) else _ground(at, int(last.get(row, cut.y)) + (RISE if last.has(row) else 1), out.cells, going)
		if spot == null:
			shut[row] = true
			out.left.append(cell)
			continue
		out.cells[spot] = true
		last[row] = (spot as Vector3i).y
	return out


## The logs of `plan` that found no room go wherever there is some, near the stump first. (Nowhere at all: one on another there.)
func _pile(plan: Dictionary, cut: Vector3i, going: Dictionary) -> void:
	for r in range(1, PILE_REACH + 1):
		for i in r * 8:
			if (plan.left as Array).is_empty():
				return
			var at := Vector2(cut.x, cut.z) + Vector2.from_angle(TAU * i / (r * 8.0)) * r
			var spot: Variant = _ground(Vector2i(at.round()), cut.y + 1, plan.cells, going)
			if spot != null:
				plan.cells[spot] = true
				plan.left.pop_back()
	var up := cut
	while not (plan.left as Array).is_empty() and up.y < cut.y + 60:
		if not plan.cells.has(up) and (going.has(up) or building.block_at(up) == TerrainGenerator.AIR):
			plan.cells[up] = true
			plan.left.pop_back()
		up.y += 1


## The cell a log dropped into column `at` from height `from` comes to rest in, or null. `taken`: cells other logs have.
func _ground(at: Vector2i, from: int, taken: Dictionary, going: Dictionary) -> Variant:
	var open := false
	for y in range(from, from - DROP, -1):
		var cell := Vector3i(at.x, y, at.y)
		if taken.has(cell):
			return cell + Vector3i.UP if open and _is_free(cell + Vector3i.UP, going) else null
		if not _is_free(cell, going):
			var id := building.block_at(cell)
			if BlockLibrary.is_leaves(id):  # (another tree's: through it)
				open = false
				continue
			if not open or BlockLibrary.is_ladder(id) or _is_made(building.edit_log.get_block(cell)) or not (BuildingController.is_solid(id) or BlockLibrary.is_water(id)):
				return null
			return cell + Vector3i.UP
		open = true
	return null


## Whether a log can lie in `cell`: nothing there but air or what grows wild, nobody in the way, and nothing that must stay.
func _is_free(cell: Vector3i, going: Dictionary = {}) -> bool:
	var id := building.block_at(cell)
	if not going.has(cell) and id != TerrainGenerator.AIR:
		if building.edit_log.get_block(cell) != WorldEditLog.NO_EDIT or not id in [TerrainGenerator.TALL_GRASS, TerrainGenerator.FLOWER, TerrainGenerator.FERN, TerrainGenerator.BUSH, TerrainGenerator.BEACH_GRASS, TerrainGenerator.REEDS]:
			return false
	return not _in_the_way(cell) and building._must_stay(cell) == ""


func _in_the_way(cell: Vector3i) -> bool:
	for at: Vector3 in _people:
		if absf(at.x - cell.x - 0.5) < 0.95 and absf(at.z - cell.z - 0.5) < 0.95 and at.y > cell.y - 1.9 and at.y < cell.y + 1.0:
			return true
	return false


## `seconds` pass for the falling trees: their blocks go, and once they are down the logs lie there. `now`: all of it at once
## (the world is being saved).
func fall(seconds: float, now: bool = false) -> void:
	_mine = true
	var count := 0
	while not _going.is_empty() and (now or count < BLOCKS_PER_FRAME):
		var g: Array = _going.pop_back()
		if building.block_at(g[0]) == int(g[1]):
			building.world_edit(g[0], TerrainGenerator.AIR)
		count += 1
	for one: Dictionary in landing.duplicate():
		one.left = float(one.left) - seconds
		if float(one.left) > 0.0 and not now:
			continue
		_people = occupied.call() if occupied.is_valid() else []
		var left: Array = []
		for l: Array in one.logs:
			if _in_the_way(l[0]) and not now:
				left.append(l)  # (somebody walked there meanwhile: when they have gone)
			else:
				_lay(l[0], l[1])
		one.logs = left
		if left.is_empty():
			landing.erase(one)
	_mine = false


## Puts log `id` at `cell`, or if something came there meanwhile on top of that.
func _lay(cell: Vector3i, id: int) -> void:
	for up in 12:
		var at := cell + Vector3i(0, up, 0)
		if _is_free(at) or building.block_at(at) == TerrainGenerator.AIR:
			if building.world_edit(at, id).ok:
				return


@rpc("authority", "call_remote", "reliable")
func tree_falls(cut: Variant, way: Variant, wide: Variant, down: Variant, blocks: Variant) -> void:
	receive_fall(cut, way, wide, down, blocks)


## Every peer: shows the fall, if the camera is near enough.
func receive_fall(cut: Variant, way: Variant, wide: Variant, down: Variant, blocks: Variant) -> void:
	if not (cut is Vector3i and way is Vector3i and wide is int and down is int and blocks is PackedInt32Array) or not BlockLibrary.DIRS.has(way) or not is_inside_tree():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_to(Vector3(cut)) > SEEN_FROM:
		return
	var cells := {}
	var list: PackedInt32Array = blocks
	for i in range(0, mini(list.size(), 8000) - 3, 4):
		if is_trunk(list[i + 3]) or BlockLibrary.is_leaves(list[i + 3]):
			cells[Vector3i(list[i], list[i + 1], list[i + 2])] = list[i + 3]
	if cells.is_empty():
		return
	var view := TreeFallView.new()
	view.setup(cells, cut, way, clampi(wide, 1, 2), float(clampi(down, 0, 12)))
	get_parent().add_child(view)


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


static func is_trunk(id: int) -> bool:
	return id == TerrainGenerator.LOG or id == TerrainGenerator.BIRCH_LOG or id == TerrainGenerator.PINE_LOG or id == TerrainGenerator.ELDER_LOG or id == TerrainGenerator.PALM_LOG


## Whether what is at `cell` is still this tree's: untouched land for a wild tree, what the sapling made for a grown one.
func _is_own(one: Dictionary, cell: Vector3i) -> bool:
	var edit := building.edit_log.get_block(cell)
	if one.get("palm", false):
		return true
	if one.wild:  # (block_at is slow for untouched land, so a wall or rock in the crown's place is told apart in advance())
		return edit == WorldEditLog.NO_EDIT
	return edit == int(one.cells[cell])


## S27-5: a palm bends, so neither the seed nor its crown says which blocks are one. It is found by what hangs together over the
## cut: if no log of it stands on anything and nobody built onto it, it tips over as other trees do. (`look` need not see to it: a
## palm is small.)
func _fell_palm(cut: Vector3i) -> void:
	for start: Vector3i in [cut + Vector3i.UP] + WaterFlow.SIDES.map(func(d: Vector3i) -> Vector3i: return cut + d):
		var cells := hanging_palm(start, building.block_at)
		if cells.is_empty() or cells.keys().any(_built_beside):
			continue
		var rest: Array[Vector3i] = []
		rest.assign(cells.keys())
		rest.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return a.y < b.y)
		var way: Variant = _way_from_players(cut)
		_topple({"tree": {"x": cut.x, "z": cut.z, "base": cut.y, "height": 1}, "cut": cut.y, "cells": cells, "rest": rest, "trunk": TerrainGenerator.PALM_LOG,
			"wild": false, "palm": true, "way": way if way != null else BlockLibrary.DIRS[posmod(cut.x + cut.z, 4)]})


## The palm that the log in `start` belongs to, if nothing holds it up: {cell: block}, else {}.
static func hanging_palm(start: Vector3i, block_at: Callable) -> Dictionary:
	if int(block_at.call(start)) != TerrainGenerator.PALM_LOG:
		return {}
	var out := {start: TerrainGenerator.PALM_LOG}
	var open: Array[Vector3i] = [start]
	var tip := start
	while not open.is_empty():
		var cell: Vector3i = open.pop_back()
		if cell.y > tip.y:
			tip = cell
		var under: int = block_at.call(cell + Vector3i.DOWN)
		if under != TerrainGenerator.PALM_LOG and BuildingController.is_solid(under) and not BlockLibrary.is_leaves(under) or out.size() > PALM_LOGS:
			return {}
		for d: Vector3i in WaterFlow.AROUND:
			if not out.has(cell + d) and int(block_at.call(cell + d)) == TerrainGenerator.PALM_LOG:
				out[cell + d] = TerrainGenerator.PALM_LOG
				open.append(cell + d)
	for x in range(-3, 4):
		for z in range(-3, 4):
			for y: int in [0, 1]:
				var cell := tip + Vector3i(x, y, z)
				if int(block_at.call(cell)) == TerrainGenerator.PALM_LEAVES and (x == 0 or z == 0 or absi(x) == absi(z) and absi(x) < 3):
					out[cell] = TerrainGenerator.PALM_LEAVES
	return out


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
		near[column] = _others(one, _wild_trees(cell.x, cell.z))
	for t: Dictionary in near[column]:
		if TerrainGenerator.tree_block(t, cell.x, cell.y, cell.z) != TerrainGenerator.AIR:
			var cut := _cut_level(t)
			if cut < 0 or cell.y < cut:
				return true
	return false


static func _others(one: Dictionary, trees: Array[Dictionary]) -> Array[Dictionary]:
	return trees.filter(func(t: Dictionary) -> bool:
		return int(t.x) != int(one.tree.x) or int(t.z) != int(one.tree.z) or int(t.base) != int(one.tree.base))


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
	if id == WorldEditLog.NO_EDIT or id == TerrainGenerator.AIR or is_trunk(id) or BlockLibrary.is_lying(id) or BlockLibrary.is_leaves(id):
		return false
	if id == TerrainGenerator.GRASS or id == TerrainGenerator.DIRT or id == TerrainGenerator.STONE or id == TerrainGenerator.SAND or id == TerrainGenerator.MOSS:
		return false
	return not (id in BlockLibrary.PLANTS or BlockLibrary.is_vine(id) or BlockLibrary.is_water(id) or BlockLibrary.is_ladder(id))


func _wild_trees(x: int, z: int) -> Array[Dictionary]:
	return _trees_of(building.column(building.edit_log.world_seed, x, z))


static func _trees_of(col: Dictionary) -> Array[Dictionary]:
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
	var cells: Dictionary
	if not wild and _crowns.has(tree):  # (each log of a trunk asks about the same trees)
		cells = _crowns[tree]
	else:
		cells = SaplingGrower.tree_cells(tree)
		if not wild:
			if _crowns.size() >= 32:
				_crowns.clear()
			_crowns[tree] = cells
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
	if leaf == TerrainGenerator.AIR or leaf == TerrainGenerator.PALM_LEAVES:  # (palms: _fell_palm)
		return {}
	if leaf == TerrainGenerator.ELDER_LEAVES:
		var giant := _grown_giant(pos)
		if not giant.is_empty():
			return giant
	var best := {}
	var most := LIKENESS
	for sapling: int in BlockLibrary.SAPLING_KINDS:
		if int(TerrainGenerator.TREE_BLOCKS[BlockLibrary.SAPLING_KINDS[sapling]][1]) != leaf:
			continue
		for down in GROWN_REACH:
			if building.edit_log.get_block(pos + Vector3i(0, -down, 0)) == WorldEditLog.NO_EDIT:
				break  # a grown trunk is all edits, so it did not start any lower
			var tree := SaplingGrower.tree_for(pos + Vector3i(0, -down, 0), sapling)
			if pos.y >= int(tree.base) + int(tree.height) or not _had_trunk(tree):
				continue
			var one := _entry(tree, false)
			var like := _likeness(one)
			if like > most:
				most = like
				best = one
	return best


## S15-6: the giant grown from four saplings whose trunk went through `pos`, or {}. (Asked first: a small crown fits into a
## giant's.)
func _grown_giant(pos: Vector3i) -> Dictionary:
	for back in SaplingGrower.SQUARE:
		for down in GROWN_REACH:
			if building.edit_log.get_block(pos + Vector3i(0, -down, 0)) == WorldEditLog.NO_EDIT:
				break
			var tree := SaplingGrower.giant_for(pos - back + Vector3i(0, -down, 0))
			if pos.y < int(tree.base) + int(tree.height) and _had_giant(tree):
				var one := _entry(tree, false)
				if _likeness(one) > LIKENESS:
					return one
	return {}


## Whether the trunk of `tree` may have stood there (quick: a giant's crown takes a while to work out).
func _had_giant(tree: Dictionary) -> bool:
	var over := 0
	for d in SaplingGrower.SQUARE:
		var foot := Vector3i(int(tree.x), int(tree.base), int(tree.z)) + d
		for up in int(tree.height):
			var id := building.edit_log.get_block(foot + Vector3i(0, up, 0))
			if id == WorldEditLog.NO_EDIT or BlockLibrary.is_leaves(id):
				return false
		over += 1 if BlockLibrary.is_leaves(building.edit_log.get_block(foot + Vector3i(0, int(tree.height), 0))) else 0
	return over > 0


## Whether something was changed at every level of the trunk of `tree` (quick; _likeness() is 0 where not, and a crown takes a while: S18-1).
func _had_trunk(tree: Dictionary) -> bool:
	for up in int(tree.height):
		if building.edit_log.get_block(Vector3i(int(tree.x), int(tree.base) + up, int(tree.z))) == WorldEditLog.NO_EDIT:
			return false
	return true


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
