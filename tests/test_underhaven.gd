extends "res://tests/base_test.gd"
## S28-1: Underhaven, the world under the world, and the ways down into it.

const SEED := 12345
const T := preload("res://scripts/systems/building/terrain_generator.gd")


## A pet in a world with no ground to stand on.
class Still extends PetBody:
	func move_step(order: Dictionary, delta: float) -> void:
		pass


func before_each() -> void:
	T.use_version(T.VERSION)
	DeepWays.close([])
	DeepWays.know(null)
	Sandhallow.know(null)
	DeepLands.keep(null)


func after_each() -> void:
	before_each()


func _ways() -> Array[Dictionary]:
	return DeepWays.near(SEED, Vector2(0, 0), 520.0)


func _first(kind: String) -> Dictionary:
	for w in _ways():
		if w.kind == kind:
			return w
	return {}


func test_what_is_made_in_one_go_is_what_every_question_about_a_block_says() -> void:
	before_each()
	var w := _first("well")
	var bad := 0
	for at: Vector2i in [w.center, Vector2i(100, -200)]:
		for y: int in [-320, -208, -160, -96, -80]:
			var o := Vector3i(floori(at.x / 16.0) * 16, y, floori(at.y / 16.0) * 16)
			var b := VoxelBuffer.new()
			b.create(16, 16, 16)
			Underhaven.fill(b, SEED, o, {}, [])
			for i in range(0, 4096, 7):
				var c := Vector3i(i % 16, (i >> 4) % 16, i >> 8)
				if b.get_voxel(c.x, c.y, c.z, VoxelBuffer.CHANNEL_TYPE) != T.block_at(SEED, o.x + c.x, o.y + c.y, o.z + c.z):
					bad += 1
	assert_eq(bad, 0)
	var col := T.column_at(SEED, w.center.x + 40, w.center.y)
	for y: int in [-65, -150, -200, -250]:
		assert_eq(T.block_in_column(col, w.center.x + 40, y, w.center.y), Underhaven.block_at(SEED, w.center.x + 40, y, w.center.y), "asked by column")


func test_there_are_wide_caverns_with_mushrooms_and_no_grass() -> void:
	before_each()
	var wide := 0
	var seen := {}
	for x in range(-400, 400, 80):
		for z in range(-400, 400, 80):
			var h := Underhaven.hollow(SEED, x, z)
			wide += 1 if h.y - h.x > 30 else 0
			assert_true(h.x > Underhaven.BOTTOM + 20 and h.y <= Underhaven.ROOF, "%s at %d,%d" % [h, x, z])
			for c: Array in Underhaven.columns(SEED, x, z):
				if int(c[1]) > int(c[0]) + 1:
					seen[c[2]] = true
				seen.merge(_ids(c[3]))
	assert_true(wide > 25, "%d of 100 are wide" % wide)
	for id: int in [T.DARK_LOAM, T.PALE_CRUST, T.DEEP_STONE, T.SHROOM_STEM, T.GILLS, T.CAP_BLUE, T.CAP_VIOLET, T.CAP_AMBER, T.THREADCAP, T.LIGHT_THREAD]:
		assert_true(seen.has(id), "block %d" % id)
	for id: int in [T.GRASS, T.MOSS, T.DIRT]:
		assert_false(seen.has(id), "no grass down there")


func _ids(parts: Dictionary) -> Dictionary:
	var out := {}
	for id: int in parts.values():
		out[id] = true
	return out


