extends "res://tests/base_test.gd"
## S25-1: Hoarfell: where the mountain stands and how it is made, the grappling hook, the cold, and what older worlds make of it.

const SEED := 12345
const ID_A := "0123456789abcdef0123456789abcdef"


func _with(v: int, what: Callable) -> void:
	var before := TerrainGenerator.version
	TerrainGenerator.use_version(v)
	what.call()
	TerrainGenerator.version = before


func test_the_mountain_stands_in_the_open_sea_and_changes_nothing_else() -> void:
	_with(17, func() -> void:
		for s: int in [SEED, 7, 99, 424242, 2, 10]:
			var c := Hoarfell.center(s)
			assert_true(Hoarfell._open(s, c) > 30.0, "open sea all round, seed %d" % s)
			assert_true(c.distance_to(Bellhaven.center(s)) > Hoarfell.REACH + 125.0, "clear of Bellhaven")
			assert_true(c.distance_to(Lightspire.center(s)) > Hoarfell.REACH + Lightspire.RADIUS - 1.0, "and of Lightspire"))
	var c := Hoarfell.middle(SEED)
	var heights := []
	for v: int in [16, 17]:
		_with(v, func() -> void:
			for k in 60:
				var a := TAU * k / 60.0
				var p := c + Vector2i((Vector2.from_angle(a) * (Hoarfell.REACH + 3.0)).round())
				heights.append(TerrainGenerator.height_at(SEED, p.x, p.y)))
	assert_eq(heights.slice(0, 60), heights.slice(60), "just outside it all is as before")
	_with(16, func() -> void: assert_false(Hoarfell.on(SEED, c.x, c.y) or Hoarfell.near(SEED, Vector3(c.x, 0, c.y)), "older worlds have open sea there"))


func test_every_step_has_a_camp_and_a_cliff_with_rings() -> void:
	_with(17, func() -> void:
		for s: int in [SEED, 7]:
			for i in Hoarfell.STEPS:
				var at := Hoarfell.camp_spot(s, i)
				var cell := Vector3i(at.floor())
				assert_false(TerrainGenerator.block_at(s, cell.x, cell.y, cell.z) != 0 or TerrainGenerator.block_at(s, cell.x, cell.y + 1, cell.z) != 0, "room to stand, camp %d" % i)
				assert_true(BuildingController.is_solid(TerrainGenerator.block_at(s, cell.x, cell.y - 1, cell.z)), "on something, camp %d" % i)
				var f: Vector3i = Hoarfell.fires(s)[i]
				assert_eq(TerrainGenerator.block_at(s, f.x, f.y, f.z), BlockLibrary.HEARTH)
			var c := Hoarfell.middle(s)
			var rings := [0, 0, 0, 0]
			for x in range(-60, 61):
				for z in range(-60, 61):
					var a := Hoarfell.at(s, c.x + x, c.y + z)
					if int(a.step) < 1 or not a.window:
						continue
					for y in range(Hoarfell.LEVELS[a.step - 1], Hoarfell.LEVELS[a.step]):
						if TerrainGenerator.block_at(s, c.x + x, y, c.y + z) == TerrainGenerator.ICE_RING and TerrainGenerator.block_at(s, c.x + x, y, c.y + z) != 0:
							rings[a.step] += 1
			assert_true(rings[2] >= 3 and rings[3] >= 3, "rings in the upper cliffs: %s" % str(rings)))


func test_crevasses_are_deep_soft_and_can_be_left_on_foot() -> void:
	_with(17, func() -> void:
		var c := Hoarfell.middle(SEED)
		for step: int in [1, 2]:
			for a: float in Hoarfell.CRACKS[step]:
				var way := Vector2.from_angle(a + Hoarfell._front(SEED))
				var lowest := 999
				var soft := false
				var last := -1
				var steep := 0
				# From its inner end out to the open: along the lowest ground.
				for far in range(int(Hoarfell.EDGES[step + 1]) + 5, int(Hoarfell.EDGES[step]) + 3):
					var least := 999
					for side in range(-6, 7):
						var p := c + Vector2i((way * far + way.orthogonal() * side).round())
						var h := TerrainGenerator.height_at(SEED, p.x, p.y)
						if h < least:
							least = h
							soft = soft or TerrainGenerator.block_at(SEED, p.x, h, p.y) == TerrainGenerator.SOFT_SNOW
					if last >= 0 and least > last + 1:
						steep += 1
					last = least
					lowest = mini(lowest, least)
				assert_true(lowest <= Hoarfell.LEVELS[step] - Hoarfell.DEPTHS[step] + 2, "deep")
				assert_true(soft, "with snow at the bottom")
				assert_eq(steep, 0, "a way out on foot, step %d, %f" % [step, a]))


