extends "res://tests/base_test.gd"
## S18-2: scooping snow, throwing it, whom it hits, and the snowmen's hats.

const A := 7
const GROUND := Vector3i(3, 20, 3)


class Land:
	extends RefCounted
	var blocks := {}
	func at(cell: Vector3i) -> int:
		return int(blocks.get(cell, TerrainGenerator.DIRT if cell.y < 20 else TerrainGenerator.AIR))


func _world() -> Dictionary:
	var c := BuildingController.new()
	c.setup(5, ItemRegistry.load_file(), Inventory.new(ItemRegistry.load_file()))
	c.edit_log.terrain_getter = func(p: Vector3i) -> int: return TerrainGenerator.STONE if p.y <= 20 else TerrainGenerator.AIR
	var s := SnowSync.new()
	s.setup(c, 1)
	s.transport = func(_p: int, _m: StringName, _a: Array) -> void: pass
	var me := Node3D.new()
	var other := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(me)
	(Engine.get_main_loop() as SceneTree).root.add_child(other)
	me.global_position = Vector3(3.5, 21, 3.5)
	other.global_position = Vector3(3.5, 21, 9.5)
	s.bodies = func() -> Dictionary: return {1: me, A: other}
	c.inventories[1] = Inventory.new(c.registry)
	c.inventories[A] = Inventory.new(c.registry)
	return {"c": c, "s": s, "me": me, "other": other, "inv": c.inventories[1]}


func _done(w: Dictionary) -> void:
	for n: String in ["s", "me", "other", "c"]:
		if w[n] is Node:
			(w[n] as Node).free()


func _fly(s: SnowSync) -> Array:
	var out := []
	var note := func(_id: int, at: Vector3, who: int, by: int) -> void: out.append([at, who, by])
	s.burst.connect(note)
	for i in 400:
		s.tick(1.0 / 60.0)
	s.burst.disconnect(note)
	return out


func test_where_snow_is() -> void:
	var land := Land.new()
	assert_false(Snowballs.snowy(land.at, Vector3i(0, 19, 0), false), "no snowfall")
	assert_true(Snowballs.snowy(land.at, Vector3i(0, 19, 0), true))
	assert_false(Snowballs.snowy(land.at, Vector3i(0, 20, 0), true), "not in the air")
	land.blocks[Vector3i(0, 25, 0)] = BlockLibrary.PLANKS
	assert_false(Snowballs.snowy(land.at, Vector3i(0, 19, 0), true), "a roof over it")
	land.blocks[Vector3i(1, 19, 0)] = TerrainGenerator.SNOW
	assert_true(Snowballs.snowy(land.at, Vector3i(1, 19, 0), false), "the peaks, all year")
	land.blocks[Vector3i(2, 20, 0)] = TerrainGenerator.TALL_GRASS
	assert_eq(Snowballs.scooped(land.at, Vector3i(2, 20, 0), true), Vector3i(2, 19, 0), "from under the grass")
	land.blocks[Vector3i(3, 19, 0)] = TerrainGenerator.PATH
	assert_eq(Snowballs.scooped(land.at, Vector3i(3, 19, 0), true), null, "paths are clear")


func test_scooping() -> void:
	var w := _world()
	var s: SnowSync = w.s
	var inv: Inventory = w.inv
	assert_eq(s.handle_scoop(1, GROUND, 4), "no_snow")
	s.snow_lies = func() -> bool: return true
	s._last.clear()
	assert_eq(s.handle_scoop(1, GROUND, 4), "")
	assert_eq([inv.slot(4).get("item"), inv.count(Snowballs.ITEM)], [Snowballs.ITEM, Snowballs.SCOOP], "into the hand that scooped")
	assert_eq(s.handle_scoop(1, GROUND, 4), "malformed", "too fast")
	s._last.clear()
	assert_eq(s.handle_scoop(1, GROUND + Vector3i(8, 0, 8), 4), "too_far")
	s._last.clear()
	assert_eq(s.handle_scoop(1, "x", 4), "malformed")
	_done(w)


