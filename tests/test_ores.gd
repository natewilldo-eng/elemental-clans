extends "res://tests/base_test.gd"
## S8-12: coal and iron in the rock (terrain version 12), and what they are for.

const T := preload("res://scripts/systems/building/terrain_generator.gd")
const SEED := 12345
## Never change these for a released version: people dig in worlds made with it.
const GOLDEN := {12345: "10439a6aae0180524be3d69ee350a5eda793055c3228b172d561f39617c30d33",
	777: "2d71aebb4a8192dc9108c4ff8ed58df25967601d6c58c2191c62f1626594390d"}


func _begin() -> void:
	T.use_version(T.VERSION)
	Catacombs.close([])
	Mazes.close([])
	Caves.close([])


func _print_of(world_seed: int) -> String:
	var parts := PackedStringArray()
	for x in range(-40, 40):
		for z in range(-40, 40):
			var c := Ores.column(world_seed, x, z, 30)
			for y: int in c:
				parts.append("%d,%d,%d:%d" % [x, y, z, c[y]])
	return ";".join(parts).sha256_text()


func test_the_ore_stays_where_it_is() -> void:
	for sd: int in GOLDEN:
		assert_eq(_print_of(sd), GOLDEN[sd], "seed %d" % sd)


func test_coal_everywhere_and_iron_deep_down() -> void:
	var coal := 0
	var iron := 0
	for x in range(0, 100):
		for z in range(0, 100):
			var c := Ores.column(SEED, x, z, 30)
			for y: int in c:
				assert_true(y <= 30 - Ores.COVER)
				if c[y] == T.IRON_ORE:
					iron += 1
					assert_true(y < Ores.IRON_TOP, "iron is deep down")
				else:
					coal += 1
	var rock := 100 * 100 * (30 - Ores.COVER - Ores.LOWEST)
	assert_true(coal > rock * 0.003 and coal < rock * 0.02, "coal: %.4f" % (float(coal) / rock))
	assert_true(iron > rock * 0.0015 and iron < rock * 0.012, "iron: %.4f" % (float(iron) / rock))


func test_only_plain_stone_gives_way() -> void:
	_begin()
	var places: Array[Vector2i] = [Vector2i.ZERO, Vector2i(Caves.near(SEED, Vector2.ZERO, 1200.0)[0].center), Vector2i(T.first_highlands_center(SEED).round()), Vector2i(T.first_ruinwood_center(SEED).round())]
	var ore := 0
	for at in places:
		for i in 260:
			var x := at.x - 20 + (i * 7) % 41
			var z := at.y - 20 + (i * 11) % 43
			T.use_version(11)
			var was := T.column_at(SEED, x, z)
			T.use_version(12)
			var now := T.column_at(SEED, x, z)
			assert_eq([now.h, now.top], [was.h, was.top])
			for y in range(-30, int(now.top) + 1, 1):
				var a := T.block_in_column(was, x, y, z)
				var b := T.block_in_column(now, x, y, z)
				if a != b:
					ore += 1
					if a != T.STONE or not b in [T.COAL_ORE, T.IRON_ORE] or y > int(now.h) - Ores.COVER:
						assert_true(false, "%d became %d at %s" % [a, b, Vector3i(x, y, z)])
	assert_true(ore > 100, str(ore))


func test_an_older_world_is_given_it_and_keeps_what_was_built() -> void:
	_begin()
	T.use_version(11)
	var at := Vector3i.ZERO
	for x in 60:
		for y: int in Ores.column(SEED, x, 3, T.height_at(SEED, x, 3)):
			at = Vector3i(x, y, 3)
	assert_true(at != Vector3i.ZERO)
	var log := WorldEditLog.new(SEED)
	assert_true(log.request_edit(1, at, BlockLibrary.PLANKS).ok)
	var env: Dictionary = JSON.parse_string(JSON.stringify(WorldSave.build_envelope(log)))
	assert_eq(int(env.terrain_version), 11)
	var save := {"envelope": WorldSave.migrate(env).envelope, "log": log}
	assert_true(WorldSave.use_terrain_of(save))
	assert_eq([T.version, int(save.envelope.terrain_version)], [T.VERSION, T.VERSION])
	assert_eq(log.get_block(at), BlockLibrary.PLANKS)
	assert_true(T.block_at(SEED, at.x, at.y, at.z) in [T.COAL_ORE, T.IRON_ORE])
	_begin()


func test_digging_it_and_making_things_of_it() -> void:
	_begin()
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	var inv := Inventory.new(reg)
	c.setup(SEED, reg, inv)
	host.add_child(c)
	c._give_drops(inv, T.COAL_ORE, Vector3i.ZERO, 1)
	c._give_drops(inv, T.IRON_ORE, Vector3i.ZERO, 2)
	assert_eq([inv.count("coal"), inv.count("coal_ore"), inv.count("iron_ore")], [1, 0, 1])
	assert_eq(reg.drop_of("stone"), "stone")
	assert_eq(reg.drop_of("nonsense"), "nonsense")
	var crafter := Crafter.load_file(reg)
	assert_eq(crafter.can_craft(inv, "iron_ingot", ["workbench"]), "missing_station")
	assert_true(crafter.craft(inv, "iron_ingot", ["kiln"]).ok)
	assert_eq([inv.count("coal"), inv.count("iron_ore"), inv.count("iron_ingot")], [0, 0, 1])
	inv.add("coal", 1)
	inv.add("stick", 3)
	assert_true(crafter.craft(inv, "torch_coal", []).ok)
	assert_true(crafter.craft(inv, "iron_shovel", ["workbench"]).ok)
	for item: String in ["coal", "coal_ore", "iron_ore", "iron_ingot", "iron_pickaxe", "iron_axe", "iron_shovel"]:
		assert_true(ItemIcons.image_for(item, reg) != null, item)
	assert_true(reg.dig_speed("stone_axe") < reg.dig_speed("iron_axe") and reg.dig_speed("iron_axe") < reg.dig_speed("skystone_axe"))
	c.free()
