extends "res://tests/base_test.gd"
## S28-2: the countries of Underhaven, its crevasses, hidden holes and ores, what its ground does, and the thread that leads back.

const SEED := 12345
const T := preload("res://scripts/systems/building/terrain_generator.gd")


func before_each() -> void:
	T.use_version(T.VERSION)
	DeepWays.close([])
	DeepWays.know(null)
	Sandhallow.know(null)
	DeepLands.keep(null)


func after_each() -> void:
	before_each()


func _lands(kind := "") -> Array:
	var out := []
	for x in range(-3, 4):
		for z in range(-3, 4):
			var l := DeepLands.in_square(SEED, Vector2i(x, z))
			if kind == "" or l.kind == kind:
				out.append(l)
	return out


func _building() -> BuildingController:
	var reg := ItemRegistry.load_file()
	var out := BuildingController.new()
	out.setup(SEED, reg, Inventory.new(reg))
	return out


func test_every_country_is_there_and_made_of_its_own() -> void:
	before_each()
	for one: Array in [["crystal", [T.RING_CRYSTAL, T.ROSE_CRYSTAL]], ["ember", [T.EMBER_FLOW, T.ASH, T.EMBER_ROCK]]]:
		var all := _lands(one[0])
		assert_true(all.size() >= 3, "%s: %d" % [one[0], all.size()])
		var seen := {}
		for l: Dictionary in all.slice(0, 3):
			for dx in range(-3, 3):
				for c: Array in Underhaven.columns(SEED, floori(l.middle.x / 16.0) * 16 + dx * 16, floori(l.middle.y / 16.0) * 16):
					seen[c[2]] = true
					for y: int in c[3]:
						seen[c[3][y]] = true
		for id: int in one[1]:
			assert_true(seen.has(id), "%s has %d" % [one[0], id])
	var wet := 0
	var dry := 0
	for l: Dictionary in _lands("sea").slice(0, 3):
		for x in range(-60, 61, 12):
			for z in range(-60, 61, 12):
				var h := Underhaven.lie(SEED, int(l.middle.x) + x, int(l.middle.y) + z)
				wet += 1 if h.x < Underhaven.LAKE else 0
				dry += 1 if h.x > Underhaven.LAKE else 0
				assert_true(h.y > Underhaven.LAKE + 20, "room over the sea")
	assert_true(wet > dry and dry > wet / 20, "a sea (%d) with islands (%d)" % [wet, dry])


func test_countries_end_within_their_squares_and_before_a_way_up() -> void:
	before_each()
	for l: Dictionary in _lands():
		var q := Regions.square_of(floori(l.middle.x), floori(l.middle.y))
		for i in range(0, 256, 5):
			for p: Vector2i in [Vector2i(q.x * 256 + i, q.y * 256), Vector2i(q.x * 256, q.y * 256 + i), Vector2i(q.x * 256 + 255, q.y * 256 + i)]:
				if DeepLands.weight(l, p.x, p.y) > 0.0:
					assert_true(false, "%s reaches %s" % [l.kind, p])
		if not l.way.is_empty():
			var c: Vector2i = l.way.center
			assert_eq(DeepLands.weight(l, c.x + 20, c.y), 0.0, "woods round a way")
			for o: Dictionary in l.cracks + l.holes:
				assert_true((o.at as Vector2).distance_to(Vector2(c)) >= 66.0)


func test_asked_for_one_block_or_made_in_one_go_it_is_the_same() -> void:
	before_each()
	var bad := 0
	for kind: String in ["crystal", "sea", "ember"]:
		var l: Dictionary = _lands(kind)[0]
		for at: Vector2 in [l.middle, l.holes[0].at, l.cracks[0].at]:
			for y: int in [-224, -208, -192, -176, -144]:
				var o := Vector3i(floori(at.x / 16.0) * 16, y, floori(at.y / 16.0) * 16)
				var b := VoxelBuffer.new()
				b.create(16, 16, 16)
				Underhaven.fill(b, SEED, o, {}, [])
				for i in range(0, 4096, 11):
					var c := Vector3i(i % 16, (i >> 4) % 16, i >> 8)
					if b.get_voxel(c.x, c.y, c.z, VoxelBuffer.CHANNEL_TYPE) != T.block_at(SEED, o.x + c.x, o.y + c.y, o.z + c.z):
						bad += 1
	assert_eq(bad, 0)


