extends "res://tests/base_test.gd"
## S28-5: the lanternewts of Underhaven, riding one, and what comes home from there: mushrooms to plant, crystal windows, a lantern, mushroom seats.

const SEED := 12345


func _controller() -> BuildingController:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	return c


func test_everything_can_be_made_built_with_and_taken_up() -> void:
	var reg := ItemRegistry.load_file()
	var recipes: Dictionary = JsonUtil.read_file("res://data/recipes.json")
	var blocks := {"crystal_pane": BlockLibrary.CRYSTAL_PANE, "rose_pane": BlockLibrary.ROSE_PANE, "moon_lantern": BlockLibrary.MOON_LANTERN,
		"toadstool": BlockLibrary.TOADSTOOL, "shroom_table": BlockLibrary.SHROOM_TABLE}
	for item: String in blocks:
		assert_eq(reg.block_id(item), blocks[item], item)
		assert_true((recipes.recipes as Array).any(func(r: Dictionary) -> bool: return r.outputs.has(item)), item)
	var young := ["young_blue_shroom", "young_violet_shroom", "young_amber_shroom"]
	for i in 3:
		assert_eq(reg.block_id(young[i]), BlockLibrary.YOUNG_SHROOM + i)
		assert_true(Strings.has("item.tip.%s" % young[i]))
	assert_eq(BlockLibrary.item_block(BlockLibrary.TOADSTOOL + 3), BlockLibrary.TOADSTOOL)
	assert_true(BlockLibrary.is_chair(BlockLibrary.TOADSTOOL + 2), "one can sit on it")
	assert_eq(BlockLibrary.placed(BlockLibrary.TOADSTOOL, BlockLibrary.DIRS[2]), BlockLibrary.TOADSTOOL + 2)


func test_a_young_mushroom_becomes_a_giant_of_its_colour() -> void:
	var c := _controller()
	var g := SaplingGrower.new()
	host.add_child(g)
	g.set_process(false)
	g.setup(c)
	for i in 3:
		var at := Vector3i(40 + i * 20, 150, 40)
		c.world_edit(at + Vector3i.DOWN, TerrainGenerator.STONE)
		assert_true(BlockLibrary.can_grow(BlockLibrary.YOUNG_SHROOM + i, TerrainGenerator.STONE) and BlockLibrary.can_grow(BlockLibrary.YOUNG_SHROOM + i, TerrainGenerator.GRASS))
		c.world_edit(at, BlockLibrary.YOUNG_SHROOM + i)
		assert_true(g.waiting.has(at))
		assert_true(g.grow(at))
		var found := {}
		for x in range(-7, 8):
			for z in range(-7, 8):
				for y in 20:
					var id := c.block_at(at + Vector3i(x, y, z))
					found[id] = int(found.get(id, 0)) + 1
		assert_eq(c.block_at(at), TerrainGenerator.SHROOM_STEM)
		assert_true(int(found.get(TerrainGenerator.CAP_BLUE + i, 0)) > 20 and int(found.get(TerrainGenerator.GILLS, 0)) > 4, str(found))
	# No room: it waits.
	var low := Vector3i(40, 150, 80)
	c.world_edit(low + Vector3i.DOWN, TerrainGenerator.STONE)
	c.world_edit(low + Vector3i.UP * 3, TerrainGenerator.STONE)
	c.world_edit(low, BlockLibrary.YOUNG_SHROOM)
	assert_false(g.grow(low))
	assert_eq(c.block_at(low), BlockLibrary.YOUNG_SHROOM)


func test_lanternewts_live_in_the_caverns() -> void:
	var was := TerrainGenerator.version
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var by := WildSpawner.by_biome(PetSpecies.load_all())
	var all := WildSpawner.spots_near(SEED, Vector3.ZERO, 240.0, by).filter(func(o: Dictionary) -> bool: return o.species == "lanternewt")
	assert_true(all.size() >= 8 and all.size() <= 40, str(all.size()))
	for o: Dictionary in all:
		assert_true(WildSpawner.is_valid_key(o.key) and o.biome == "underhaven", str(o))
		var cell := Vector3i((o.pos as Vector3).floor())
		assert_true(cell.y < Underhaven.ROOF and cell.y > Underhaven.LAKE, str(cell))
		assert_true(BuildingController.is_solid(TerrainGenerator.block_at(SEED, cell.x, cell.y - 1, cell.z)), "ground at %s" % cell)
		for up in 3:
			assert_false(BuildingController.is_solid(TerrainGenerator.block_at(SEED, cell.x, cell.y + up, cell.z)), "room at %s" % cell)
	assert_true(WildSpawner.has_spot(SEED, all[0].key, "lanternewt", by))
	TerrainGenerator.use_version(18)
	assert_true(WildSpawner.spots_near(SEED, Vector3.ZERO, 240.0, by).all(func(o: Dictionary) -> bool: return o.species != "lanternewt"), "no world below, none of them")
	TerrainGenerator.use_version(was)