func test_the_whole_mountain_can_be_climbed_with_the_hook() -> void:
	_with(17, func() -> void:
		for s: int in [SEED, 7]:
			var look := func(cell: Vector3i) -> int: return TerrainGenerator.block_at(s, cell.x, cell.y, cell.z)
			for step in range(1, Hoarfell.STEPS):
				var c := Hoarfell.center(s)
				var a := Hoarfell.WINDOWS[step] + Hoarfell._front(s)
				var way := Vector2.from_angle(a)
				var done := false
				for back: float in [6.0, 8.0, 10.0]:
					var from := c + way * (Hoarfell.EDGES[step] + back)
					var eye := Vector3(from.x, TerrainGenerator.height_at(s, floori(from.x), floori(from.y)) + 2.6, from.y)
					# Up from hold to hold: always the highest that can be hit.
					for throws in 6:
						var best := {}
						for up in range(1, 60):
							for turn: float in [0.0, 0.08, -0.08, 0.16, -0.16]:
								var to := Vector3(-way.x, 0, -way.y).rotated(Vector3.UP, turn) * 6.0 + Vector3(0, up * 0.4, 0)
								var hit := Grapple.aim(look, eye, to)
								if not hit.is_empty() and hit.holds and (best.is_empty() or hit.point.y > best.point.y):
									best = hit
						if best.is_empty():
							break
						var hands: Vector3 = best.point + best.normal * 0.6
						var onto: Variant = Grapple.ledge(look, best, hands)
						if onto != null and onto.y > Hoarfell.LEVELS[step] - 2.5:
							done = true
							break
						eye = hands + best.normal * 0.4 + Vector3(0, -0.4, 0)
						if onto != null:
							eye = onto + Vector3(way.x, 1.6, way.y) * Vector3(0.6, 1, 0.6)
					if done:
						break
				assert_true(done, "up onto step %d, seed %d" % [step, s]))


func test_the_hook_bites_or_slips() -> void:
	var blocks := {Vector3i(0, 5, -8): TerrainGenerator.BLUE_ICE, Vector3i(4, 5, -8): TerrainGenerator.GLASS_ICE, Vector3i(8, 6, -8): TerrainGenerator.ICE_RING, Vector3i(8, 5, -8): TerrainGenerator.GLASS_ICE}
	var look := func(c: Vector3i) -> int: return blocks.get(c, 0)
	var hit := Grapple.aim(look, Vector3(0.5, 5.5, 0.5), Vector3.FORWARD)
	assert_eq([hit.cell, hit.normal, hit.holds], [Vector3i(0, 5, -8), Vector3(0, 0, 1), true])
	assert_near(hit.point.z, -7.0, 0.01)
	assert_false(Grapple.aim(look, Vector3(4.5, 5.5, 0.5), Vector3.FORWARD).holds, "not into glass ice")
	hit = Grapple.aim(look, Vector3(8.5, 5.8, 0.5), Vector3.FORWARD)
	assert_eq([hit.cell, hit.holds], [Vector3i(8, 6, -8), true], "a ring beside it catches the hook")
	assert_eq(Grapple.aim(look, Vector3(0.5, 5.5, 40.0), Vector3.FORWARD), {}, "too far")
	assert_eq(Grapple.aim(look, Vector3(0.5, 5.5, 0.5), Vector3.ZERO), {})
	assert_false(Grapple.holds(TerrainGenerator.WATER) or Grapple.holds(TerrainGenerator.TALL_GRASS) or Grapple.holds(0))
	assert_eq(Grapple.ledge(look, Grapple.aim(look, Vector3(0.5, 5.5, 0.5), Vector3.FORWARD), Vector3(0.5, 5.2, -6.2)), Vector3(0.5, 6.02, -7.5))
	assert_eq(Grapple.ledge(look, Grapple.aim(look, Vector3(0.5, 5.5, 0.5), Vector3.FORWARD), Vector3(0.5, 0.0, -6.2)), null, "not from far below")


