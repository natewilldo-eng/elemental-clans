extends "res://tests/base_test.gd"
## S6-21: what an axe, a shovel, a sickle and a builder's hammer do besides breaking faster.

const SEED := 12345
const TG := preload("res://scripts/systems/building/terrain_generator.gd")


func _world(items: Array[String]) -> Dictionary:
	var reg := ItemRegistry.load_file()
	var inv := Inventory.new(reg)
	for item in items:
		inv.add(item, 1)
	var c := BuildingController.new()
	c.setup(SEED, reg, inv)
	c.digging = Digging.load_file(reg)
	var now := [0]
	c.clock = func() -> int:
		now[0] += 100000
		return now[0]
	var f := TreeFaller.new()
	f.setup(c)
	c.trunk_over = f.trunk_over
	return {"c": c, "f": f, "inv": inv, "now": now}


func _free(w: Dictionary) -> void:
	w.f.free()
	w.c.free()


func _tree(kind: String) -> Dictionary:
	for r in range(0, 400, 3):
		for i in 24:
			var at := Vector2i(Vector2.from_angle(TAU * i / 24.0) * r)
			for t: Dictionary in TerrainGenerator.column_at(SEED, at.x, at.y).get("trees", []):
				if ("giant" if t.get("giant", false) else str(t.get("kind", "oak"))) == kind:
					return t
	return {}


func _foot(t: Dictionary) -> Vector3i:
	return Vector3i(int(t.x), int(t.base), int(t.z))


func test_an_axe_brings_down_the_logs_above() -> void:
	var w := _world(["stone_axe"])
	var c: BuildingController = w.c
	var inv: Inventory = w.inv
	var t := _tree("oak")
	var foot := _foot(t)
	var log := c.registry.item_for_block(c.block_at(foot))
	var over := c.felled_with(foot, inv, 0)
	assert_eq(over.size(), int(t.height) - 1)
	assert_true(over[0].y > over[-1].y, "the highest first")
	assert_true(c.host_edit(1, foot, TG.AIR, null, inv, 0).ok)
	assert_eq(inv.count(log), int(t.height), "all of them in the pack")
	assert_eq(int(inv.slot(0).wear), int(t.height), "each wears the axe")
	for cell in over:
		assert_eq(c.block_at(cell), TG.AIR)
	_free(w)


func test_other_hands_take_one_log() -> void:
	var w := _world(["stone_pickaxe"])
	var foot := _foot(_tree("oak"))
	assert_true(w.c.felled_with(foot, w.inv, 0).is_empty())
	assert_true(w.c.felled_with(foot, w.inv, 5).is_empty())
	assert_true(w.c.host_edit(1, foot, TG.AIR, null, w.inv, 0).ok)
	assert_true(TreeFaller.is_trunk(w.c.block_at(foot + Vector3i.UP)))
	_free(w)


func test_a_wall_of_logs_and_a_tree_house_stay() -> void:
	var w := _world(["stone_axe"])
	var c: BuildingController = w.c
	var y := TerrainGenerator.height_at(SEED, 40, 40) + 1
	for up in 4:
		c.world_edit(Vector3i(40, y + up, 40), TG.LOG)
	assert_true(c.felled_with(Vector3i(40, y, 40), w.inv, 0).is_empty(), "a post is no tree")
	var t := _tree("oak")
	c.world_edit(_foot(t) + Vector3i(1, int(t.height) - 1, 0), BlockLibrary.PLANKS)
	assert_true(c.felled_with(_foot(t), w.inv, 0).is_empty(), "somebody built onto it")
	_free(w)


func test_a_giant_falls_with_the_last_of_its_foot() -> void:
	var w := _world(["skystone_axe"])
	var c: BuildingController = w.c
	var t := _tree("giant")
	var foot := _foot(t)
	assert_true(c.felled_with(foot, w.inv, 0).is_empty(), "three more hold it")
	for d: Vector3i in [Vector3i(1, 0, 0), Vector3i(0, 0, 1), Vector3i(1, 0, 1)]:
		c.world_edit(foot + d, TG.AIR)
	assert_eq(c.felled_with(foot, w.inv, 0).size(), (int(t.height) - 1) * 4)
	_free(w)


func test_what_does_not_fit_stays_up() -> void:
	var w := _world(["stone_axe"])
	var inv: Inventory = w.inv
	var t := _tree("oak")
	var log: String = w.c.registry.item_for_block(w.c.block_at(_foot(t)))
	inv.add("stone", 64 * 34)
	inv.add(log, 62)  # room for two
	assert_true(w.c.host_edit(1, _foot(t), TG.AIR, null, inv, 0).ok)
	assert_eq(inv.count(log), 64)
	var left := 0
	for up in int(t.height):
		left += 1 if TreeFaller.is_trunk(w.c.block_at(_foot(t) + Vector3i(0, up, 0))) else 0
	assert_eq(left, int(t.height) - 2, "none is lost")
	_free(w)