func test_throwing_at_a_player() -> void:
	var w := _world()
	var s: SnowSync = w.s
	assert_eq(s.handle_throw(1, 0, Vector3.BACK), "none", "nothing to throw")
	(w.inv as Inventory).add(Snowballs.ITEM, 2)
	s._last.clear()
	assert_eq(s.handle_throw(1, 0, Vector3(0, 0.02, 1)), "")
	var hits := _fly(s)
	assert_eq([hits.size(), hits[0][1], hits[0][2]], [1, A, 1], "it hits the one it was thrown at, never the thrower")
	assert_eq((w.inv as Inventory).count(Snowballs.ITEM), 1)
	s._last.clear()
	assert_eq(s.handle_throw(1, 0, Vector3(1, 0, 0)), "")
	hits = _fly(s)
	assert_eq([hits.size(), hits[0][1]], [1, 0], "and this one the ground")
	assert_true(s.balls.is_empty())
	assert_eq(s.handle_throw(1, 0, Vector3(NAN, 0, 0)), "malformed")
	_done(w)


func test_aim() -> void:
	var to := Vector3(9, 3, -4)
	var speed := Snowballs.aimed(Vector3.ZERO, to)
	assert_true(Snowballs.at_time(Vector3.ZERO, speed, to.length() / Snowballs.SPEED).distance_to(to) < 0.01, "a villager's throw arrives")


func test_wisps_flee() -> void:
	var ball := {"from": Vector3(0, 30, 0), "speed": Vector3(0, 0, 17), "age": 0.0, "by": 1}
	var land := Land.new()
	var hit := {}
	for i in 60:
		hit = Snowballs.step(ball, 1.0 / 60.0, land.at, {1: Vector3(0, 28.5, 0)}, {[4]: Vector3(0.3, 29.4, 5)})
		if not hit.is_empty():
			break
	assert_eq(hit.get("who"), [4])


func test_hats() -> void:
	var id := FestiveShapes.SNOWMAN
	var plain: Array[int] = []
	for i in 5:
		id = FestiveShapes.next_hat(id, [])
		plain.append(id)
	assert_eq(plain, [239, 240, 241, 242, FestiveShapes.SNOWMAN] as Array[int], "round and round, only what anybody may")
	assert_eq(FestiveShapes.next_hat(242, ["hollow_crown"]), 245)
	assert_eq(FestiveShapes.next_hat(245, ["hollow_crown"]), FestiveShapes.SNOWMAN)
	for hat in FestiveShapes.HATS:
		assert_true(hat == "" or Accessories.all().has(hat), hat)
	assert_eq(BlockLibrary.item_block(244), FestiveShapes.SNOWMAN, "it breaks into a snowman")
	for k in range(FestiveShapes.DRESSED, FestiveShapes.DRESSED + 8):
		assert_true(FestiveShapes.is_snowman(k) and FestiveShapes.has(k))
		for p: Array in FestiveShapes.parts(k):
			assert_true(p[1] in FestiveShapes.PALETTE, "%d" % k)


func test_a_snowman_all_year() -> void:
	var c := BuildingController.new()
	c.setup(5, ItemRegistry.load_file(), Inventory.new(ItemRegistry.load_file()))
	var at := Vector3i(3, 60, 3)
	c.world_edit(at + Vector3i.DOWN, TerrainGenerator.STONE)
	var inv := Inventory.new(c.registry)
	inv.add("snowman", 1)
	c.festive = false
	assert_true(c.host_edit(1, at, FestiveShapes.SNOWMAN, Vector3(at) + Vector3(0, 2, 2), inv).ok, "no season needed")
	c.hats_of = func(_p: int) -> Array: return ["bunny_hat"]
	for i in 5:
		assert_true(c.host_toggle(1, at, Vector3(at) + Vector3(0, 2, 2)).ok)
	assert_eq(c.block_at(at), 243, "the ears somebody has won")
	c.free()
