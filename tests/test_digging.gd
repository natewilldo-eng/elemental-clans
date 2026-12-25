extends "res://tests/base_test.gd"
## S4-3: breaking takes a moment (data/digging.json); pickaxes, axes and shovels speed up their kind
## of block (test_tool_wear.gd: they wear out); the host refuses breaks faster than the best tool allows.

const SEED := 12345
const TOOLS := ["wood_pickaxe", "wood_axe", "wood_shovel", "stone_pickaxe", "stone_axe", "stone_shovel", "iron_pickaxe", "iron_axe", "iron_shovel", "skystone_pickaxe", "skystone_axe", "skystone_shovel"]


func _digging() -> Digging:
	return Digging.load_file(ItemRegistry.load_file())


func test_every_listed_block_is_a_real_item_with_a_known_tool() -> void:
	var d := _digging()
	assert_true(d.blocks.size() > 30, "the file loaded")
	for item in d.blocks:
		assert_true(d.registry.has_item(item), "%s is an item" % item)
		assert_true(d.blocks[item][1] in ["", "pick", "axe", "shovel"])


func test_break_times_by_hand_and_with_each_tool() -> void:
	var d := _digging()
	assert_near(d.seconds_for(TerrainGenerator.STONE, ""), 2.4, 0.001, "stone by hand takes a while")
	assert_near(d.seconds_for(TerrainGenerator.STONE, "wood_pickaxe"), 0.96, 0.001)
	assert_near(d.seconds_for(TerrainGenerator.STONE, "stone_pickaxe"), 0.6, 0.001)
	assert_near(d.seconds_for(TerrainGenerator.STONE, "stone_axe"), 2.4, 0.001, "the wrong tool is no help")
	assert_near(d.seconds_for(TerrainGenerator.STONE, "skystone_pickaxe"), 2.4 / 6.5, 0.001, "S6-20")
	assert_near(d.seconds_for(TerrainGenerator.LOG, "stone_axe"), 0.45, 0.001)
	assert_near(d.seconds_for(TerrainGenerator.DIRT, "wood_shovel"), 0.2, 0.001)
	assert_eq(d.seconds_for(TerrainGenerator.FLOWER, ""), 0.0, "flowers break at once")
	assert_eq(d.seconds_for(BlockLibrary.TORCH, ""), 0.0)
	assert_near(d.seconds_for(BlockLibrary.DOOR_TOP + 2, ""), d.seconds_for(BlockLibrary.DOOR, ""), 0.001, "both halves of a door")
	assert_near(d.seconds_for(BlockLibrary.BED_HEAD, ""), d.seconds_for(BlockLibrary.BED, ""), 0.001, "both halves of a bed")
	assert_near(d.seconds_for(BlockLibrary.PLANK_STAIRS + 2, "wood_axe"), 1.2 / 2.5, 0.001, "every way a stair faces")
	assert_near(d.seconds_for(TerrainGenerator.LEAVES, "stone_axe"), 0.25, 0.001, "leaves are quick anyway")


func test_the_best_tool_carried_counts() -> void:
	var d := _digging()
	var inv := Inventory.new(d.registry)
	assert_near(d.best_seconds(TerrainGenerator.STONE, inv), 2.4, 0.001, "nothing carried: by hand")
	inv.add("wood_pickaxe", 1)
	inv.add("stone_pickaxe", 1)
	assert_near(d.best_seconds(TerrainGenerator.STONE, inv), 0.6, 0.001)
	assert_near(d.best_seconds(TerrainGenerator.STONE, null), 2.4, 0.001)


