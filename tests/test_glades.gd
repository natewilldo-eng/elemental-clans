extends "res://tests/base_test.gd"
## S4-10: enchanted groves (terrain version 5, Glades): one within a few minutes' walk of spawn in
## every world, a ring of silver trees around a clearing of flowers, a memory stone at the middle,
## fireflies and a glow at night, and wild creatures a little easier to befriend inside.

const SEEDS := [12345, 777, 1, 42, -5, 9, 2024]
const Taming := preload("res://tests/test_taming.gd")
const OTHER_TREES := [TerrainGenerator.LOG, TerrainGenerator.LEAVES, TerrainGenerator.BIRCH_LEAVES, TerrainGenerator.PINE_LOG,
	TerrainGenerator.PINE_NEEDLES, TerrainGenerator.ELDER_LOG, TerrainGenerator.ELDER_LEAVES]


func test_every_world_has_a_glade_a_short_walk_from_spawn() -> void:
	TerrainGenerator.use_version(5)
	for s: int in SEEDS:
		var gs := Glades.glades(s)
		assert_true(gs.size() >= 1, "seed %d has a glade" % s)
		var first: Dictionary = gs[0]
		var d := Vector2(first.center).length()
		assert_true(d >= Glades.FIRST_MIN - 1.0 and d <= Glades.FIRST_MAX + 1.0, "seed %d: %d blocks from spawn" % [s, d])
		for g: Dictionary in gs:
			var c: Vector2i = g.center
			assert_eq(TerrainGenerator.highland_weight(s, c.x, c.y), 0.0, "not in the mountains")
			assert_false(StructurePlacer.near(s, c.x, c.y, int(Glades.RING)), "away from structures")
			for k in 12:
				var a := TAU * k / 12.0
				var p := c + Vector2i(roundi(cos(a) * Glades.RING), roundi(sin(a) * Glades.RING))
				assert_false(TerrainGenerator.is_wet(s, p.x, p.y), "dry land")
				assert_true(PathPlanner.at(s, p.x, p.y).is_empty(), "off the paths")
		for i in gs.size():
			for j in range(i + 1, gs.size()):
				assert_true(Vector2(gs[i].center).distance_to(Vector2(gs[j].center)) >= 200.0, "far apart")
	# Most glades lie where meadow meets grove.
	var border := 0
	for s: int in SEEDS:
		var c: Vector2i = Glades.glades(s)[0].center
		var w := TerrainGenerator.grove_weight(s, c.x, c.y)
		if w > 0.15 and w < 0.7:
			border += 1
	assert_true(border >= SEEDS.size() - 1, "at the grove's edge (%d of %d)" % [border, SEEDS.size()])
	TerrainGenerator.use_version(4)
	assert_eq(Glades.glades(12345), [], "none before version 5")
	TerrainGenerator.use_version(5)


func test_a_ring_of_silver_trees_round_a_clearing_of_flowers() -> void:
	TerrainGenerator.use_version(5)
	for s: int in [12345, 777]:
		var g: Dictionary = Glades.glades(s)[0]
		var c: Vector2i = g.center
		var flowers := 0
		var open := 0
		for dz in range(-12, 13):
			for dx in range(-12, 13):
				var x := c.x + dx
				var z := c.y + dz
				if Vector2(dx, dz).length() <= Glades.CLEAR_OF_TREES - 2.0:
					var ground := TerrainGenerator.height_at(s, x, z)
					for y in range(ground + 1, ground + 16):
						var b := TerrainGenerator.block_at(s, x, y, z)
						assert_false(b in OTHER_TREES, "seed %d: only the silver ring near the middle (%d, %d, %d: %d)" % [s, x, y, z, b])
				if Vector2(dx, dz).length() <= Glades.CLEARING:
					open += 1
					var h := TerrainGenerator.height_at(s, x, z)
					assert_true(TerrainGenerator.block_at(s, x, h, z) in [TerrainGenerator.GRASS, TerrainGenerator.DIRT], "grass in the clearing")
					if TerrainGenerator.block_at(s, x, h + 1, z) == TerrainGenerator.FLOWER:
						flowers += 1
					for y in range(h + 2, h + 6 if Vector2(dx, dz).length() <= Glades.CLEARING - 1.0 else h + 2):
						assert_eq(TerrainGenerator.block_at(s, x, y, z), TerrainGenerator.AIR, "open sky over the clearing")
		assert_true(flowers > open / 3, "full of flowers (%d of %d)" % [flowers, open])
		var silver := 0
		for t: Dictionary in g.trees:
			assert_eq(TerrainGenerator.block_at(s, int(t.x), int(t.base), int(t.z)), TerrainGenerator.BIRCH_LOG, "a pale trunk")
			var top := int(t.base) + int(t.height) - 1
			if TerrainGenerator.block_at(s, int(t.x) + 1, top, int(t.z)) == TerrainGenerator.SILVER_LEAVES:
				silver += 1
		assert_eq(silver, Glades.RING_TREES, "silver leaves on every tree of the ring")
		# The middle is left clear for the stone.
		var mid := TerrainGenerator.height_at(s, c.x, c.y)
		assert_eq(TerrainGenerator.block_at(s, c.x, mid + 1, c.y), TerrainGenerator.AIR)