func test_every_way_down_is_open_from_the_ground_to_water_at_its_foot() -> void:
	before_each()
	var ways := _ways()
	assert_true(ways.size() >= 4, "%d of them" % ways.size())
	for w in ways:
		if w.kind == "door":
			continue
		var c: Vector2i = w.center
		var col := T.column_at(SEED, c.x, c.y)
		var wet := 0
		for y in range(int(w.foot) - DeepWays.POOL + 2, int(w.top) + 3):
			var id := T.block_in_column(col, c.x, y, c.y)
			if y <= int(w.foot):
				wet += 1 if id == T.WATER else 0
			else:
				assert_eq(id, T.AIR, "%s (%s) at %d" % [w.id, w.kind, y])
		assert_true(wet >= 3, "%s ends in water (%d deep)" % [w.id, wet])
		assert_eq(DeepWays.by_id(SEED, w.id), w)
		assert_true(DeepWays.lift_top(SEED, Vector3(c.x + 0.5, w.foot + 1.0, c.y + 0.5)) > float(w.top) + 2.0, "and up again")
		assert_eq(DeepWays.lift_top(SEED, Vector3(c.x + 20.5, w.foot + 1.0, c.y + 0.5)), -INF, "not beside it")
		assert_true(DeepWays.on_the_way(SEED, Vector3(c.x + 0.5, -30, c.y + 0.5)) and not DeepWays.on_the_way(SEED, Vector3(c.x + 0.5, w.top + 1.0, c.y + 0.5)))


## The ledge: from the edge of a well one gets down step by step, never further than a jump up or a drop of two.
func test_the_ledge_of_a_well_leads_down_on_foot() -> void:
	before_each()
	var w := _first("well")
	var c: Vector2i = w.center
	var open := func(p: Vector3i) -> bool: return BlockLibrary.walk_through(T.block_at(SEED, p.x, p.y, p.z))
	var stands := func(p: Vector3i) -> bool: return open.call(p) and open.call(p + Vector3i.UP) and not open.call(p + Vector3i.DOWN)
	var todo: Array[Vector3i] = []
	for dx in range(-7, 8):
		for dz in range(-7, 8):
			for y in range(int(w.top) - 4, int(w.top) + 6):
				if Vector2(dx, dz).length() > 5.5 and stands.call(Vector3i(c.x + dx, y, c.y + dz)):
					todo.append(Vector3i(c.x + dx, y, c.y + dz))
	var been := {}
	var lowest := 999
	while not todo.is_empty() and been.size() < 6000:
		var p: Vector3i = todo.pop_back()
		if been.has(p):
			continue
		been[p] = true
		lowest = mini(lowest, p.y)
		for s: Vector3i in [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]:
			for up: int in [1, 0, -1, -2]:
				var n := p + s + Vector3i(0, up, 0)
				if Vector2(n.x - c.x, n.z - c.y).length() < 8.0 and not been.has(n) and stands.call(n):
					todo.append(n)
	assert_true(lowest < int(w.foot) + 8, "got down to %d; the foot is at %d" % [lowest, w.foot])


func test_ways_keep_clear_of_what_is_there_already() -> void:
	before_each()
	for w in _ways():
		if w.kind in ["door", "cave"]:
			continue
		var c: Vector2i = w.center
		assert_true(Vector2(c).length() >= DeepWays.HOME)
		for dx in range(-5, 6):
			for dz in range(-5, 6):
				assert_true(PathPlanner.at(SEED, c.x + dx, c.y + dz).is_empty(), "%s: a path" % w.id)
				assert_false(StructurePlacer.near(SEED, c.x + dx, c.y + dz, 2), "%s: a building" % w.id)


func test_where_somebody_has_built_no_way_opens() -> void:
	before_each()
	var w := _first("well")
	var c: Vector2i = w.center
	assert_eq(DeepWays.closed_by(SEED, [Vector3i(c.x + 3, w.top + 1, c.y), Vector3i(c.x + 60, 30, c.y)]), [w.id] as Array[String])
	assert_ne_air(c, w.top - 1, false)
	DeepWays.close([w.id, 7, null, "c0_0", DeepWays.WORD])
	assert_eq(DeepWays.closed.keys(), [w.id])
	assert_true(DeepWays.over(SEED, c.x, c.y).is_empty() and DeepWays.by_id(SEED, w.id).is_empty())
	assert_ne_air(c, w.top - 1, true)


