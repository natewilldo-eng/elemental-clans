extends "res://tests/base_test.gd"
## S4-12: lights that glow. The data (data/lights.json), the dusk and dawn fade, choosing which light
## blocks get one of the few real lights, the generator noting glowcaps and the shrine's lantern, and
## BlockLights following placed and broken lanterns.

const SEED := 12345


func _data() -> BlockLightData:
	return BlockLightData.load_file(ItemRegistry.load_file())


# --- Data -----------------------------------------------------------------------------------------

func test_lanterns_torches_and_glowcaps_give_light() -> void:
	var d := _data()
	for id: int in [BlockLibrary.LANTERN, BlockLibrary.TORCH, BlockLibrary.SUNRISE_LANTERN, TerrainGenerator.GLOWCAP]:
		assert_true(d.gives_light(id), "block %d gives light" % id)
	assert_false(d.gives_light(BlockLibrary.PLANKS))
	assert_near(d.kinds[BlockLibrary.LANTERN].range, 6.0, 0.01, "a lantern lights about 6 blocks")
	assert_near(d.kinds[BlockLibrary.TORCH].range, 6.0, 0.01)
	assert_near(d.kinds[BlockLibrary.SUNRISE_LANTERN].range, 6.0, 0.01)
	assert_near(d.kinds[TerrainGenerator.GLOWCAP].range, 3.0, 0.01, "a glowcap about 3")
	assert_true(d.kinds[TerrainGenerator.GLOWCAP].energy < d.kinds[BlockLibrary.LANTERN].energy, "and softer")
	assert_true(d.pool >= 4 and d.pool <= 32, "a small pool of real lights (%d)" % d.pool)


func test_bad_data_is_left_out_not_fatal() -> void:
	var d := BlockLightData.from_dict({"pool": 500, "lights": {"not_an_item": {"range": 4},
		"lantern": {"range": -3, "color": "red"}}}, ItemRegistry.load_file())
	assert_eq(d.pool, 64, "the pool is capped")
	assert_eq(d.kinds.size(), 1)
	assert_near(d.kinds[BlockLibrary.LANTERN].range, 0.5, 0.01, "range is at least half a block")
	assert_eq(d.kinds[BlockLibrary.LANTERN].color, Color.WHITE)
	assert_eq(BlockLightData.from_dict({}, ItemRegistry.load_file()).kinds.size(), 0, "no data: no lights")


func test_lights_fade_in_at_dusk_and_out_at_dawn() -> void:
	var d := _data()
	assert_near(d.strength_at(12.0), 0.0, 0.001, "none at noon")
	assert_near(d.strength_at(d.dusk_from), 0.0, 0.001)
	var mid := d.strength_at((d.dusk_from + d.dusk_full) / 2.0)
	assert_true(mid > 0.3 and mid < 0.7, "half way through dusk (%.2f)" % mid)
	assert_near(d.strength_at(d.dusk_full), 1.0, 0.001)
	assert_near(d.strength_at(23.5), 1.0, 0.001, "full at night")
	assert_near(d.strength_at(2.0), 1.0, 0.001)
	assert_near(d.strength_at(d.dawn_from), 1.0, 0.001)
	assert_near(d.strength_at(d.dawn_gone), 0.0, 0.001, "gone after dawn")
	var last := 1.0
	for i in 21:
		var s := d.strength_at(lerpf(d.dawn_from, d.dawn_gone, i / 20.0))
		assert_true(s <= last + 0.0001, "dawn only ever fades")
		last = s


# --- Choosing -------------------------------------------------------------------------------------

func test_the_nearest_lights_get_the_real_lights() -> void:
	var c := LightChooser.new()
	var ranges := {1: 6.0}
	for i in 40:
		c.put(Vector3i(i * 3, 10, 0), 1)
	assert_eq(c.count, 40)
	var pick := c.choose(Vector3(0, 10, 0), 5, 100.0, ranges)
	assert_eq(pick, [Vector3i(0, 10, 0), Vector3i(3, 10, 0), Vector3i(6, 10, 0), Vector3i(9, 10, 0), Vector3i(12, 10, 0)] as Array[Vector3i])
	assert_eq(c.choose(Vector3(60, 10, 0), 1, 100.0, ranges), [Vector3i(60, 10, 0)] as Array[Vector3i], "follows the camera")
	assert_eq(c.choose(Vector3(0, 10, 0), 50, 10.0, ranges).size(), 4, "nothing beyond reach (0, 3, 6, 9)")
	assert_eq(c.choose(Vector3(500, 10, 500), 5, 48.0, ranges).size(), 0, "none far away")
	assert_eq(c.choose(Vector3(0, 10, 0), 0, 100.0, ranges).size(), 0, "no pool, no lights")


func test_a_bright_light_further_off_beats_a_dim_one_nearer() -> void:
	var c := LightChooser.new()
	c.put(Vector3i(8, 0, 0), 2)  # glowcap, 3 blocks of light, 8 away
	c.put(Vector3i(-10, 0, 0), 1)  # lantern, 6 blocks of light, 10 away
	var pick := c.choose(Vector3(0.5, 0.5, 0.5), 1, 48.0, {1: 6.0, 2: 3.0})
	assert_eq(pick, [Vector3i(-10, 0, 0)] as Array[Vector3i])


