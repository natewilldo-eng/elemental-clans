extends "res://tests/base_test.gd"
## S24-1: Bellhaven, the city under the sea: where it lies, its dome, its air, and the way down.

const SEED := 12345


class Bell extends DivingBell:
	func _stands(_p: PlayerController) -> bool:
		return true


func test_it_lies_in_wide_open_sea_in_every_world() -> void:
	for s: int in [SEED, 7, 99, 424242]:
		var c := Bellhaven.middle(s)
		assert_eq(TerrainGenerator.height_at(s, c.x, c.y), Bellhaven.FLOOR, "seed %d: the city's ground" % s)
		assert_true(Vector2(c).distance_to(Lightspire.center(s)) > Lightspire.RADIUS + Bellhaven.DOME, "seed %d: clear of Lightspire" % s)
		for k in 12:
			var p := Vector2(c) + Vector2.from_angle(TAU * k / 12.0) * (Bellhaven.DOME + 4.0)
			assert_true(TerrainGenerator.height_at(s, int(p.x), int(p.y)) < TerrainGenerator.SEA_LEVEL - 20, "seed %d: deep all round" % s)


func test_the_dome_is_closed_but_for_its_gates() -> void:
	var c := Bellhaven.middle(SEED)
	var open := 0
	var cols := {}
	for x in range(-35, 36):
		for z in range(-35, 36):
			cols[Vector2i(x, z)] = TerrainGenerator.column_at(SEED, c.x + x, c.y + z)
	for x in range(-34, 35):
		for z in range(-34, 35):
			var col: Dictionary = cols[Vector2i(x, z)]
			for y in range(Bellhaven.FLOOR + 1, Bellhaven.FLOOR + 28):
				var cell := Vector3i(c.x + x, y, c.y + z)
				var b := TerrainGenerator.block_in_column(col, cell.x, y, cell.z)
				if b == TerrainGenerator.WATER:
					continue
				if b == TerrainGenerator.AIR:  # no air may touch the sea but in the gates
					for d: Vector3i in [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.BACK, Vector3i.FORWARD, Vector3i.UP]:
						if TerrainGenerator.block_in_column(cols[Vector2i(x + d.x, z + d.z)], cell.x + d.x, y + d.y, cell.z + d.z) == TerrainGenerator.WATER:
							open += 1
							assert_true(mini(absi(x), absi(z)) <= Bellhaven.STREET and y <= Bellhaven.FLOOR + Bellhaven.GATE_HIGH, "a hole in the dome at %d %d %d" % [x, y, z])
							assert_true(Bellhaven.keeps_dry(SEED, cell), "the sea does not come in there")
	assert_true(open >= 4 * 3 * Bellhaven.GATE_HIGH, "four open gates (%d)" % open)


func test_nobody_breaks_the_old_glass() -> void:
	var c := Bellhaven.middle(SEED)
	var top := Vector3i(c.x + 8, Bellhaven.FLOOR + 1, c.y)
	while TerrainGenerator.block_at(SEED, top.x, top.y, top.z) in [TerrainGenerator.AIR, TerrainGenerator.PEARL_BRICKS, TerrainGenerator.PEARL_LAMP] and top.y < 0:
		top.y += 1
	assert_true(Bellhaven.is_shell(SEED, top, TerrainGenerator.TIDE_GLASS), "the shell")
	assert_false(Bellhaven.is_shell(SEED, Vector3i(c.x + 8, Bellhaven.FLOOR + 3, c.y), TerrainGenerator.TIDE_GLASS), "glass that somebody put up inside")


func test_air_down_there() -> void:
	var c := Bellhaven.center(SEED)
	assert_true(Bellhaven.has_air(SEED, Vector3(c.x + 5, Bellhaven.FLOOR + 3, c.y)), "in the city")
	assert_false(Bellhaven.has_air(SEED, Vector3(c.x + 45, Bellhaven.FLOOR + 3, c.y + 9)), "out in the sea")
	assert_true(Bellhaven.has_air(SEED, (Bellhaven.bell_down(SEED) + Bellhaven.bell_up(SEED)) * 0.5), "along the chain of the bell")
	assert_true(Bellhaven.bubbles(SEED).size() >= 8, "enough streams of bubbles")
	for b: Vector3 in Bellhaven.bubbles(SEED):
		assert_true(Bellhaven.has_air(SEED, b + Vector3(0, 3, 0)), "in the bubbles")
	assert_near(Breath.after(1.0, true, Breath.SECONDS * 0.5, Breath.HELMET_TIMES), 1.0 - 0.5 / Breath.HELMET_TIMES, 0.001, "a breath in a helmet")


