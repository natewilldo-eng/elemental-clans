extends "res://tests/base_test.gd"
## S4-5: rivers, lakes and sandy shores (terrain version 5), and the kiln that turns sand into glass.
## Water is a pure function of the seed: lakes in hollows, a first lake near every spawn, rivers
## through it; spawn and the watchtower stay dry; nothing grows or spawns on the shore or in water.

const SEEDS := [12345, 777, 1, 42, -5]

func test_every_world_has_a_lake_and_a_river_a_short_walk_from_spawn() -> void:
	TerrainGenerator.use_version(5)  # (every test leaves the newest version in use)
	for s: int in SEEDS:
		var lake := TerrainGenerator.first_lake_center(s)
		assert_true(lake.length() < 140.0, "seed %d: the first lake is near" % s)
		var lake_water := 0
		for dx in range(-6, 7, 2):
			for dz in range(-6, 7, 2):
				if TerrainGenerator.has_water(s, int(lake.x) + dx, int(lake.y) + dz):
					lake_water += 1
		assert_true(lake_water >= 40, "seed %d: the first lake has water (%d)" % [s, lake_water])
		# A river: water in a river channel, away from the first lake, within 250 blocks of spawn.
		var n := TerrainGenerator._noises_for(s)
		var v := TerrainGenerator._river_value(s, n)
		var nearest := INF
		for x in range(-250, 251, 2):
			for z in range(-250, 251, 2):
				var p := Vector2(x, z)
				if p.length() > 250.0 or p.distance_to(lake) < TerrainGenerator.FIRST_LAKE_RADIUS * 1.5:
					continue
				if absf(n.rivers.get_noise_2d(p.x, p.y) - v) < TerrainGenerator.RIVER_BED * 0.4 \
						and TerrainGenerator.has_water(s, x, z):
					nearest = minf(nearest, p.length())
		assert_true(nearest < 250.0, "seed %d: a river within a short walk (nearest %s)" % [s, nearest])


func test_spawn_and_the_watchtower_stay_dry() -> void:
	TerrainGenerator.use_version(5)  # (every test leaves the newest version in use)
	for s: int in SEEDS:
		for x in range(-72, 73, 3):
			for z in range(-72, 73, 3):
				if Vector2(x, z).length() <= TerrainGenerator.DRY_RADIUS:
					assert_false(TerrainGenerator.is_wet(s, x, z), "seed %d: spawn meadow dry at %d,%d" % [s, x, z])
		var tower: StructurePlacer.Placement = StructurePlacer.placements(s)[0]
		for x in range(tower.origin.x - 6, tower.origin.x + tower.structure.size.x + 6):
			for z in range(tower.origin.z - 6, tower.origin.z + tower.structure.size.z + 6):
				assert_false(TerrainGenerator.is_wet(s, x, z), "seed %d: no water at the watchtower" % s)


func test_v5_only_ever_lowers_the_ground_and_only_away_from_spawn() -> void:
	for s: int in [12345, 777]:
		for x in range(-300, 301, 7):
			for z in range(-300, 301, 7):
				TerrainGenerator.use_version(4)
				var old := TerrainGenerator.height_at(s, x, z)
				TerrainGenerator.use_version(5)
				var now := TerrainGenerator.height_at(s, x, z)
				if TerrainGenerator.highland_weight(s, x, z) == 0.0 and PathPlanner.at(s, x, z).is_empty():  # (the Highlands lift it: test_highlands.gd; paths are evened out: test_paths.gd)
					assert_true(now <= old, "water never raises the ground")
				if Vector2(x, z).length() <= TerrainGenerator.DRY_RADIUS:
					assert_eq(now, old, "the spawn meadow is exactly as before")
				assert_true(now >= int(TerrainGenerator.SEA_LEVEL - 1 - TerrainGenerator.LAKE_DEPTH) - 1, "not too deep")


func test_water_columns_are_sand_under_water_up_to_the_sea_level() -> void:
	TerrainGenerator.use_version(5)  # (every test leaves the newest version in use)
	var s := 12345
	var c := TerrainGenerator.first_lake_center(s)
	var x := int(c.x)
	var z := int(c.y)
	var col := TerrainGenerator.column_at(s, x, z)
	var h: int = col.h
	assert_true(h < TerrainGenerator.SEA_LEVEL)
	assert_eq(TerrainGenerator.block_in_column(col, x, h, z), TerrainGenerator.SAND, "a sandy bed")
	assert_eq(TerrainGenerator.block_in_column(col, x, h - 2, z), TerrainGenerator.SAND)
	assert_eq(TerrainGenerator.block_in_column(col, x, h - 3, z), TerrainGenerator.DIRT)
	for y in range(h + 1, TerrainGenerator.SEA_LEVEL + 1):
		assert_eq(TerrainGenerator.block_in_column(col, x, y, z), TerrainGenerator.WATER, "water at %d" % y)
	assert_eq(TerrainGenerator.block_in_column(col, x, TerrainGenerator.SEA_LEVEL + 1, z), TerrainGenerator.AIR)
	assert_eq(int(col.top), TerrainGenerator.SEA_LEVEL, "the column reaches the surface")
	# A shore column: sand, no water above it.
	var found := false
	for dx in range(0, 60):
		var sx := x + dx
		var sh := TerrainGenerator.height_at(s, sx, z)
		if sh == TerrainGenerator.SEA_LEVEL or sh == TerrainGenerator.SEA_LEVEL + 1:
			var sc := TerrainGenerator.column_at(s, sx, z)
			assert_eq(TerrainGenerator.block_in_column(sc, sx, sh, z), TerrainGenerator.SAND, "a sandy shore")
			assert_eq(TerrainGenerator.block_in_column(sc, sx, sh + 1, z), TerrainGenerator.AIR)
			found = true
			break
	assert_true(found, "the lake has a shore")