func test_a_hidden_hole_ends_in_water_and_has_a_way_out_on_foot() -> void:
	before_each()
	var looked := 0
	for l: Dictionary in _lands():
		for o: Dictionary in l.holes:
			var c := Vector2i(o.at)
			var h := Underhaven.hollow(SEED, c.x, c.y)
			if Underhaven.block_at(SEED, c.x, h.x, c.y) != T.CRACKED_CRUST or looked >= 12:
				continue
			looked += 1
			var bed := h.x - DeepLands.CHAMBER_DEEP
			for y in range(bed + 1, h.x):
				assert_eq(Underhaven.block_at(SEED, c.x, y, c.y), T.AIR, "nothing in the way, %s at %d" % [c, y])
			assert_eq([Underhaven.block_at(SEED, c.x, bed, c.y), Underhaven.block_at(SEED, c.x, bed - 2, c.y)], [T.WATER, T.WATER], "water to land in")
			# on foot from the chamber to the open: one step at a time
			var way := Vector2.RIGHT.rotated(float(DeepLands.holds(o, func(x: int, z: int) -> Vector2i: return Underhaven.lie(SEED, x, z))[1]))
			var feet := bed + 1
			var out := false
			for i in range(4, 26):
				var p := c + Vector2i((way * i).round())
				var found := false
				for up: int in [0, 1, -1]:
					var y := feet + up
					if Underhaven.block_at(SEED, p.x, y - 1, p.y) != T.AIR and BlockLibrary.walk_through(Underhaven.block_at(SEED, p.x, y, p.y)) and BlockLibrary.walk_through(Underhaven.block_at(SEED, p.x, y + 1, p.y)):
						feet = y
						found = true
						break
				if not found:
					var g := Underhaven.hollow(SEED, p.x, p.y)  # (out of the side of a slope, and down)
					out = g.x < feet and g.x > feet - 7 and g.y > feet + 2
					break
				if feet > Underhaven.hollow(SEED, p.x, p.y).x:
					out = true
					break
			assert_true(out, "out of %s on foot (got to %d of %d)" % [o.id, feet, h.x])
	assert_true(looked >= 6, "there are some: %d" % looked)


func test_a_crevasse_is_deep_in_the_middle_and_one_walks_out_at_its_ends() -> void:
	before_each()
	var deep := 0
	for l: Dictionary in _lands().slice(0, 20):
		for c: Dictionary in l.cracks:
			var way := Vector2.RIGHT.rotated(float(c.turn))
			deep = maxi(deep, DeepLands.drop(l, int(c.at.x), int(c.at.y)))
			var before := -1
			for i in range(0, 40):
				var best := 0
				for side in range(-3, 4):  # (it winds a little)
					var p: Vector2 = c.at + way * i + way.orthogonal() * side
					best = maxi(best, DeepLands.drop(l, roundi(p.x), roundi(p.y)))
				if before >= 0:
					assert_true(before - best <= 3, "no wall at its end: %d to %d" % [before, best])
				before = best
			assert_eq(before, 0)
	assert_true(deep >= 12, str(deep))


