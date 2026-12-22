extends "res://tests/base_test.gd"
## S5-9: wildlife: where and when each kind lives (the same on every peer), and scattering from players.

const SEED := 12345
const NOON := 600.0


func _all(kind: String, center: Vector2, reach: float, world_seed := SEED) -> Array:
	var out: Array = []
	var size: float = Wildlife.CELL[kind]
	for cz in range(floori((center.y - reach) / size), floori((center.y + reach) / size) + 1):
		for cx in range(floori((center.x - reach) / size), floori((center.x + reach) / size) + 1):
			out.append_array(Wildlife.in_cell(world_seed, kind, Vector2i(cx, cz)))
	return out


func _below(at: Vector3) -> int:
	var c := Vector3i((at + Vector3(0, 0.1, 0)).floor()) + Vector3i.DOWN
	return TerrainGenerator.block_at(SEED, c.x, c.y, c.z)


func _shore() -> Vector2:
	return Coast.first_shore(SEED, 0.0)


func test_butterflies_fly_over_meadow_flowers() -> void:
	TerrainGenerator.use_version(6)
	var found := _all(Wildlife.BUTTERFLY, Vector2(-30, 40), 60.0)
	print("butterflies: ", found.size())
	assert_true(found.size() >= 8 and found.size() < 160, "%d" % found.size())
	for c: Dictionary in found:
		assert_eq(TerrainGenerator.biome_at(SEED, floori(c.home.x), floori(c.home.z)), "meadow")
		assert_true(Wildlife.still_there(c, c.home, func(b: Vector3i) -> int: return TerrainGenerator.block_at(SEED, b.x, b.y, b.z)), "a flower under it")
		for t: float in [0.0, 33.0, 700.0]:
			assert_true((Wildlife.where(c, t).at as Vector3).distance_to(c.home) < 2.6, "stays by it")


func test_crabs_live_on_the_beach_and_fish_in_the_water() -> void:
	TerrainGenerator.use_version(6)
	var at := _shore()
	var crabs := _all(Wildlife.CRAB, at, 130.0)
	var fish := _all(Wildlife.FISH, at, 90.0)
	print("crabs: ", crabs.size(), " fish: ", fish.size())
	assert_true(crabs.size() >= 5 and fish.size() >= 10, "%d crabs, %d fish" % [crabs.size(), fish.size()])
	for c: Dictionary in crabs:
		assert_true(_below(c.home) in [TerrainGenerator.SAND, TerrainGenerator.SHELL_SAND], "on sand")
	for f: Dictionary in fish:
		for t: float in [0.0, 5.0, 11.0, 80.0]:
			var p := Vector3i((Wildlife.where(f, t).at as Vector3).floor())
			assert_true(BlockLibrary.is_water(TerrainGenerator.block_at(SEED, p.x, p.y, p.z)), "in the water at %s" % p)
	assert_true(_all(Wildlife.CRAB, Vector2.ZERO, 100.0).is_empty(), "no crabs in the meadow")
	assert_true(_all(Wildlife.FISH, TerrainGenerator.first_lake_center(SEED), 30.0).size() > 0, "fish in the first lake")


func test_birds_perch_on_trees_and_roofs_and_fly_between_them() -> void:
	TerrainGenerator.use_version(6)
	var birds := _all(Wildlife.BIRD, Vector2.ZERO, 200.0)
	print("birds: ", birds.size())
	assert_true(birds.size() >= 10, "%d" % birds.size())
	for b: Dictionary in birds:
		for perch: Vector3 in [b.a, b.b]:
			assert_true(BuildingController.is_solid(_below(perch)), "something to stand on at %s" % perch)
		var highest := 0.0
		var sat := 0
		var last: Vector3 = Wildlife.where(b, 0.0).at
		for i in range(1, 961):
			var w := Wildlife.where(b, i * 0.1)
			assert_true((w.at as Vector3).distance_to(last) < 3.0, "no sudden jumps (%s)" % (w.at as Vector3).distance_to(last))
			last = w.at
			highest = maxf(highest, last.y - maxf(b.a.y, b.b.y))
			sat += 1 if w.moving == 0.0 else 0
			if i % 5 == 0:
				assert_true(last.y > TerrainGenerator.height_at(SEED, floori(last.x), floori(last.z)), "over the ground at %s" % last)
		assert_true(highest > 5.0 and sat > 500, "sits a while, then flies over")


func test_the_same_for_every_peer_and_other_worlds_differ() -> void:
	TerrainGenerator.use_version(6)
	for kind in Wildlife.KINDS:
		var a := _all(kind, _shore() if kind != Wildlife.BUTTERFLY else Vector2.ZERO, 60.0)
		assert_eq(a, _all(kind, _shore() if kind != Wildlife.BUTTERFLY else Vector2.ZERO, 60.0), kind)
		for c: Dictionary in a.slice(0, 3):
			assert_eq(Wildlife.where(c, 321.0), Wildlife.where(c, 321.0))
	assert_true(_all(Wildlife.BUTTERFLY, Vector2.ZERO, 60.0) != _all(Wildlife.BUTTERFLY, Vector2.ZERO, 60.0, 777))


func test_who_is_about_at_each_hour() -> void:
	for e: Array in [[Wildlife.BUTTERFLY, 1.0, 0.0, 0.0], [Wildlife.CRAB, 1.0, 1.0, 0.0], [Wildlife.BIRD, 1.0, 0.0, 0.0], [Wildlife.FISH, 1.0, 1.0, 1.0]]:
		assert_eq([Wildlife.out_at(e[0], 12.0), Wildlife.out_at(e[0], 19.9), Wildlife.out_at(e[0], 1.0)], [e[1], e[2], e[3]], e[0])
	assert_near(Wildlife.out_at(Wildlife.BIRD, 6.0), 0.5, 0.01, "coming out")


