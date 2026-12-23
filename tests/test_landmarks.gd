extends "res://tests/base_test.gd"
## S4-11: the new landmarks (terrain version 5): the ruined library, the old stone bridge (players can
## finish it) and the overlook shrine. Where they stand, that a path reaches each, that they are part
## of the generated terrain, their data, and the bridge noticing when it is rebuilt.

const SEEDS := [12345, 777, 1, 42, -5, 9001, 2024]
const SEED := 12345
const LANDMARKS := [StructurePlacer.LIBRARY, StructurePlacer.BRIDGE_RUIN, StructurePlacer.SHRINE]


func _landmarks(s: int) -> Dictionary:
	var out := {}
	for p: StructurePlacer.Placement in StructurePlacer.placements(s):
		out[p.id] = p
	return out


func _xz(p: StructurePlacer.Placement) -> Vector2:
	return Vector2(p.center().x, p.center().z)


# --- Placement -------------------------------------------------------------------------------

func test_every_new_world_has_the_three_landmarks_with_room_between() -> void:
	TerrainGenerator.use_version(5)
	for s: int in SEEDS:
		var placed := StructurePlacer.placements(s)
		assert_eq((placed[0] as StructurePlacer.Placement).id, StructurePlacer.WATCHTOWER, "the tower stays first")
		var by_id := _landmarks(s)
		for id: String in LANDMARKS:
			assert_true(by_id.has(id), "seed %d has the %s" % [s, id])
		for a: StructurePlacer.Placement in placed:
			for b: StructurePlacer.Placement in placed:
				if a == b or not (a.id in LANDMARKS or b.id in LANDMARKS):
					continue
				assert_true(_xz(a).distance_to(_xz(b)) >= StructurePlacer.LANDMARK_GAP,
					"seed %d: %s and %s have room between them" % [s, a.id, b.id])
		var library: StructurePlacer.Placement = by_id.library
		var d := _xz(library).length()
		assert_true(d >= 90 and d <= 175, "seed %d: the library is a walk from spawn (%.0f)" % [s, d])
		assert_true(TerrainGenerator.highland_weight(s, roundi(_xz(library).x), roundi(_xz(library).y)) <= 0.1, "not in the mountains")
		var shrine: StructurePlacer.Placement = by_id.shrine
		assert_true(TerrainGenerator.highland_weight(s, roundi(_xz(shrine).x), roundi(_xz(shrine).y)) >= 0.45, "the shrine is in the Highlands")
		assert_true(shrine.origin.y - 1 <= TerrainGenerator.SNOW_LINE - StructurePlacer.SHRINE_BELOW_SNOW, "below the snow")
		# The bridge spans a river: water under its fallen middle, its ends on the banks.
		var bridge: StructurePlacer.Placement = by_id.bridge_ruin
		var cells: Array = bridge.structure.markers_of("rebuild")[0].cells
		for c: Array in cells:
			var w := bridge.to_world(Vector3i(c[0], c[1], c[2]))
			assert_true(TerrainGenerator.height_before_paths(s, w.x, w.z) < TerrainGenerator.SEA_LEVEL, "seed %d: water under the gap" % s)
	TerrainGenerator.use_version(4)
	for p: StructurePlacer.Placement in StructurePlacer.placements(SEED):
		assert_false(p.id in LANDMARKS, "none before version 5")
	TerrainGenerator.use_version(5)