func test_tools_are_crafted_have_pictures_and_do_not_stack() -> void:
	var reg := ItemRegistry.load_file()
	var crafter := Crafter.load_file(reg)
	for tool in TOOLS:
		assert_true(reg.has_item(tool), tool)
		assert_eq(reg.max_stack(tool), 1)
		assert_true(reg.dig_kind(tool) != "" and reg.dig_speed(tool) > 1.0, "%s digs" % tool)
		assert_true(crafter.recipes.has(tool), "%s has a recipe" % tool)
		assert_true(ItemIcons.image_for(tool, reg) != null)
	var inv := Inventory.new(reg)
	inv.add("planks", 3)
	inv.add("stick", 2)
	assert_eq(crafter.can_craft(inv, "wood_pickaxe", []), "missing_station", "tools need the workbench")
	assert_true(crafter.craft(inv, "wood_pickaxe", ["workbench"]).ok)
	assert_eq(reg.dig_kind("planks"), "", "an ordinary item digs nothing")
	assert_eq(reg.dig_speed("planks"), 1.0)
	var odd := ItemRegistry.from_dict({"items": {"spoon": {"name": "Spoon", "dig": {"kind": "spoon", "speed": 9}},
		"fast": {"name": "Fast", "dig": {"kind": "pick", "speed": 0.1}}}})
	assert_eq(odd.dig_kind("spoon"), "", "unknown kinds are ignored")
	assert_eq(odd.dig_speed("fast"), 1.0, "a tool is never slower than a hand")


func test_the_host_refuses_breaks_faster_than_the_best_tool_allows() -> void:
	var reg := ItemRegistry.load_file()
	var guest := Inventory.new(reg)
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	c.digging = Digging.load_file(reg)
	var now := [0]
	c.clock = func() -> int: return now[0]
	var x := 20
	var top := Vector3i(x, TerrainGenerator.height_at(SEED, x, 0), 0)
	for i in 4:
		c.world_edit(top + Vector3i(0, 1 + i, 0), TerrainGenerator.STONE)
	assert_true(c.host_edit(2, top + Vector3i(0, 4, 0), TerrainGenerator.AIR, null, guest).ok, "the first break")
	now[0] = 1000
	assert_eq(c.host_edit(2, top + Vector3i(0, 3, 0), TerrainGenerator.AIR, null, guest).error, "too_soon",
		"stone by hand needs about 2.4 s")
	assert_eq(c.block_at(top + Vector3i(0, 3, 0)), TerrainGenerator.STONE, "still there")
	now[0] = 1800
	assert_true(c.host_edit(2, top + Vector3i(0, 3, 0), TerrainGenerator.AIR, null, guest).ok, "long enough (with slack)")
	guest.add("stone_pickaxe", 1)
	now[0] = 2300
	assert_true(c.host_edit(2, top + Vector3i(0, 2, 0), TerrainGenerator.AIR, null, guest).ok, "a pickaxe is quicker")
	# Another player is timed on their own.
	assert_true(c.host_edit(3, top + Vector3i(0, 1, 0), TerrainGenerator.AIR, null, Inventory.new(reg)).ok)
	# Placing is never timed, nor is the world itself.
	assert_true(c.world_edit(top + Vector3i(0, 1, 0), TerrainGenerator.STONE).ok)
	assert_true(c.world_edit(top + Vector3i(0, 1, 0), TerrainGenerator.AIR).ok)
	c.free()


func test_without_digging_one_click_still_breaks() -> void:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	var top := Vector3i(0, TerrainGenerator.height_at(SEED, 0, 0), 0)
	assert_true(c.host_edit(2, top, TerrainGenerator.AIR, null, Inventory.new(reg)).ok)
	assert_true(c.host_edit(2, top + Vector3i.DOWN, TerrainGenerator.AIR, null, Inventory.new(reg)).ok, "no timing")
	c.free()


func test_cracks_grow_as_the_hold_goes_on() -> void:
	assert_eq(DigCracks.stage_for(0.0), 0)
	assert_eq(DigCracks.stage_for(0.99), DigCracks.STAGES - 1)
	assert_eq(DigCracks.stage_for(5.0), DigCracks.STAGES - 1)
	var dark := []
	for s in DigCracks.STAGES:
		var img := DigCracks.make_image(s)
		var n := 0
		for y in DigCracks.SIZE:
			for x in DigCracks.SIZE:
				if img.get_pixel(x, y).a > 0.0:
					n += 1
		dark.append(n)
	for s in range(1, DigCracks.STAGES):
		assert_true(dark[s] > dark[s - 1], "stage %d shows more cracks (%s)" % [s, dark])
