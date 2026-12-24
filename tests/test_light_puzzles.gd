extends "res://tests/base_test.gd"
## S7-11: the different light puzzles of the old city squares, prisms, and squares solved before there were any.

const DOWN := Vector3i(0, 0, 1)


func _none(_c: Vector3i) -> bool:
	return false


func _cells(list: Array) -> Array:
	return list.map(func(c: Array) -> Vector3i: return Vector3i(int(c[0]), 1, int(c[1])))


func test_every_puzzle_can_be_solved_and_nothing_is_in_the_way() -> void:
	var s := StructurePlacer.structure(Ruins.HEART)
	var beam: Vector3i = s.markers_of("beam")[0].pos
	var all := PuzzleSync.layouts("city")
	assert_true(all.size() >= 5)
	var others: Array = s.markers.filter(func(m: Dictionary) -> bool: return m.type in ["chest", "note"]).map(func(m: Dictionary) -> Vector3i: return m.pos)
	var pillars: Array = (s.markers_of("repair")[0].columns as Array).map(func(c: Array) -> Vector3i: return Vector3i(int(c[0]), 1, int(c[1])))
	var way_down: Array = s.markers_of("repair")[0].stairs
	var stairs := Rect2i(int(way_down[0]), int(way_down[1]), int(way_down[2]), int(way_down[3]))
	var most := 0
	for i in all.size():
		var plan: Dictionary = all[i]
		var mirrors := _cells(plan.mirrors)
		var things := mirrors + _cells(plan.prisms) + _cells(plan.stones)
		var steps := LightBeam.solution(beam, DOWN, mirrors, _cells(plan.prisms), _cells(plan.stones))
		assert_eq(steps.size(), mirrors.size(), "puzzle %d can be solved" % i)
		if steps.is_empty():
			continue
		var now := {}
		var first := {}
		var turns := 0
		for m in mirrors.size():
			now[mirrors[m]] = steps[m]
			first[mirrors[m]] = int(plan.mirrors[m][2])
			turns += posmod(int(steps[m]) - int(plan.mirrors[m][2]), 4)
		most = maxi(most, turns)
		assert_false(LightBeam.shine(beam, DOWN, first, _cells(plan.prisms), _cells(plan.stones), _none).hit, "puzzle %d is not solved yet" % i)
		var light := LightBeam.shine(beam, DOWN, now, _cells(plan.prisms), _cells(plan.stones), _none)
		var touched := {}
		for line: Array in light.lines:
			var way: Vector3i = (line[1] - line[0]).sign()
			var at: Vector3i = line[0]
			while true:
				touched[at] = true
				if at == line[1]:
					break
				at += way
		for cell: Vector3i in touched:
			if Rect2i(0, 0, s.size.x, s.size.z).has_point(Vector2i(cell.x, cell.z)):
				assert_true(s.block_at(cell) in [-1, TerrainGenerator.AIR], "puzzle %d: %s is free" % [i, cell])
				assert_false(cell in pillars, "puzzle %d: no column goes there" % i)
		for m in mirrors:
			assert_true(touched.has(m), "puzzle %d needs every mirror" % i)
		var seen := {}
		for c: Vector3i in things:
			assert_false(seen.has(c) or c in others or c in pillars, "puzzle %d: %s is free to stand on" % [i, c])
			assert_false(stairs.has_point(Vector2i(c.x, c.z)), "puzzle %d: %s is not over the stairs to the catacombs" % [i, c])
			assert_true(s.block_at(c + Vector3i.DOWN) > 0, "puzzle %d: %s is paved" % [i, c])
			seen[c] = true
	assert_true(most >= 4)


func test_a_prism_shares_light_with_both_sides() -> void:
	var at := Vector3i(0, 0, 4)
	var both: Array = [Vector3i(3, 0, 4), Vector3i(-3, 0, 4)]
	var light := LightBeam.shine(Vector3i.ZERO, DOWN, {}, [at], both, _none)
	assert_true(light.hit)
	assert_eq([light.lit.size(), light.lines.size()], [2, 3])
	light = LightBeam.shine(Vector3i.ZERO, DOWN, {}, [at], both + [Vector3i(0, 0, 9)], _none)
	assert_false(light.hit, "none goes straight on")
	light = LightBeam.shine(Vector3i.ZERO, DOWN, {}, [at], both, func(c: Vector3i) -> bool: return c == Vector3i(1, 0, 4))
	assert_eq([light.hit, light.lit], [false, [Vector3i(-3, 0, 4)] as Array[Vector3i]])
	# Light sent round and round between prisms and mirrors comes to an end.
	var ring := {Vector3i(3, 0, 4): 1, Vector3i(3, 0, 8): 3, Vector3i(0, 0, 8): 1, Vector3i(-3, 0, 4): 3, Vector3i(-3, 0, 8): 1}
	assert_false(LightBeam.shine(Vector3i.ZERO, DOWN, ring, [at], [Vector3i(50, 0, 50)], _none).hit)
	assert_false(LightBeam.shine(Vector3i.ZERO, DOWN, {}, [], [], _none).hit, "nothing to light is not solved")


func test_squares_differ_and_old_ones_stay_solved() -> void:
	var kinds := {}
	for i in 60:
		kinds[PuzzleSync.layout_for("h%d_3/heart/light" % i, "city")] = true
	assert_eq(kinds.size(), PuzzleSync.layouts("city").size(), "each is found somewhere")
	assert_eq(PuzzleSync.layout_for("h1_1/heart/light", "nowhere"), {})
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var s := PuzzleSync.new()
	host.add_child(s)
	for h: Dictionary in Ruins.hearts_near(12345, Vector2.ZERO, 1500.0):
		var p := Ruins.heart_placement(12345, h)
		var key := "%s/light" % p.id
		s.load_saved({key: {"steps": [1, 1, 1], "solved": true}})  # as version 58 saved it
		s.add_placement(p)
		assert_true(s.is_solved(key) and s.light_of(key).hit, key)
		assert_eq((s.state_of(key).steps as Array).size(), (s.puzzles[key].mirrors as Array).size())
		assert_eq((s._views[key].marks as Array).size(), (s.puzzles[key].stones as Array).size())
	assert_true(s.puzzles.size() >= 2)
	s.free()