func test_a_path_reaches_each_landmark_and_the_old_road_joins_the_two_biggest() -> void:
	TerrainGenerator.use_version(5)
	for s: int in SEEDS:
		var places := PathPlanner.places(s)
		var reached := {"spawn": true}
		for _round in 8:
			for r: Dictionary in PathPlanner.routes(s):
				if reached.has(r.from):
					reached[r.to] = true
		var by_id := _landmarks(s)
		for pair: Array in [["library", StructurePlacer.LIBRARY], ["bridge", StructurePlacer.BRIDGE_RUIN], ["shrine", StructurePlacer.SHRINE]]:
			assert_true(reached.has(pair[0]), "seed %d: a path from spawn reaches the %s" % [s, pair[1]])
			var p: StructurePlacer.Placement = by_id[pair[1]]
			var end: Vector2i = places[pair[0]]
			assert_true(p.covers(end.x, end.y, 4) and not p.covers(end.x, end.y), "seed %d: it ends at the door of the %s" % [s, pair[1]])
		for r: Dictionary in PathPlanner.routes(s):
			if r.kind == "road":
				assert_eq([r.from, r.to], ["tower", "library"], "the old road runs from the tower to the library")
			if r.to in ["library", "shrine"]:
				var hs: PackedInt32Array = r.heights
				assert_eq(hs[hs.size() - 1], (by_id[r.to] as StructurePlacer.Placement).origin.y, "seed %d: level with the %s floor" % [s, r.to])
			if r.to == "bridge":
				var hs: PackedInt32Array = r.heights
				assert_eq(hs[hs.size() - 1], (by_id.bridge_ruin as StructurePlacer.Placement).origin.y + PathPlanner.BRIDGE_DECK, "level with the deck")
			for p: Vector2i in r.line:
				for id: String in LANDMARKS:
					var site: StructurePlacer.Placement = by_id[id]
					assert_false(site.covers(p.x, p.y), "seed %d: %s->%s goes round the %s" % [s, r.from, r.to, id])


# --- In the terrain --------------------------------------------------------------------------

func test_landmarks_are_part_of_the_generated_terrain() -> void:
	TerrainGenerator.use_version(5)
	var by_id := _landmarks(SEED)
	for id: String in [StructurePlacer.LIBRARY, StructurePlacer.SHRINE]:
		var p: StructurePlacer.Placement = by_id[id]
		for local: Vector3i in p.structure.blocks:
			var w := p.to_world(local)
			assert_eq(TerrainGenerator.block_at(SEED, w.x, w.y, w.z), int(p.structure.blocks[local]), "%s at %s" % [id, local])
		var under := p.to_world(Vector3i(0, 0, 0))
		assert_eq(TerrainGenerator.block_at(SEED, under.x, under.y - 1, under.z), TerrainGenerator.GRASS, "%s: flattened ground" % id)
	# The bridge stands over the river: its blocks, headroom over the deck, and the river under the gap.
	var b: StructurePlacer.Placement = by_id.bridge_ruin
	for local: Vector3i in b.structure.blocks:
		var w := b.to_world(local)
		assert_eq(TerrainGenerator.block_at(SEED, w.x, w.y, w.z), int(b.structure.blocks[local]), "bridge at %s" % local)
	for local: Vector3i in b.structure.carve:
		var w := b.to_world(local)
		assert_eq(TerrainGenerator.block_at(SEED, w.x, w.y, w.z), TerrainGenerator.AIR, "headroom at %s" % local)
	var gap: Array = b.structure.markers_of("rebuild")[0].cells
	for c: Array in gap:
		var w := b.to_world(Vector3i(c[0], c[1], c[2]))
		assert_eq(TerrainGenerator.block_at(SEED, w.x, w.y, w.z), TerrainGenerator.AIR, "the deck is missing here")
		assert_eq(TerrainGenerator.block_at(SEED, w.x, TerrainGenerator.SEA_LEVEL, w.z), TerrainGenerator.WATER, "the river runs under it")
	var col := TerrainGenerator.column_at(SEED, b.origin.x + 10 if b.structure.size.x > b.structure.size.z else b.origin.x + 2,
		b.origin.z + 2 if b.structure.size.x > b.structure.size.z else b.origin.z + 10)
	assert_true(int(col.top) >= b.origin.y + b.structure.size.y - 1, "the generator reaches the top of the bridge")


func test_no_trees_grow_in_the_landmarks() -> void:
	TerrainGenerator.use_version(5)
	for p: StructurePlacer.Placement in StructurePlacer.placements(SEED):
		if not p.id in LANDMARKS:
			continue
		for z in range(p.origin.z, p.origin.z + p.structure.size.z):
			for x in range(p.origin.x, p.origin.x + p.structure.size.x):
				var col := TerrainGenerator.column_at(SEED, x, z)
				assert_true((col.get("trees", []) as Array).is_empty() and (col.tree as Dictionary).is_empty(), "%s: no tree at %d,%d" % [p.id, x, z])