func test_a_lit_block_keeps_its_light_unless_another_is_clearly_nearer() -> void:
	var c := LightChooser.new()
	var ranges := {1: 6.0}
	c.put(Vector3i(10, 0, 0), 1)
	c.put(Vector3i(-10, 0, 0), 1)
	var eye := Vector3(0.5, 0.5, 0.5)
	var first := c.choose(eye, 1, 48.0, ranges)
	# A step towards the other: still keeps the one it has.
	var kept := c.choose(eye + Vector3(-0.6, 0, 0) * signf(first[0].x), 1, 48.0, ranges, first)
	assert_eq(kept, first, "no flicker between two lanterns")
	# Well over towards the other: it moves.
	var moved := c.choose(eye + Vector3(-6, 0, 0) * signf(first[0].x), 1, 48.0, ranges, first)
	assert_true(moved[0] != first[0])


func test_choosing_is_the_same_every_time_and_works_on_negative_cells() -> void:
	var c := LightChooser.new()
	var ranges := {1: 6.0}
	for p: Vector3i in [Vector3i(-17, 5, -1), Vector3i(-16, 5, -1), Vector3i(-1, 5, -17), Vector3i(-1, 5, -16), Vector3i(15, 5, 15)]:
		c.put(p, 1)
	var a := c.choose(Vector3(-0.5, 5.5, -0.5), 5, 48.0, ranges)
	assert_eq(a.size(), 5, "squares on both sides of 0 are looked at")
	assert_eq(c.choose(Vector3(-0.5, 5.5, -0.5), 5, 48.0, ranges), a)
	c.remove(Vector3i(-17, 5, -1))
	c.remove(Vector3i(99, 9, 99))  # not there: nothing happens
	assert_eq(c.count, 4)
	assert_eq(c.get_id(Vector3i(-17, 5, -1)), -1)
	assert_eq(c.get_id(Vector3i(-16, 5, -1)), 1)
	c.put(Vector3i(-16, 5, -1), 2)
	assert_eq(c.count, 4, "changing a block does not count it twice")


# --- Where the light blocks are -------------------------------------------------------------------

func _generate_found(origin: Vector3i, ids: Dictionary) -> Array:
	var g := SeedVoxelGenerator.new(SEED)
	g.report_ids = ids
	var buffer := VoxelBuffer.new()
	buffer.create(16, 16, 16)
	g.generate_block(buffer, origin, 0)
	var found := g.take_found()
	assert_eq(g.take_found(), [], "taken once")
	# Every block noted is really there, and every such block in the chunk is noted.
	var in_buffer := 0
	for z in 16:
		for y in 16:
			for x in 16:
				if ids.has(buffer.get_voxel(x, y, z, VoxelBuffer.CHANNEL_TYPE)):
					in_buffer += 1
	assert_eq(found.size(), in_buffer, "all of them, at %s" % origin)
	for e: Array in found:
		assert_eq(TerrainGenerator.block_at(SEED, e[0].x, e[0].y, e[0].z), e[1])
	return found


func test_the_generator_notes_glowcaps_and_the_shrines_lantern() -> void:
	TerrainGenerator.use_version(5)
	var ids := _data().kinds
	# Glowcaps in the Ancient Grove.
	var g := TerrainGenerator.first_grove_center(SEED)
	var cap := Vector3i(-1, 0, 0)
	for dz in 48:
		for dx in 48:
			var col := TerrainGenerator.column_at(SEED, int(g.x) + dx, int(g.y) + dz)
			if col.get("plant", 0) == TerrainGenerator.GLOWCAP and cap.x == -1:
				for y in range(int(col.h) - 2, int(col.h) + 3):
					if TerrainGenerator.block_at(SEED, int(g.x) + dx, y, int(g.y) + dz) == TerrainGenerator.GLOWCAP:
						cap = Vector3i(int(g.x) + dx, y, int(g.y) + dz)
	assert_true(cap.x != -1, "the grove has glowcaps")
	var found := _generate_found(Vector3i(floori(cap.x / 16.0) * 16, floori(cap.y / 16.0) * 16, floori(cap.z / 16.0) * 16), ids)
	assert_true(found.has([cap, TerrainGenerator.GLOWCAP]), "this glowcap is noted")
	# The shrine's lantern, on its post (the shrine is cut into the mountain).
	var shrine: StructurePlacer.Placement = null
	for p: StructurePlacer.Placement in StructurePlacer.placements(SEED):
		if p.id == StructurePlacer.SHRINE:
			shrine = p
	var lantern := Vector3i(-1, 0, 0)
	var o := shrine.origin
	for z in range(o.z, o.z + 9):
		for y in range(o.y, o.y + 5):
			for x in range(o.x, o.x + 9):
				if TerrainGenerator.block_at(SEED, x, y, z) == BlockLibrary.LANTERN:
					lantern = Vector3i(x, y, z)
	assert_true(lantern.x != -1, "the shrine has a lantern")
	found = _generate_found(Vector3i(floori(lantern.x / 16.0) * 16, floori(lantern.y / 16.0) * 16, floori(lantern.z / 16.0) * 16), ids)
	assert_true(found.has([lantern, BlockLibrary.LANTERN]), "the shrine's lantern is noted")