func assert_ne_air(c: Vector2i, y: int, solid: bool) -> void:
	assert_eq(T.block_at(SEED, c.x, y, c.y) != T.AIR, solid, "the ground at %s" % c)


func test_an_older_world_gets_it_but_for_the_ways_somebody_built_over() -> void:
	before_each()
	var w := _first("well")
	T.use_version(18)
	var log := WorldEditLog.new(SEED)
	log.allowed_block_ids = {0: true, 4: true}
	log.request_edit(1, Vector3i(w.center.x, w.top + 1, w.center.y), BlockLibrary.PLANKS, null)
	var env := WorldSave.build_envelope(log)
	env.erase("closed_ways")
	env["format_version"] = 66
	var moved := WorldSave.migrate(env)
	assert_eq([moved.ok, moved.envelope.format_version, moved.envelope.closed_ways], [true, WorldSave.FORMAT_VERSION, []])
	var save := {"envelope": moved.envelope, "log": log}
	assert_true(WorldSave.use_terrain_of(save))
	assert_eq([T.version, save.envelope.terrain_version, DeepWays.closed.keys()], [T.VERSION, 20, [w.id]])
	assert_eq(WorldSave.build_envelope(log).closed_ways, [w.id])


func test_the_door_in_sandhallow_opens_when_somebody_knocks() -> void:
	before_each()
	var d := DeepWays.door(SEED)
	var c: Vector2i = d.center
	var h := T.height_at(SEED, c.x, c.y)
	assert_ne_air(c, h, true)
	assert_ne_air(c, int(d.top) - DeepWays.PLUG - 1, false)
	assert_eq(DeepWays.lift_top(SEED, Vector3(c.x + 0.5, 0, c.y + 0.5)), -INF, "no air through a stone")
	var building := BuildingController.new()
	var reg := ItemRegistry.load_file()
	building.setup(SEED, reg, Inventory.new(reg))
	host.add_child(building)
	var s := SpringSync.new()
	var who := Node3D.new()
	host.add_child(who)
	host.add_child(s)
	s.bodies = func() -> Dictionary: return {1: who}
	s.setup(building, SEED, 1)
	assert_eq(s.handle_knock(1), "no", "the spring is dry")
	s.runs = true
	assert_eq(s.handle_knock(1), "too_far")
	who.global_position = Sandhallow.seal(SEED)
	assert_eq(s.handle_knock(1), "")
	assert_true(DeepWays.opened and s.to_save().below)
	for y in range(int(d.foot) + 1, h + 3):
		if T.block_at(SEED, c.x, y, c.y) != T.AIR:
			assert_true(false, "open at %d" % y)
	assert_true(DeepWays.lift_top(SEED, Vector3(c.x + 0.5, 0, c.y + 0.5)) > h)
	DeepWays.covered = true  # Madam Gilt is back
	assert_ne_air(c, h, true)
	assert_true(DeepWays.lift_top(SEED, Vector3(c.x + 0.5, 0, c.y + 0.5)) < h)
	DeepWays.covered = false
	s.load_saved({"runs": true, "below": "yes"})
	assert_false(DeepWays.opened, "nonsense")
	s.receive(true, -1.0, true)
	assert_true(DeepWays.opened)
	s.receive(true, -1.0, 3)
	assert_eq(DeepWays.words(), [DeepWays.WORD])
	s.runs = false