func test_nothing_grows_or_spawns_on_the_shore_or_in_water() -> void:
	TerrainGenerator.use_version(5)  # (every test leaves the newest version in use)
	var s := 12345
	var c := Vector2i(TerrainGenerator.first_lake_center(s).round())
	for cx in range(floori((c.x - 60) / 8.0), floori((c.x + 60) / 8.0) + 1):
		for cz in range(floori((c.y - 60) / 8.0), floori((c.y + 60) / 8.0) + 1):
			var t := TerrainGenerator.tree_in_cell(s, cx, cz)
			if not t.is_empty():
				assert_false(TerrainGenerator.is_wet(s, int(t.x), int(t.z)), "no tree on sand or in water")
	for x in range(c.x - 60, c.x + 61, 2):
		for z in range(c.y - 60, c.y + 61, 2):
			if TerrainGenerator.is_wet(s, x, z):
				var col := TerrainGenerator.column_at(s, x, z)
				assert_false(col.flower, "no flowers on the shore")
	var species := WildSpawner.by_biome(PetSpecies.load_all())
	for spot: Dictionary in WildSpawner.spots_near(s, Vector3(c.x, 0, c.y), 200.0, species):
		var p: Vector3 = spot.pos
		assert_false(TerrainGenerator.is_wet(s, floori(p.x), floori(p.z)), "no creature starts in water")
	for stone: Dictionary in StonePlacer.stones(s, 10):
		var cell: Vector3i = stone.cell
		assert_false(TerrainGenerator.is_wet(s, cell.x, cell.z), "no memory stone on the shore")


func test_older_worlds_have_no_water() -> void:
	TerrainGenerator.use_version(5)  # (every test leaves the newest version in use)
	TerrainGenerator.use_version(4)
	var c := TerrainGenerator.first_lake_center(12345)
	assert_false(TerrainGenerator.has_water(12345, int(c.x), int(c.y)))
	assert_false(TerrainGenerator.is_wet(12345, int(c.x), int(c.y)))
	TerrainGenerator.use_version(5)


func test_sand_digs_and_the_kiln_turns_it_into_glass() -> void:
	TerrainGenerator.use_version(5)  # (every test leaves the newest version in use)
	var reg := ItemRegistry.load_file()
	assert_eq(reg.item_for_block(TerrainGenerator.SAND), "sand", "breaking sand gives sand")
	var crafter := Crafter.load_file(reg)
	assert_eq(crafter.recipes["kiln"].station, "workbench", "a kiln is built at the workbench")
	assert_eq(crafter.recipes["glass"].station, "kiln", "glass is made at a kiln")
	assert_eq(crafter.recipes["charcoal"].station, "kiln", "charcoal too")
	var inv := Inventory.new(reg)
	inv.add("sand", 4)
	inv.add("stone", 8)
	assert_eq(crafter.can_craft(inv, "glass", ["workbench"]), "missing_station")
	assert_true(crafter.craft(inv, "kiln", ["workbench"]).ok)
	assert_true(crafter.craft(inv, "glass", ["kiln"]).ok)
	assert_eq(inv.count("glass"), 4)
	# A kiln placed in the world is a station nearby.
	var c := BuildingController.new()
	c.setup(12345, reg, Inventory.new(reg))
	var at := Vector3i(5, 40, 5)
	assert_eq(CraftSync.stations_near(c, Vector3(at)), [])
	c.world_edit(at, BlockLibrary.KILN)
	assert_eq(CraftSync.stations_near(c, Vector3(at) + Vector3(2, 0, 0)), ["kiln"])
	c.world_edit(at + Vector3i(1, 0, 0), BlockLibrary.WORKBENCH)
	var both := CraftSync.stations_near(c, Vector3(at))
	assert_true(both.has("kiln") and both.has("workbench"), str(both))
	assert_true(BlockLibrary.block_ids().has(BlockLibrary.KILN))
	assert_eq(InventoryScreen.station_tag("kiln"), "  " + Strings.t("ui.craft.kiln_tag"))
	assert_eq(InventoryScreen.station_tag("hand"), "")
	assert_eq(InventoryScreen.station_line(["kiln", "workbench"]), Strings.t("ui.craft.at_both"))
	c.free()