func test_its_kind_and_what_it_climbs() -> void:
	var kind := PetSpecies.load_id("lanternewt")
	assert_eq(kind.problems, [] as Array[String])
	assert_eq([kind.home_biome, kind.build, kind.rides, kind.swims, kind.glows], ["underhaven", "newt", "rock", true, true])
	for t in kind.treats:
		assert_true(ItemRegistry.load_file().has_item(t), t)
	for key: String in ["ui.ride.on_rock", "pet.treat.lanternewt", "booklet.hint.lanternewt"]:
		assert_true(Strings.has(key), key)
	for id: int in [TerrainGenerator.STONE, TerrainGenerator.DEEP_STONE, TerrainGenerator.SHROOM_STEM, TerrainGenerator.CAP_AMBER, TerrainGenerator.EMBER_ROCK, TerrainGenerator.DEEP_BRICKS]:
		assert_true(PlayerController.gripped(id), str(id))
	for id: int in [TerrainGenerator.AIR, TerrainGenerator.EMBER_FLOW, BlockLibrary.PLANKS, BlockLibrary.GLASS, BlockLibrary.CRYSTAL_PANE, TerrainGenerator.THREADCAP, TerrainGenerator.DEEP_LAMP]:
		assert_false(PlayerController.gripped(id), str(id))


func test_riding_one_goes_up_a_wall_of_rock_and_fast_through_water() -> void:
	var b: PlayerController = load("res://scenes/player/player.tscn").instantiate()
	host.add_child(b)
	b.set_physics_process(false)
	b.astride = 0.9
	b.global_position = Vector3(0.5, 50, 0.5)
	for wall: int in [TerrainGenerator.DEEP_STONE, BlockLibrary.PLANKS]:
		b.block_at = func(c: Vector3i) -> int: return wall if c.z < 0 else TerrainGenerator.AIR
		b.mount = "rock"
		assert_eq(b._claws_hold(Vector3.FORWARD), wall == TerrainGenerator.DEEP_STONE)
		b.mount = "snow"
		assert_false(b._claws_hold(Vector3.FORWARD))
		b.mount = "sand"
		assert_false(b._claws_hold(Vector3.FORWARD))
	assert_true(PlayerController.RIDE_SWIM_FAST > PlayerController.RIDE_SWIM * 1.8)


func test_nothing_hunts_near_a_tame_one() -> void:
	var was := TerrainGenerator.version
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var c := _controller()
	var g := DeepGround.new()
	g.setup(c, null, 1)
	var at := Vector3.ZERO
	for x in range(0, 400, 20):
		at = Vector3(x, -150, 7)
		if DeepWays.near(SEED, Vector2(at.x, at.z), 32.0).is_empty():
			break
	assert_true(g.is_wild(at))
	var pets := PetSync.new()
	host.add_child(pets)
	pets.set_physics_process(false)
	pets.set_process(false)
	var p := PetSync.Pet.new()
	p.id = "wick"
	p.species = PetSpecies.load_id("lanternewt")
	p.brain = PetBrain.new()
	p.body = PetBody.new()
	p.body.setup(true, null, p.species)
	host.add_child(p.body)
	p.body.set_physics_process(false)
	p.body.global_position = at + Vector3(5, 0, 0)
	pets.pets[p.id] = p
	g.warded = func(where: Vector3) -> bool: return pets.tame_near(where, "lanternewt", DeepGround.WARD)
	p.wild = true
	assert_true(g.is_wild(at), "a wild one does nothing for anybody")
	p.wild = false
	assert_false(g.is_wild(at))
	assert_true(g.is_wild(at + Vector3(-DeepGround.WARD, 0, 0)))
	pets.pets.clear()
	g.free()
	TerrainGenerator.use_version(was)