func test_ores_where_rock_is() -> void:
	before_each()
	var seen := {}
	for l: Dictionary in _lands("ember").slice(0, 3) + _lands("woods").slice(0, 3):
		for c: Array in Underhaven.columns(SEED, floori(l.middle.x / 16.0) * 16, floori(l.middle.y / 16.0) * 16):
			for y: int in c[3]:
				if c[3][y] in [T.MOONSILVER_ORE, T.SUNSTONE_ORE]:
					seen[c[3][y]] = int(seen.get(c[3][y], 0)) + 1
					assert_false(y > int(c[0]) and y < int(c[1]), "in the rock, not in the air")
	assert_true(int(seen.get(T.MOONSILVER_ORE, 0)) > 10 and int(seen.get(T.SUNSTONE_ORE, 0)) > 10, str(seen))
	var reg := ItemRegistry.load_file()
	var digging := Digging.load_file(reg)
	assert_eq(reg.item_for_block(T.SUNSTONE_ORE), "sunstone_ore")
	assert_true(Crafter.load_file(reg).recipes.has("moonsilver"))
	assert_true(digging.seconds_for(T.MOONSILVER_ORE, "moonsilver_pickaxe") < digging.seconds_for(T.MOONSILVER_ORE, "skystone_pickaxe"))


func test_where_somebody_has_been_the_woods_stay() -> void:
	before_each()
	var l: Dictionary = _lands("ember")[0]
	var q := Regions.square_of(int(l.middle.x), int(l.middle.y))
	T.use_version(19)
	var was := Underhaven.block_at(SEED, int(l.middle.x), -180, int(l.middle.y))
	var as_it_was := Underhaven.hollow(SEED, int(l.middle.x), int(l.middle.y))
	var log := WorldEditLog.new(SEED)
	log.allowed_block_ids = {0: true, 4: true}
	log.request_edit(1, Vector3i(int(l.middle.x) + 9, -150, int(l.middle.y)), BlockLibrary.PLANKS, null)
	var env := WorldSave.build_envelope(log)
	env["format_version"] = 67
	env.erase("kept_woods")
	env["places"] = {"ann": {"pos": [700.5, -190.0, 700.5]}, "bo": {"pos": [0.5, 30.0, 0.5]}}
	var moved := WorldSave.migrate(env)
	assert_eq([moved.ok, moved.envelope.kept_woods], [true, []])
	var save := {"envelope": moved.envelope, "log": log}
	assert_true(WorldSave.use_terrain_of(save))
	var mine := "%d_%d" % [q.x, q.y]
	assert_eq([T.version, save.envelope.terrain_version], [20, 20])
	assert_true(DeepLands.kept.has(mine) and DeepLands.kept.has("2_2") and DeepLands.kept.size() == 2, str(DeepLands.kept))
	assert_eq(DeepLands.in_square(SEED, q), {})
	assert_eq([Underhaven.hollow(SEED, int(l.middle.x), int(l.middle.y)), Underhaven.block_at(SEED, int(l.middle.x), -180, int(l.middle.y))], [as_it_was, was])
	assert_true(mine in WorldSave.build_envelope(log).kept_woods)
	# a guest is told, and nobody else's words are taken for it
	var told := DeepLands.told(DeepWays.words() + DeepLands.words() + ["u1_1", 7])
	DeepLands.keep(null)
	DeepLands.keep(told)
	assert_true(DeepLands.kept.has(mine) and DeepLands.kept.size() == 2)
	DeepLands.keep(["nonsense", 4, "w!a_b", {}])
	assert_eq(DeepLands.kept, {})