func test_the_breath_watch_knows_about_air_and_helmets() -> void:
	var w := BreathWatch.new()
	var bodies := {}
	for i: int in [2, 3, 4]:
		var b := Node3D.new()
		host.add_child(b)
		b.global_position = Vector3(i * 10, 0, 0)
		bodies[i] = b
	w.bodies = func() -> Dictionary: return bodies
	var health := HealthSync.new()
	host.add_child(health)
	w.setup(health, func(_c: Vector3i) -> int: return TerrainGenerator.WATER, 1)
	w.air_at = func(head: Vector3) -> bool: return head.x < 25.0
	w.has_helmet = func(peer: int) -> bool: return peer == 4
	host.add_child(w)
	w.set_process(false)
	for i in 20:
		w.check(0.5)
	assert_near(float(w.left.get(2, 1.0)), 1.0, 0.001, "where there is air")
	var plain := 1.0 - float(w.left.get(3, 1.0))
	assert_true(plain > 0.2, "the others hold their breath")
	assert_near(1.0 - float(w.left.get(4, 1.0)), plain / Breath.HELMET_TIMES, 0.01, "longer in a helmet")
	w.free()
	health.free()
	for b: Node3D in bodies.values():
		b.free()


func test_the_bell_goes_down_and_up() -> void:
	var p: PlayerController = load("res://scenes/player/player.tscn").instantiate()
	host.add_child(p)
	var bell := Bell.new()
	host.add_child(bell)
	bell.setup(SEED)
	bell.set_physics_process(false)
	for way: Array in [[Bellhaven.bell_up(SEED), Bellhaven.bell_down(SEED)], [Bellhaven.bell_down(SEED), Bellhaven.bell_up(SEED)]]:
		p.global_position = way[0] + Vector3(3, 0, 0)
		bell.step(p, 0.1)
		p.global_position = way[0]
		bell.step(p, 0.1)
		assert_true(p.riding, "it takes who steps under it")
		var seconds := 0.0
		while p.riding and seconds < 40.0:
			bell.step(p, 0.1)
			seconds += 0.1
		assert_true(p.global_position.distance_to(way[1]) < 0.2, "at the other end")
		assert_true(seconds > 4.0 and seconds < 20.0, "in a fair time (%.1f s)" % seconds)
		for i in 10:
			bell.step(p, 0.1)
		assert_false(p.riding, "and does not take them straight back")
	p.free()
	bell.free()


func test_a_player_has_room_at_each_end_of_the_bell() -> void:
	for at: Vector3 in [Bellhaven.bell_up(SEED), Bellhaven.bell_down(SEED), Bellhaven.square_spot(SEED), Bellhaven.raft_spot(SEED)]:
		var cell := Vector3i(at.floor())
		for h in 2:
			assert_eq(TerrainGenerator.block_at(SEED, cell.x, cell.y + h, cell.z), TerrainGenerator.AIR, "room at %s" % cell)
		assert_true(TerrainGenerator.block_at(SEED, cell.x, cell.y - 1, cell.z) != TerrainGenerator.AIR, "a floor at %s" % cell)


func test_the_winds_to_the_raft() -> void:
	var lanes := Bellhaven.lanes(SEED)
	assert_eq(lanes.size(), 2, "there and back")
	assert_true((lanes[0].points as Array)[-1].distance_to(Bellhaven.raft_spot(SEED)) < 9.0, "down to the raft")
	var points: Array = lanes[0].points
	assert_true(Bellhaven.in_wind(SEED, points[points.size() / 2]), "in the wind: pets wait")
	assert_false(Bellhaven.in_wind(SEED, Bellhaven.raft_spot(SEED)), "on the raft they come")
	var winds := StormWinds.new()
	winds.world_seed = SEED
	StormIsles.calm_on = {}
	assert_true(winds.sea_lane(0).is_empty(), "not while the storm goes on")
	StormIsles.calm_on = {StormIsles.EYE: true}
	assert_false(winds.sea_lane(0).is_empty(), "once it is over")
	StormIsles.calm_on = {}
	winds.free()


func test_an_older_world_has_none() -> void:
	TerrainGenerator.use_version(15)
	assert_false(Bellhaven.exists(), "version 15")
	assert_false(Bellhaven.near(SEED, Vector3(Bellhaven.center(SEED).x, 0, Bellhaven.center(SEED).y)), "nothing near")
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	assert_true(Bellhaven.exists(), "version 16")


func _older(edit: Vector3i) -> Dictionary:
	TerrainGenerator.use_version(15)
	var log := WorldEditLog.new(SEED)
	log.terrain_getter = func(pos: Vector3i) -> int: return TerrainGenerator.block_at(SEED, pos.x, pos.y, pos.z)
	assert_true(log.request_edit(1, edit, BlockLibrary.PLANKS).ok)
	return {"envelope": JSON.parse_string(JSON.stringify(WorldSave.build_envelope(log))), "log": log}


func test_an_older_world_is_given_the_city_unless_somebody_built_there() -> void:
	var save := _older(Vector3i(10, 60, 10))
	assert_true(WorldSave.use_terrain_of(save))
	assert_eq([TerrainGenerator.version, int(save.envelope.terrain_version)], [TerrainGenerator.VERSION, TerrainGenerator.VERSION])
	var c := Bellhaven.middle(SEED)
	save = _older(Vector3i(c.x + 30, TerrainGenerator.SEA_LEVEL + 1, c.y))
	assert_true(WorldSave.use_terrain_of(save))
	assert_eq([TerrainGenerator.version, int(save.envelope.terrain_version)], [15, 15], "a house on the water there")
	assert_true(TerrainGenerator.height_at(SEED, c.x, c.y) > Bellhaven.FLOOR + 10, "the sea bed is as it was")
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