func test_a_memory_stone_stands_in_the_middle() -> void:
	TerrainGenerator.use_version(5)
	var s := 12345
	var g: Dictionary = Glades.glades(s)[0]
	var found := false
	for st: Dictionary in StonePlacer.stones(s, 10):
		if st.key == "glade_" + String(g.key):
			found = true
			var c: Vector2i = g.center
			assert_eq(st.cell, Vector3i(c.x, TerrainGenerator.height_at(s, c.x, c.y) + 1, c.y))
	assert_true(found, "a stone at the glade")


func test_fireflies_at_night_and_a_glow_from_dusk() -> void:
	assert_eq(GladeEffects.glow_at(12.0), 0.0, "none by day")
	assert_near(GladeEffects.glow_at(18.5), 0.5, 0.01, "coming up at dusk")
	assert_eq(GladeEffects.glow_at(23.0), 1.0)
	assert_eq(GladeEffects.glow_at(2.0), 1.0)
	assert_eq(GladeEffects.glow_at(8.0), 0.0, "gone by morning")
	assert_false(GladeEffects.fireflies_at(12.0))
	assert_true(GladeEffects.fireflies_at(22.0))
	assert_true(GladeEffects.fireflies_at(3.0))
	TerrainGenerator.use_version(5)
	var fx := GladeEffects.make(Glades.glades(12345)[0])
	var h := [12.0]
	fx.hour = func() -> float: return h[0]
	host.add_child(fx)
	fx._process(1.0)
	assert_false(fx.fireflies.emitting)
	assert_false(fx.glow.visible)
	h[0] = 22.0
	fx._process(1.0)
	assert_true(fx.fireflies.emitting, "fireflies at night")
	assert_true(fx.glow.visible and fx.glow.light_energy > 0.0, "a soft glow")
	fx.free()


func test_creatures_are_easier_to_befriend_in_a_glade() -> void:
	assert_near(Glades.eased_needs("patience", 20.0), 12.0, 0.01)
	assert_eq(Glades.eased_needs("return", 3.0), 2.0)
	assert_eq(Glades.eased_needs("fetch", 1.0), 1.0, "never less than one")
	TerrainGenerator.use_version(5)
	var t := Taming.new()
	t.host = host
	var w := t._world()
	w.s.world_seed = Taming.SEED
	var g: Dictionary = Glades.glades(Taming.SEED)[0]
	var mid := Vector3(g.center.x + 0.5, int(g.y) + 1.0, g.center.y + 0.5)
	var species := t._species("return", 3.0)
	var outside := t._wild(w, species)
	assert_eq(w.s.taming_needs(outside), 3.0, "the usual outside")
	w.bodies[t.A].global_position = mid
	var inside := t._wild(w, species)
	assert_eq(w.s.taming_needs(inside), 2.0, "a little easier inside")
	assert_eq(w.s.handle_interact(t.A, "", inside.id), "visit")
	w.day[0] = 1
	assert_eq(w.s.handle_interact(t.A, "", inside.id), "claimed", "two days are enough in a glade")
	t._free(w)