func test_fire_burns_and_cracked_crust_gives_way() -> void:
	before_each()
	var b := _building()
	host.add_child(b)
	var health := HealthSync.new()
	health.hearts = {1: Hearts.MAX}
	var me := Node3D.new()
	host.add_child(me)
	var g := DeepGround.new()
	g.bodies = func() -> Dictionary: return {1: me}
	var lit := BlockLightData.load_file(b.registry)
	g.gives_light = lit.gives_light
	host.add_child(g)
	g.setup(b, health, 1)
	g.set_process(false)
	var at := Vector3i(40, -90, 40)
	for x in 3:
		b.world_edit(at + Vector3i(x, 0, 0), T.CRACKED_CRUST)
	b.world_edit(at + Vector3i(0, 0, 6), T.EMBER_FLOW)
	var creaks := []
	g.creaked.connect(func(where: Vector3) -> void: creaks.append(where))
	me.position = Vector3(at) + Vector3(0.5, 1.0, 0.5)
	g.check(0.1)
	assert_eq([creaks.size(), b.block_at(at)], [1, T.CRACKED_CRUST], "it creaks first")
	me.position.x += 1.0
	for i in 7:
		g.check(0.1)
	assert_eq([b.block_at(at), b.block_at(at + Vector3i(2, 0, 0)), creaks.size()], [T.AIR, T.AIR, 1], "all of it, though one walks on")
	assert_eq(health.hearts[1], Hearts.MAX)
	me.position = Vector3(at) + Vector3(0.5, 1.0, 6.5)
	for i in 10:
		g.check(0.1)
	assert_true(health.hearts[1] < Hearts.MAX and health.hearts[1] >= Hearts.MAX - 2, str(health.hearts[1]))
	var left: int = health.hearts[1]
	g.safe = func(_p: int) -> bool: return true
	g.check(2.0)
	assert_eq(health.hearts[1], left, "not in a seat")
	g.free()
	me.free()
	health.free()
	b.free()


func test_nothing_hunts_by_lights_or_near_a_way_up() -> void:
	before_each()
	var b := _building()
	host.add_child(b)
	var g := DeepGround.new()
	var lit := BlockLightData.load_file(b.registry)
	g.gives_light = lit.gives_light
	host.add_child(g)
	g.setup(b, null, 1)
	g.set_process(false)
	var w: Dictionary = DeepWays.near(SEED, Vector2.ZERO, 520.0)[0]
	assert_false(g.is_wild(Vector3(w.center.x + 5, -190, w.center.y)))
	var at := Vector3(w.center.x + 90, -190, w.center.y)
	assert_true(DeepWays.near(SEED, Vector2(at.x, at.z), 31.0).is_empty() and g.is_wild(at))
	assert_false(g.is_wild(at + Vector3(0, 200, 0)), "only down there")
	b.world_edit(Vector3i(at) + Vector3i(4, 1, 0), BlockLibrary.LANTERN)
	assert_false(g.is_wild(at), "a lantern")
	assert_true(g.is_wild(at + Vector3(-12, 0, 0)))
	b.world_edit(Vector3i(at) + Vector3i(4, 1, 0), T.AIR)
	assert_true(g.is_wild(at), "taken away again")
	g.free()
	b.free()


func test_the_hunters_of_the_deep() -> void:
	before_each()
	var rng := RandomNumberGenerator.new()
	for country: String in DeepLands.KINDS:
		for n in [1, 4]:
			var pack := DeepFoes.pack(country, n, rng)
			assert_true(pack.size() >= 1 and pack.size() <= 7)
			for k in pack:
				assert_true(CrystalFight.KINDS.has(k) and CrystalFight.num(k, "hp") > 0.0 and CrystalFight.num(k, "aim") > 0.4, k)
	var fight := CrystalFight.new()
	fight.floor_at = func(_at: Vector3, _reach: int) -> float: return 0.0
	var people := {1: Vector3(5, 0, 0)}
	var looks := {1: Vector3.LEFT}
	# a cinderling bursts after it is down, and whoever has gone is not hurt
	var id := fight.rise(DeepFoes.CINDER, Vector3.ZERO)
	fight.hurt(fight.foes[id], 99.0, 1)
	assert_eq(fight.embers.size(), 1)
	for i in 30:
		fight.step(0.05, people, looks)
	assert_eq([fight.embers.size(), fight.hits.size()], [0, 0], "far enough away")
	id = fight.rise(DeepFoes.CINDER, Vector3.ZERO)
	fight.hurt(fight.foes[id], 99.0, 1)
	people[1] = Vector3(1.5, 0, 0)
	for i in 30:
		fight.step(0.05, people, looks)
	assert_eq(fight.hits.size(), 1, "too near")
	# a shardback: nothing from the front, unless it is dazed
	id = fight.rise(DeepFoes.SHARDBACK, Vector3.ZERO)
	var f: CrystalFight.Foe = fight.foes[id]
	f.face = Vector3.RIGHT
	f.act = "stalk"
	var full := f.hp
	fight._blow(f, 4.0, Vector3(3, 0, 0), 1, false)
	var front := full - f.hp
	fight._blow(f, 4.0, Vector3(-3, 0, 0), 1, false)
	assert_true(full - front - f.hp > front * 2.0, "its back is softer than its brow")
	var state: Variant = CrystalFight.read_state(fight.state())
	assert_eq(state[id].kind, DeepFoes.SHARDBACK, "a guest is told")
	for kind: String in DeepFoes.KINDS:
		var body := DeepBody.new()
		host.add_child(body)
		body.build(kind)
		for act: String in ["rise", "stalk", "aim", "go", "rest", "reel", "sink"]:
			body.show_state({"kind": kind, "act": act, "t": 0.3, "pos": Vector3.ZERO, "yaw": 0.0, "whole": 0.5}, 0.1, false)
		assert_true(body.get_child_count() > 0)
		body.free()