func test_a_swing_stays_on_its_rope_and_never_runs_wild() -> void:
	var tip := Vector3(0, 20, 0)
	var at := Vector3(8, 14, 0)
	var speed := Vector3.ZERO
	var rope := at.distance_to(tip)
	for i in 1200:
		speed.y -= 9.8 / 60.0
		var now := Grapple.swing(at, speed, tip, rope, Vector3(sin(i * 0.05), 0, 0), 0.0, 1.0 / 60.0)
		speed = now[0]
		at += speed / 60.0
		assert_eq(now[1], rope)
		if at.distance_to(tip) > rope + 0.3 or speed.length() > Grapple.FASTEST + 0.01:
			assert_true(false, "off the rope at step %d: %s %s" % [i, str(at), str(speed)])
			return
	for i in 240:
		speed.y -= 9.8 / 60.0
		var now := Grapple.swing(at, speed, tip, rope, Vector3.ZERO, 1.0, 1.0 / 60.0)
		speed = now[0]
		rope = now[1]
		at += speed / 60.0
	assert_true(at.distance_to(tip) < 1.6, "pulled right up: %s" % str(at))


func test_warmth_runs_out_and_comes_back() -> void:
	assert_near(Cold.after(1.0, "out", Cold.SECONDS / 2.0), 0.5, 0.001)
	assert_near(Cold.after(1.0, "out", Cold.SECONDS / 2.0, Cold.COAT_TIMES), 0.875, 0.001)
	assert_eq(Cold.after(0.2, "out", 999.0), 0.0)
	assert_eq(Cold.after(0.0, "fire", Cold.REFILL), 1.0)
	assert_true(Cold.after(1.0, "wet", 10.0) < Cold.after(1.0, "out", 10.0))
	assert_eq([Cold.flames(1.0), Cold.flames(0.01), Cold.flames(0.0)], [Cold.FLAMES, 1, 0])


func _watch(level := Difficulty.NORMAL) -> Array:
	var reg := ItemRegistry.load_file()
	var b := BuildingController.new()
	b.setup(SEED, reg, Inventory.new(reg))
	host.add_child(b)
	var health := HealthSync.new()
	health.setup(1)
	health.level = level
	health.peaceful = level == Difficulty.PEACEFUL
	health.transport = func(_p: int, _m: StringName, _a: Array) -> void: pass
	host.add_child(health)
	var body := Node3D.new()
	host.add_child(body)
	var w := ColdWatch.new()
	w.bodies = func() -> Dictionary: return {1: body}
	w.id_for = func(_peer: int) -> String: return ID_A
	w.setup(b, health, SEED, 1)
	host.add_child(w)
	return [w, health, body, b]


func test_the_cold_costs_hearts_until_there_is_a_fire() -> void:
	_with(17, func() -> void:
		var all := _watch()
		var w: ColdWatch = all[0]
		var health: HealthSync = all[1]
		var body: Node3D = all[2]
		var far := Hoarfell.center(SEED) + Vector2.from_angle(1.0) * 66.0
		body.global_position = Vector3(far.x, 30.0, far.y)
		assert_eq(w.where(body.global_position), "out")
		w.check(Cold.SECONDS - 1.0)
		assert_eq(health.hearts[1], Hearts.MAX, "not yet")
		w.check(2.0)
		w.check(Cold.HURT_SECONDS)
		assert_eq(health.hearts[1], Hearts.MAX - 1)
		all[3].world_edit(Vector3i(floori(far.x) + 2, 30, floori(far.y)), BlockLibrary.HEARTH)
		assert_eq(w.where(body.global_position), "fire", "a hearth that somebody put up")
		w.check(Cold.REFILL)
		assert_eq(w.mine(), 1.0)
		all[3].world_edit(Vector3i(floori(far.x) + 2, 30, floori(far.y)), 0)
		assert_eq(w.where(body.global_position), "out")
		body.global_position = Vector3(0, 30, 0)
		assert_eq(w.where(body.global_position), "", "nowhere else"))


func test_whoever_faints_wakes_at_their_last_fire() -> void:
	_with(17, func() -> void:
		var all := _watch()
		var w: ColdWatch = all[0]
		var body: Node3D = all[2]
		assert_eq(w.camp_for(1, Hoarfell.camp_spot(SEED, 3)), Hoarfell.camp_spot(SEED, 0), "the first, before any")
		body.global_position = Hoarfell.camp_spot(SEED, 2)
		w.check(0.3)
		assert_eq(w.camp_for(1, Hoarfell.camp_spot(SEED, 3)), Hoarfell.camp_spot(SEED, 2))
		assert_eq(w.camp_for(1, Vector3(0, 30, 0)), null, "at home they wake at home")
		var again: ColdWatch = _watch()[0]
		again.load_saved(JSON.parse_string(JSON.stringify(w.to_save())))
		assert_eq(again.camps, {ID_A: 2})
		for bad: Variant in [null, [], {"camps": 3}, {"camps": {"x": 1, ID_A: 9}}, {"camps": {ID_A: "2"}}]:
			again.load_saved(bad)
			assert_eq(again.camps, {}))