func test_a_bigger_tree_takes_longer() -> void:
	var w := _world(["stone_axe"])
	var c: BuildingController = w.c
	var t := _tree("oak")
	var at := [10000]
	c.clock = func() -> int: return at[0]
	c._last_break[1] = 10000
	var one := c.digging.slot_seconds(c.block_at(_foot(t)), w.inv, 0)
	at[0] = 10000 + int(one * 1000.0)
	assert_eq(c.host_edit(1, _foot(t), TG.AIR, null, w.inv, 0).get("error"), "too_soon")
	at[0] = 10000 + int(one * 1000.0 * (1.0 + BuildingController.LOG_SHARE * (int(t.height) - 1)))
	assert_true(c.host_edit(1, _foot(t), TG.AIR, null, w.inv, 0).ok)
	_free(w)


func test_a_shovel_treads_paths() -> void:
	var w := _world(["wood_shovel", "stone_axe"])
	var c: BuildingController = w.c
	var cell := Vector3i(40, TerrainGenerator.height_at(SEED, 40, 40) + 3, 40)
	c.world_edit(cell, TG.GRASS)
	c.world_edit(cell + Vector3i.UP, TG.TALL_GRASS)
	assert_eq(c.host_work(1, cell, null, w.inv, 1).error, "no_use", "not with an axe")
	assert_true(c.host_work(1, cell, null, w.inv, 0).ok)
	assert_eq(c.block_at(cell), TG.PATH)
	assert_eq(c.block_at(cell + Vector3i.UP), TG.AIR)
	assert_eq(w.inv.count("tall_grass"), 1, "what stood on it is not lost")
	assert_true(c.host_work(1, cell, null, w.inv, 0).ok)
	assert_eq(c.block_at(cell), TG.DIRT)
	assert_eq(int(w.inv.slot(0).wear), 2)
	c.world_edit(cell + Vector3i.UP, BlockLibrary.PLANKS)
	assert_eq(c.host_work(1, cell, null, w.inv, 0).error, "no_room")
	assert_eq(c.host_work(1, cell, Vector3(cell) + Vector3(40, 0, 0), w.inv, 0).ok, false)
	_free(w)


func test_a_sickle_gathers_what_is_around() -> void:
	var w := _world(["sickle"])
	var c: BuildingController = w.c
	var mid := Vector3i(40, TerrainGenerator.height_at(SEED, 40, 40) + 4, 40)
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			c.world_edit(mid + Vector3i(dx, -1, dz), TG.GRASS)
			c.world_edit(mid + Vector3i(dx, 0, dz), TG.TALL_GRASS)
	c.world_edit(mid + Vector3i(1, 0, 0), TG.FLOWER)
	c.world_edit(mid + Vector3i(2, 0, 0), TG.FLOWER)
	c.world_edit(mid + Vector3i(0, 0, 1), BlockLibrary.SAPLING)
	assert_true(c.host_edit(1, mid, TG.AIR, null, w.inv, 0).ok)
	assert_eq(w.inv.count("tall_grass"), 25 - 3)
	assert_eq(c.block_at(mid + Vector3i(0, 0, 1)), BlockLibrary.SAPLING)
	assert_eq(c.block_at(mid + Vector3i(1, 0, 0)), TG.FLOWER)
	assert_eq(c.block_at(mid + Vector3i(3, 0, 0)), TG.TALL_GRASS, "no further")
	assert_eq(int(w.inv.slot(0).wear), 1)
	assert_true(c.host_edit(1, mid + Vector3i(1, 0, 0), TG.AIR, null, w.inv, 0).ok)
	assert_eq(w.inv.count("wildflower"), 2)
	_free(w)


func test_a_hammer_turns_what_faces_a_way() -> void:
	for id: int in [BlockLibrary.PLANK_STAIRS, BlockLibrary.CHAIR, BlockLibrary.CHEST, BlockLibrary.DOOR, BlockLibrary.DOOR_OPEN_TOP]:
		var seen := [id]
		for i in 3:
			seen.append(BlockLibrary.turned(seen[-1]))
		assert_eq(BlockLibrary.turned(seen[-1]), id, "round in four")
		seen.sort()
		assert_eq(seen, [id, id + 1, id + 2, id + 3])
	assert_eq(BlockLibrary.turned(BlockLibrary.FENCE + 1), BlockLibrary.FENCE)
	for id: int in [TG.STONE, BlockLibrary.LADDER, BlockLibrary.WALL_SIGN, BlockLibrary.BED, TG.AIR]:
		assert_eq(BlockLibrary.turned(id), -1)
	var w := _world(["builders_hammer"])
	var c: BuildingController = w.c
	var cell := Vector3i(40, TerrainGenerator.height_at(SEED, 40, 40) + 4, 40)
	c.world_edit(cell + Vector3i.DOWN, TG.STONE)
	w.inv.add("door", 1)
	assert_true(c.host_edit(1, cell, BlockLibrary.DOOR, null, w.inv).ok)
	var was := c.block_at(cell)
	assert_true(c.host_work(1, cell + Vector3i.UP, null, w.inv, 0).ok, "by its upper half")
	assert_eq(c.block_at(cell), BlockLibrary.turned(was))
	assert_eq(c.block_at(cell + Vector3i.UP), BlockLibrary.door_top_for(c.block_at(cell)), "both halves")
	_free(w)