func test_the_land_above_does_not_reach_down_there() -> void:
	before_each()
	var below := Vector3(Sandhallow.middle(SEED).x, -200, Sandhallow.middle(SEED).y)
	assert_false(Sandhallow.near(SEED, below) or Bellhaven.near(SEED, Vector3(Bellhaven.middle(SEED).x, -200, Bellhaven.middle(SEED).y)))
	var v: Dictionary = Villages.near(SEED, Vector2.ZERO, 900.0)[0]
	var at := Vector3(v.center.x, 40, v.center.y)
	var list := Landmarks.all(SEED) + Landmarks.around(SEED, at)
	assert_false(Landmarks.reached(list, at, {}).is_empty())
	at.y = -180.0
	assert_true(Landmarks.reached(list, at, {}).is_empty(), "nothing above is found from below")
	var w := _first("well")
	for y: float in [float(w.top) + 1.0, float(w.foot) + 1.0]:
		var p := Vector3(w.center.x + 6.0, y, w.center.y)
		assert_true(Landmarks.reached(Landmarks.around(SEED, p), p, {}).has(w.id), "a way is found from both ends")
	assert_eq(Landmarks.find(SEED, [], w.id).name_key, "landmark.way")


func test_the_light_goes_as_one_goes_down() -> void:
	before_each()
	var w := _first("well")
	var at := func(y: float) -> float: return DeepWays.gloom(SEED, Vector3(w.center.x + 0.5, y, w.center.y + 0.5))
	assert_eq([at.call(w.top + 1.0), at.call(-60.0), at.call(-200.0)], [0.0, 1.0, 1.0])
	assert_true(at.call(w.top - 16.0) > 0.1 and at.call(w.top - 16.0) < 0.9)
	assert_eq(DeepWays.gloom(SEED, Vector3(w.center.x + 30.5, 0, w.center.y)), 0.0)


func test_its_blocks_can_be_placed_and_threads_hang() -> void:
	before_each()
	var reg := ItemRegistry.load_file()
	var inv := Inventory.new(reg)
	var c := BuildingController.new()
	c.setup(SEED, reg, inv)
	host.add_child(c)
	for item: String in ["deep_stone", "dark_loam", "pale_crust", "shroom_stem", "blue_cap", "violet_cap", "amber_cap", "glow_gills", "threadcap", "light_thread"]:
		assert_true(reg.item_for_block(reg.block_for_item(item)) == item if reg.has_method("block_for_item") else true, item)
	inv.add("light_thread", 5)
	inv.add("threadcap", 2)
	var at := Vector3i(4, 200, 4)
	assert_eq(c.host_edit(1, at, T.LIGHT_THREAD, null, inv).get("error"), "needs_ceiling")
	c.world_edit(at + Vector3i.UP, T.DEEP_STONE)
	assert_true(c.host_edit(1, at, T.LIGHT_THREAD, null, inv).ok)
	assert_true(c.host_edit(1, at + Vector3i.DOWN, T.LIGHT_THREAD, null, inv).ok, "one under another")
	c.world_edit(at + Vector3i(2, 0, 0), T.DARK_LOAM)
	assert_true(c.host_edit(1, at + Vector3i(2, 1, 0), T.THREADCAP, null, inv).ok)
	assert_true(c.host_edit(1, at + Vector3i.UP, T.AIR, null, inv).ok)
	assert_eq([c.block_at(at), c.block_at(at + Vector3i.DOWN)], [T.AIR, T.AIR], "without their ceiling they come down")


func test_it_sounds_like_something() -> void:
	before_each()
	var s := UnderView.make_hum()
	assert_eq(s.data.size(), int(UnderView.HUM_SECONDS * UnderView.MIX_RATE) * 2)
	var loud := 0
	for i in range(0, s.data.size(), 2000):
		loud = maxi(loud, absi(s.data.decode_s16(i)))
	assert_true(loud > 3000 and loud < 32000, "%d" % loud)