func test_nothing_is_noted_without_report_ids() -> void:
	var g := SeedVoxelGenerator.new(SEED)
	var buffer := VoxelBuffer.new()
	buffer.create(16, 16, 16)
	g.generate_block(buffer, Vector3i(0, 16, 0), 0)
	assert_eq(g.take_found(), [])


# --- BlockLights ----------------------------------------------------------------------------------

func _lights(c: BuildingController, at: Array, hour: Array, found: Callable = Callable()) -> BlockLights:
	var lights := BlockLights.new()
	lights.setup(_data(), c, found, func() -> float: return hour[0], func() -> Variant: return at[0])
	host.add_child(lights)
	return lights


func _place(c: BuildingController, id: int, x: int, z: int) -> Vector3i:
	var pos := Vector3i(x, TerrainGenerator.height_at(SEED, x, z), z)
	assert_true(c.world_edit(pos, id).ok, "placed %d at %s" % [id, pos])
	return pos


func test_a_placed_lantern_lights_up_at_night_and_goes_when_broken() -> void:
	TerrainGenerator.use_version(5)
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	var at: Array = [Vector3(0.5, 40, 0.5)]
	var hour: Array = [12.0]
	var lights := _lights(c, at, hour)
	var pos := _place(c, BlockLibrary.LANTERN, 2, 3)
	at[0] = Vector3(pos) + Vector3(3, 1.6, 0)
	lights.refresh()
	assert_eq(lights.lit_cells(), [], "no lights by day")
	hour[0] = 22.0
	lights.refresh()
	assert_eq(lights.lit_cells(), [pos], "lit at night")
	var light: OmniLight3D = null
	for l: OmniLight3D in lights.get_children():
		if l.visible:
			light = l
	assert_true(light != null)
	assert_near(light.omni_range, 6.0, 0.01)
	assert_true(light.position.distance_to(Vector3(pos) + Vector3(0.5, 0.4, 0.5)) < 0.01, "on the lantern")
	for i in 10:
		lights._process(0.1)
	assert_near(light.light_energy, lights.data.kinds[BlockLibrary.LANTERN].energy, 0.01, "faded in")
	c.world_edit(pos, TerrainGenerator.AIR)
	lights.refresh()
	assert_eq(lights.lit_cells(), [], "broken: its light goes")
	for i in 10:
		lights._process(0.1)
	assert_false(light.visible, "faded out")
	lights.free()
	c.free()


func test_dozens_of_lanterns_share_the_pool_nearest_first() -> void:
	TerrainGenerator.use_version(5)
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	var placed: Array = []
	for i in 40:
		placed.append(_place(c, BlockLibrary.TORCH if i % 2 else BlockLibrary.LANTERN, (i % 8) * 4, (i / 8) * 4))
	var at: Array = [Vector3(0.5, float(placed[0].y) + 1.6, 0.5)]
	var lights := _lights(c, at, [23.0])
	lights.refresh()
	var lit := lights.lit_cells()
	assert_eq(lit.size(), lights.data.pool, "every light in use, no more")
	assert_eq(lights.get_child_count(), lights.data.pool, "the pool never grows")
	var expect := lights.chooser.choose(at[0], lights.data.pool, lights.data.reach, lights._ranges)
	for cell: Vector3i in expect:
		assert_true(lit.has(cell), "the nearest have them")
	assert_true(lit.has(placed[0]))
	assert_false(lit.has(placed[39]), "the far corner does not")
	# Loaded from the edit log (a saved world, or a client after the snapshot).
	var again := _lights(c, at, [23.0])
	again.refresh()
	assert_eq(again.lit_cells().size(), lights.data.pool)
	again.free()
	lights.free()
	c.free()


func test_generated_lights_come_from_the_generator_unless_edited() -> void:
	TerrainGenerator.use_version(5)
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	var cap := Vector3i(5, TerrainGenerator.height_at(SEED, 5, 5), 5)
	var gone := Vector3i(9, TerrainGenerator.height_at(SEED, 9, 5), 5)
	c.world_edit(gone, BlockLibrary.PLANKS)  # a player put something else there
	var queue: Array = [[[cap, TerrainGenerator.GLOWCAP], [gone, TerrainGenerator.GLOWCAP]]]
	var found := func() -> Array:
		return queue.pop_front() if not queue.is_empty() else []
	var lights := _lights(c, [Vector3(cap) + Vector3(1, 1, 1)], [0.0], found)
	lights.refresh()
	assert_eq(lights.lit_cells(), [cap])
	assert_eq(lights.chooser.get_id(gone), -1, "an edited cell is left to the edit")
	lights.refresh()
	assert_eq(lights.lit_cells(), [cap], "found once is enough")
	lights.free()
	c.free()