func test_nobody_is_cold_in_a_peaceful_world() -> void:
	_with(17, func() -> void:
		var all := _watch(Difficulty.PEACEFUL)
		var far := Hoarfell.center(SEED) + Vector2.from_angle(1.0) * 66.0
		all[2].global_position = Vector3(far.x, 30.0, far.y)
		all[0].check(9999.0)
		assert_eq(all[0].mine(), 1.0))


func test_older_worlds_get_the_mountain_unless_somebody_built_there() -> void:
	var before := TerrainGenerator.version
	TerrainGenerator.use_version(17)
	var c := Hoarfell.middle(SEED)
	for built: bool in [false, true]:
		var log := WorldEditLog.new(SEED)
		log.terrain_getter = func(pos: Vector3i) -> int: return 0
		assert_true(log.request_edit(1, Vector3i(c.x + 20, 23, c.y) if built else Vector3i(3, 40, 3), TerrainGenerator.STONE).ok)
		var env := WorldSave.build_envelope(log)
		env["terrain_version"] = 16
		env["boats"] = [{"pos": [c.x + 5.0, 22.6, c.y + 5.0]}]
		var save := {"envelope": env, "log": log}
		assert_true(WorldSave.use_terrain_of(save))
		assert_eq(TerrainGenerator.version, 16 if built else TerrainGenerator.VERSION)
		var at: Array = env.boats[0].pos
		assert_eq(Vector2(at[0], at[2]).distance_to(Vector2(c)) >= Hoarfell.REACH, not built, "a boat is moved out of its way")
	TerrainGenerator.version = before


func test_the_winds_lead_to_the_fire_and_back_to_the_raft() -> void:
	_with(17, func() -> void:
		var l := Hoarfell.lanes(SEED)
		var ends: Vector3 = l[0].points[l[0].points.size() - 1]
		assert_true(ends.distance_to(Hoarfell.camp_spot(SEED, 0)) < Cold.FIRE, "to the first fire")
		assert_true((l[1].points[l[1].points.size() - 1] as Vector3).distance_to(Bellhaven.bell_up(SEED)) < 5.0, "and back")
		assert_false(StormWinds._begins(l[1], ends), "not straight off again")
		for other: Dictionary in Bellhaven.lanes(SEED):
			assert_true((other.points[0] as Vector3).distance_to(l[0].points[0]) > StormWinds.TAKES * 2.0, "apart from the others")
			assert_false(StormWinds._begins(l[0], other.points[other.points.size() - 1])))


func test_a_player_hangs_climbs_and_slides() -> void:
	var p: PlayerController = load("res://scenes/player/player.tscn").instantiate()
	host.add_child(p)
	var blocks := {}
	for y in range(0, 7):
		blocks[Vector3i(0, y, -6)] = TerrainGenerator.STONE
	p.block_at = func(c: Vector3i) -> int: return blocks.get(c, 0)
	p.global_position = Vector3(0.5, 3.0, 0.5)
	p.waiting_for_ground = false
	var said := []
	p.hook_told.connect(func(what: String) -> void: said.append(what))
	p.head.look_at(Vector3(0.5, 6.5, -5.0))
	p.throw_hook()
	assert_true(p.hook != Vector3.ZERO, "it flies")
	for i in 30:
		p._on_the_rope(1.0 / 60.0, true)
	assert_eq(said, ["holds"])
	assert_true(p.is_hanging())
	Input.action_press("jump")
	for i in 150:
		if p.hook == Vector3.ZERO:
			break
		p._on_the_rope(1.0 / 60.0, false)
	Input.action_release("jump")
	assert_eq([p.hook, p.global_position], [Vector3.ZERO, Vector3(0.5, 7.02, -5.5)], "up and over the edge")
	p.head.look_at(p.head.global_position + Vector3(0, 0.1, 5.0))
	p.throw_hook()
	assert_eq(said.back(), "far")
	p.respawn(Vector3(0, 50, 0))
	assert_eq(p.hook, Vector3.ZERO)