# --- Data ------------------------------------------------------------------------------------

func test_landmark_data_loads_and_its_notes_have_text() -> void:
	var forbidden: Array = load("res://tests/test_dialogue.gd").FORBIDDEN_IP_WORDS
	var sizes := {StructurePlacer.LIBRARY: Vector3i(13, 9, 11), StructurePlacer.BRIDGE_RUIN: Vector3i(21, 10, 5), StructurePlacer.SHRINE: Vector3i(9, 5, 9)}
	for id: String in sizes:
		var s := StructurePlacer.structure(id)
		assert_true(s != null, id)
		assert_eq(s.size, sizes[id], id)
		assert_true(Strings.has(s.name_key), "%s has a name" % id)
		for m: Dictionary in s.markers_of("note") + s.markers_of("rebuild"):
			for k in ["title", "text"]:
				assert_true(Strings.has(str(m[k])), "missing string %s" % m[k])
				for w in forbidden:
					assert_false(Strings.t(str(m[k])).to_lower().contains(w), "%s uses '%s'" % [m[k], w])
	var lib := StructurePlacer.structure(StructurePlacer.LIBRARY)
	assert_eq(lib.markers_of("note").size(), 2, "a page on the floor and a letter in the nook")
	var letter: Dictionary = lib.markers_of("note")[1]
	assert_true(BlockLibrary.is_ladder(lib.block_at(Vector3i(1, 1, 4))), "a ladder up to the reading nook")
	assert_eq(lib.block_at(letter.pos - Vector3i(0, 1, 0)), BlockLibrary.PLANKS, "the letter lies on the nook's floor")
	var bridge := StructurePlacer.structure(StructurePlacer.BRIDGE_RUIN)
	assert_true(bridge.overlay)
	var long := StructurePlacer.structure(StructurePlacer.BRIDGE_RUIN_LONG)
	assert_true(long != null and long.overlay, "the longer bridge, for wide rivers")
	assert_eq(long.size, Vector3i(29, 10, 5))
	assert_eq((long.markers_of("rebuild")[0].cells as Array).size(), 9)
	for c: Array in long.markers_of("rebuild")[0].cells:
		assert_eq(long.block_at(Vector3i(c[0], c[1], c[2])), 0, "its gap is open")
		assert_eq(long.block_at(Vector3i(c[0] - 3, c[1], c[2])), BlockLibrary.STONE_BRICKS, "deck beside the gap")
	assert_true(Strings.has(str(bridge.markers_of("rebuild")[0].done)), "a message when it is rebuilt")
	var shrine := StructurePlacer.structure(StructurePlacer.SHRINE)
	assert_true(BlockLibrary.LANTERN in shrine.blocks.values(), "a lantern")
	assert_true(BlockLibrary.PLANK_SLAB in shrine.blocks.values(), "a bench")


func test_structures_can_name_a_facing_carve_and_turn() -> void:
	var reg := ItemRegistry.load_file()
	var d := {"overlay": true, "size": [3, 1, 2], "palette": {"L": "ladder@1", "S": "stone_stairs@2", "F": "fence"},
		"layers": [["LS_", "F.."]], "markers": [{"type": "rebuild", "id": "x", "pos": [2, 0, 1], "cells": [[0, 0, 1]]}]}
	var s := Structure.from_dict(d, reg)
	assert_true(s != null)
	assert_true(s.overlay)
	assert_eq(s.block_at(Vector3i(0, 0, 0)), BlockLibrary.LADDER + 1)
	assert_eq(s.block_at(Vector3i(1, 0, 0)), BlockLibrary.STONE_STAIRS + 2)
	assert_eq(s.carve, {Vector3i(2, 0, 0): true}, "\"_\" carves")
	assert_eq(s.block_at(Vector3i(2, 0, 0)), 0)
	var t := s.turned()
	assert_eq(t.size, Vector3i(2, 1, 3))
	assert_eq(t.block_at(Vector3i(0, 0, 0)), BlockLibrary.LADDER + 3, "a ladder on the -x wall is on the -z wall")
	assert_eq(t.block_at(Vector3i(0, 0, 1)), BlockLibrary.STONE_STAIRS + 0, "stairs rising +z rise +x")
	assert_eq(t.block_at(Vector3i(1, 0, 0)), BlockLibrary.FENCE + 1, "a fence along x runs along z")
	assert_eq(t.carve, {Vector3i(0, 0, 2): true})
	assert_eq(t.markers[0].pos, Vector3i(1, 0, 2))
	assert_eq(t.markers[0].cells, [[1, 0, 0]])
	assert_eq(t.turned().blocks, s.blocks, "turning twice is where it started")
	for bad: String in ["ladder@9", "ladder@x", "stone@1", "stick@0"]:
		var b := d.duplicate(true)
		b.palette.L = bad
		assert_eq(Structure.from_dict(b, reg), null, bad)