func test_the_thread_leads_back_the_way_one_came_without_the_loops() -> void:
	before_each()
	var path := PackedVector3Array()
	for p: Vector3 in [Vector3(0, 0, 0), Vector3(3, 0, 0), Vector3(3, 0, 0.5), Vector3(6, 0, 0), Vector3(9, 0, 0), Vector3(9, 0, 4), Vector3(9, 0, 8), Vector3(6, 0, 8), Vector3(3, 0, 8), Vector3(3, 0, 5), Vector3(3, 0, 2)]:
		path = WayBack.walked(path, p)
	assert_eq(path, PackedVector3Array([Vector3(0, 0, 0)]) if path.size() == 1 else PackedVector3Array([Vector3(0, 0, 0), Vector3(3, 0, 0)]), "round and back: the round is gone")
	assert_eq(WayBack.walked(path, Vector3(200, 0, 0)).size(), 1, "carried off: a new way begins")
	var back := WayBack.new()
	host.add_child(back)
	back.setup(SEED)
	var w: Dictionary = DeepWays.near(SEED, Vector2.ZERO, 520.0).filter(func(v: Dictionary) -> bool: return v.kind == "well")[0]
	var at := Vector3(w.center.x + 100.5, w.foot, w.center.y + 0.5)
	back.trail = PackedVector3Array([at, at + Vector3(3, 0, 0)])
	var straight := back.line(at + Vector3(3, 0, 0))
	assert_true(straight.size() > 20 and straight[-1].distance_to(Vector3(w.center.x, w.foot, w.center.y)) < at.distance_to(Vector3(w.center.x, w.foot, w.center.y)), "no way in known: towards the nearest way up")
	var top := Vector3(w.center.x + 0.5, w.top, w.center.y + 0.5)
	back.trail = PackedVector3Array([top, top + Vector3(0, -5, 0), top + Vector3(0, -10, 0), top + Vector3(0, -10, 5)])
	var line := back.line(top + Vector3(0, -10, 6))
	assert_true(line.size() > 8 and line[-1].distance_to(top) < 2.0, "up the way they came")
	back.free()


func test_lanternfloats_drift_where_there_is_room() -> void:
	before_each()
	var n := 0
	for x in range(-5, 6):
		for z in range(-5, 6):
			var one := DeepLife.home(SEED, Vector2i(x, z))
			if one.is_empty():
				continue
			n += 1
			var at: Vector3 = one.at
			assert_true(at.y > Underhaven.LAKE + 8 and Underhaven.block_at(SEED, floori(at.x), floori(at.y), floori(at.z)) in [T.AIR, T.LIGHT_THREAD, T.RING_CRYSTAL, T.ROSE_CRYSTAL] or at.y > Underhaven.LAKE, str(at))
	assert_true(n > 20, str(n))