func test_older_worlds_have_wildlife_too_without_the_sea() -> void:
	for v: int in [3, 4, 5]:
		TerrainGenerator.use_version(v)
		assert_true(_all(Wildlife.CRAB, Vector2.ZERO, 60.0).is_empty())
		assert_true(_all(Wildlife.BIRD, Vector2.ZERO, 200.0).size() > 0, "v%d has birds" % v)
	TerrainGenerator.use_version(6)


func _view(c: Dictionary) -> WildlifeView:
	var v := WildlifeView.new()
	v.setup(SEED)
	host.add_child(v)
	v.set_process(false)
	c.merge(WildlifeView._state())
	v._cells[c.kind][Vector2i.ZERO] = [c]
	return v


func _creature(kind: String) -> Dictionary:
	return {"kind": kind, "home": Vector3(0.5, 10, 0.5), "phase": 0.2, "size": 1.0, "tint": Color.RED, "roam": 0.5,
		"a": Vector3(0.5, 10, 0.5), "b": Vector3(40.5, 10, 0.5), "lag": 0.0}


func test_each_scatters_from_a_player_and_comes_back() -> void:
	for kind in Wildlife.KINDS:
		var c := _creature(kind)
		c.phase = 0.05
		var v := _view(c)
		var rest: Vector3 = Wildlife.where(c, 0.0).at
		var them := rest + Vector3(1.0, 0.0, 0.3)
		for i in 90:
			v.draw(Vector3(0, 10, 0), [them], 0.0, 12.0, 1.0 / 30.0)
		assert_eq(v.showing()[kind], 1, kind)
		assert_true((c.off as Vector3).length() > 0.8 or float(c.up) > 0.9, "%s is off (%s, %s)" % [kind, c.off, c.up])
		if kind != Wildlife.BIRD:
			assert_true((c.off as Vector3).x < 0.0, "%s goes away from them" % kind)
		assert_true((c.off as Vector3).length() <= float(WildlifeView.FURTHEST[kind]) + 0.5, "not for ever")
		for i in 30 * 30:
			v.draw(Vector3(0, 10, 0), [Vector3(50, 10, 50)], 0.0, 12.0, 1.0 / 30.0)
		assert_near((c.off as Vector3).length(), 0.0, 0.01, "%s comes back" % kind)
		assert_near(c.up, 0.0, 0.01)
		v.free()


func test_a_fish_never_leaves_the_water() -> void:
	var c := _creature(Wildlife.FISH)
	var v := _view(c)
	v.block_at = func(b: Vector3i) -> int: return TerrainGenerator.WATER if absi(b.x) <= 1 and absi(b.z) <= 1 else TerrainGenerator.SAND
	for i in 200:
		v.draw(Vector3(0, 10, 0), [Vector3(1.0, 10, 0.5)], 0.0, 12.0, 1.0 / 30.0)
		var at: Vector3 = (Wildlife.where(c, 0.0).at as Vector3) + c.off
		assert_true(absi(floori(at.x)) <= 1 and absi(floori(at.z)) <= 1, "at %s" % at)
	v.free()


func test_a_picked_flower_or_drained_pond_loses_its_wildlife() -> void:
	for kind: String in [Wildlife.BUTTERFLY, Wildlife.FISH, Wildlife.CRAB]:
		var c := _creature(kind)
		var v := _view(c)
		v.block_at = func(_b: Vector3i) -> int: return TerrainGenerator.AIR
		v.draw(Vector3(0, 10, 0), [], 10.0, 12.0, 0.1)
		assert_eq(v.showing()[kind], 0, kind)
		v.free()
	var b := _creature(Wildlife.BIRD)  # its tree was felled: it stays on the wing
	b.phase = 0.05
	var v := _view(b)
	v.block_at = func(_b: Vector3i) -> int: return TerrainGenerator.AIR
	for i in 60:
		v.draw(Vector3(0, 10, 0), [], 10.0, 12.0, 0.1)
	assert_eq([v.showing()[Wildlife.BIRD], float(b.up) > 0.9], [1, true])
	v.free()


func test_nothing_out_at_night_but_fish_and_fewer_at_low() -> void:
	var low := GraphicsQuality.preset(GraphicsQuality.LOW)
	var v := WildlifeView.new()
	v.setup(SEED)
	GraphicsQuality.apply(GraphicsQuality.LOW, {"wildlife": v})
	assert_eq(v.amount, float(low.wildlife))
	TerrainGenerator.use_version(6)
	var counts := {}
	for amount: float in [1.0, 0.5]:
		v.amount = amount
		v.look_around(Vector3(-30, 32, 40))
		v.finish()
		v.draw(Vector3(-30, 32, 40), [], NOON, 12.0, 0.1)
		counts[amount] = v.showing()[Wildlife.BUTTERFLY]
		v.draw(Vector3(-30, 32, 40), [], 50.0, 1.0, 0.1)
		assert_eq([v.showing()[Wildlife.BUTTERFLY], v.showing()[Wildlife.BIRD]], [0, 0])
	assert_true(counts[0.5] < counts[1.0] and counts[0.5] > 0, str(counts))
	for m: String in Wildlife.KINDS:
		assert_true(WildlifeView.mesh_for(m).get_aabb().size.length() < 0.8, m)
	v.free()