# --- Rebuilding the bridge -------------------------------------------------------------------

func _sync(c: BuildingController) -> StructureSync:
	var s := StructureSync.new()
	host.add_child(s)
	s.setup(SEED, c, 1)
	return s


func test_the_bridge_notices_when_it_is_rebuilt() -> void:
	TerrainGenerator.use_version(5)
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	var s := _sync(c)
	var key := "bridge_ruin/deck"
	assert_true(s.rebuilds.has(key))
	var cells: Array = s.rebuilds[key].cells
	assert_eq(cells.size(), 9)
	assert_false(s.spots.has(key), "no note while it is broken")
	var heard: Array = []
	s.rebuilt.connect(func(k: String) -> void: heard.append(k))
	for i in cells.size():
		var id := BlockLibrary.STONE_BRICKS if i % 3 != 0 else BlockLibrary.PLANK_SLAB  # anything to walk on
		assert_true(c.world_edit(cells[i], id).ok)
		if i < cells.size() - 1:
			assert_eq(heard, [], "not yet: %d of 9" % (i + 1))
	assert_eq(heard, [key], "rebuilt, once")
	assert_true(s.spots.has(key) and s.spots[key].type == "note", "the note appears")
	assert_eq(s.spot_in_view(s.spots[key].center + Vector3(0, 1.5, 0), Vector3.DOWN), s.spots[key], "and can be read")
	# Broken again: the note goes; mended again: it comes back, without a second celebration.
	c.world_edit(cells[4], 0)
	assert_false(s.spots.has(key))
	c.world_edit(cells[4], BlockLibrary.TORCH)
	assert_false(s.spots.has(key), "a torch is not something to walk on")
	c.world_edit(cells[4], BlockLibrary.PLANKS)
	assert_true(s.spots.has(key))
	assert_eq(heard, [key], "celebrated only once")
	# Someone joining later (or a loaded save) finds it rebuilt, with no celebration.
	var later := _sync(c)
	var heard_later: Array = []
	later.rebuilt.connect(func(k: String) -> void: heard_later.append(k))
	assert_true(later.spots.has(key) and later.rebuilds[key].done)
	assert_eq(heard_later, [])
	later.free()
	s.free()
	c.free()


func test_rebuilt_needs_every_cell_solid() -> void:
	var cells: Array = [Vector3i(0, 0, 0), Vector3i(1, 0, 0)]
	var world := {Vector3i(0, 0, 0): BlockLibrary.STONE_BRICKS}
	var at := func(p: Vector3i) -> int: return int(world.get(p, 0))
	assert_false(StructureSync.is_rebuilt(cells, at))
	world[Vector3i(1, 0, 0)] = TerrainGenerator.WATER
	assert_false(StructureSync.is_rebuilt(cells, at), "water is not a deck")
	world[Vector3i(1, 0, 0)] = BlockLibrary.STONE_STAIRS + 1
	assert_true(StructureSync.is_rebuilt(cells, at), "a stair will do")
	assert_false(StructureSync.is_rebuilt([], at), "nothing to rebuild is not rebuilt")