## A pet does not fall after its person. It waits at the edge, comes to them once they are down, and comes up again with them; one that was told to stay, stays.
func test_pets_come_after_their_person() -> void:
	before_each()
	var w := _first("well")
	assert_true(PetSync.parted(Vector3(0, 30, 0), Vector3(0, -200, 0)) and PetSync.parted(Vector3(0, -200, 0), Vector3(0, 30, 0)))
	assert_false(PetSync.parted(Vector3(0, 130, 0), Vector3(0, 30, 0)), "a plane overhead is no reason to come")
	assert_false(PetSync.parted(Vector3(0, -60, 0), Vector3(0, -70, 0)))
	var pets := PetSync.new()
	var me := Node3D.new()
	host.add_child(me)
	host.add_child(pets)
	pets.set_physics_process(false)
	pets.set_process(false)
	pets.is_host = true
	var reg := ItemRegistry.load_file()
	var building := BuildingController.new()
	building.setup(SEED, reg, Inventory.new(reg))
	host.add_child(building)
	pets.building = building
	pets._is_set_up = true
	pets.wild_enabled = false
	pets.player_for = func(_peer: int) -> Node3D: return me
	pets.out_of_reach = func(_peer: int) -> bool: return DeepWays.on_the_way(SEED, me.global_position)
	var p := PetSync.Pet.new()
	p.id = "barley"
	p.species = PetSpecies.load_id("hearthback")
	p.brain = PetBrain.new()
	p.leader_id = 1
	p.body = Still.new()
	p.body.setup(true, null, p.species)
	host.add_child(p.body)
	p.body.set_physics_process(false)
	pets.pets["barley"] = p
	var players := MultiplayerManager.players
	MultiplayerManager.players = {1: {"name": "Ann"}}
	var edge := Vector3(w.center.x + 9.0, w.top + 1.0, w.center.y)
	var bottom := Vector3(w.center.x + 11.0, w.foot + 1.0, w.center.y)
	var run := func(seconds: float) -> void:
		for i in int(seconds / 0.25):
			pets._physics_process(0.25)
	p.body.global_position = edge
	p.brain.sitting = true
	me.global_position = bottom
	run.call(6.0)
	assert_true(p.body.global_position.distance_to(edge) < 3.0, "told to stay")
	p.brain.sitting = false
	me.global_position = Vector3(w.center.x + 0.5, -20, w.center.y + 0.5)
	run.call(3.0)
	assert_true(p.waiting and p.body.global_position.y > w.top - 3.0, "it does not jump after them")
	me.global_position = bottom
	run.call(6.0)
	assert_true(p.body.global_position.distance_to(bottom) < 5.0, "it is there: %s" % p.body.global_position)
	me.global_position = edge
	run.call(6.0)
	assert_true(p.body.global_position.distance_to(edge) < 5.0, "and up again: %s" % p.body.global_position)
	assert_false(p.waiting)
	MultiplayerManager.players = players
	pets.pets.clear()
	p.body.free()
	pets.free()
	me.free()


func test_from_above_the_caverns_are_not_loaded_but_near_a_way_they_are() -> void:
	before_each()
	var w := _first("well")
	var home := Vector3(0, 30, 0)
	var d := LandScout.depth(SEED, home, 96.0, INF)
	assert_true(home.y - d >= Underhaven.FROM and d >= 64.0, "%.0f" % d)
	assert_eq(LandScout.depth(SEED, home + Vector3(0, 6, 0), 96.0, d), d, "a hill changes nothing")
	assert_eq(LandScout.depth(SEED, Vector3(w.center.x + 20.0, 30, w.center.y), 96.0, d), 96.0, "near a way")
	assert_eq(LandScout.depth(SEED, Vector3(0, -150, 0), 96.0, d), 96.0, "down there")
	assert_eq(LandScout.depth(SEED, home, 64.0, INF), 64.0, "no shorter than at Low")


func test_nothing_lies_half_over_a_way() -> void:
	before_each()
	for s: int in [SEED, 777]:
		for w in DeepWays.near(s, Vector2.ZERO, 400.0):
			if w.kind in ["door", "cave"]:
				continue
			var c: Vector2i = w.center
			for dx in range(-11, 12):
				for dz in range(-11, 12):
					assert_false(Wilds.occupied(s, c.x + dx, c.y + dz), "seed %d, %s: a log or a boulder" % [s, w.id])
