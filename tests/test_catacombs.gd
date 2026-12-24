extends "res://tests/base_test.gd"
## S5-36: the halls under Ruinwood's old cities (Catacombs), their lamps, secrets and shadows.

const T := preload("res://scripts/systems/building/terrain_generator.gd")
const SEED := 12345
const SEEDS := [12345, 1, 777, 4242]


func _plan(world_seed: int = SEED) -> Dictionary:
	var all := Catacombs.near(world_seed, T.first_ruinwood_center(world_seed), 500.0)
	return all[0] if not all.is_empty() else {}


## The cells reached on foot from `from` (up and down one step), going no further than `most`.
func _walk(p: Dictionary, from: Vector3i) -> Dictionary:
	var cols: Dictionary = p.columns
	var open := func(c: Vector3i) -> bool:
		var b: Variant = (cols.get(Vector2i(c.x, c.z), {}) as Dictionary).get(c.y)
		return b != null and BlockLibrary.walk_through(b)
	var seen := {from: true}
	var todo: Array[Vector3i] = [from]
	while not todo.is_empty():
		var c: Vector3i = todo.pop_back()
		for w in BlockLibrary.DIRS:
			for up: int in [0, 1, -1]:
				var n := c + w + Vector3i(0, up, 0)
				if not seen.has(n) and open.call(n) and open.call(n + Vector3i.UP) and not open.call(n + Vector3i.DOWN):
					seen[n] = true
					todo.append(n)
	return seen


func test_every_world_has_halls_you_can_walk_down_into() -> void:
	for sd: int in SEEDS:
		Catacombs.close([])
		var p := _plan(sd)
		assert_false(p.is_empty(), "seed %d" % sd)
		var h := Ruins.heart_by_id(sd, p.heart)
		var top := Vector3i(h.center.x, int(p.level) + 1, h.center.y + Catacombs.STAIR_FROM)
		var reached := _walk(p, top)
		assert_true(reached.has(p.entry), "down the stairs, seed %d" % sd)
		for m: Dictionary in p.markers:
			var id := str(m.id)
			var near := BlockLibrary.DIRS.any(func(d: Vector3i) -> bool:
				return range(-2, 1).any(func(up: int) -> bool: return reached.has((m.pos as Vector3i) + d + Vector3i(0, up, 0))))
			assert_eq(near, id not in ["secret", "rest"], "%s, seed %d" % [id, sd])
		# One stone between the mark and the walled-up room.
		var wall := (p.mark as Vector3i) + Vector3i(p.side, 0, 0)
		var col: Dictionary = p.columns[Vector2i(wall.x, wall.z)]
		assert_true(col[wall.y] in [T.CITY_STONE, T.MOSSY_CITY_STONE])
		assert_eq((p.columns[Vector2i(wall.x + int(p.side), wall.z)] as Dictionary).get(wall.y), T.AIR)
		assert_true(p.markers.filter(func(m: Dictionary) -> bool: return m.type == "lamp").size() == Catacombs.LAMPS)


func test_it_only_adds_to_the_land_as_it_was() -> void:
	Catacombs.close([])
	var p := _plan()
	var c := Ruins.heart_by_id(SEED, p.heart).center as Vector2i
	var changed := 0
	for i in 60:
		var x := c.x - 34 + (i * 7) % 69
		var z := c.y - 60 + (i * 13) % 75
		T.use_version(8)
		var was := T.column_at(SEED, x, z)
		T.use_version(9)
		var now := T.column_at(SEED, x, z)
		assert_eq(now.top, was.top)
		var halls: Dictionary = p.columns.get(Vector2i(x, z), {})
		for y in range(0, int(was.top) + 2):
			var a := T.block_in_column(was, x, y, z)
			var b := T.block_in_column(now, x, y, z)
			if halls.has(y):
				assert_eq(b, halls[y])
				changed += 1
			elif a != b:
				assert_eq(b, a, "%d %d %d" % [x, y, z])
	assert_true(changed > 50)
	# Nothing under the land comes near its surface but the stairwell.
	for at: Vector2i in p.columns:
		if absi(at.x - c.x) > 2 or at.y < c.y - 12:
			assert_true((p.columns[at] as Dictionary).keys().max() <= T.height_at(SEED, at.x, at.y) - Catacombs.COVER + 1)


func test_an_older_world_is_given_them_except_where_someone_built() -> void:
	T.use_version(9)
	Catacombs.close([])
	var all := Catacombs.near(SEED, T.first_ruinwood_center(SEED), 500.0)
	assert_true(all.size() >= 2)
	var mine: Dictionary = all[0]
	var other: Dictionary = all[1]
	T.use_version(8)
	var log := WorldEditLog.new(SEED)
	log.request_edit(1, mine.entry, T.STONE)
	log.request_edit(1, Vector3i(other.entry.x, 60, other.entry.z), T.STONE)  # high above: in nobody's way
	var env: Dictionary = JSON.parse_string(JSON.stringify(WorldSave.build_envelope(log)))
	assert_eq(int(env.terrain_version), 8)
	var save := {"envelope": WorldSave.migrate(env).envelope, "log": WorldEditLog.from_dict(env.world).log}
	assert_true(WorldSave.use_terrain_of(save))
	assert_eq(T.version, T.VERSION)
	assert_eq(Catacombs.closed.keys(), [mine.heart])
	assert_eq(Catacombs.column(SEED, mine.entry.x, mine.entry.z), {})
	assert_eq(Catacombs.by_id(SEED, mine.id), {})
	assert_false(Catacombs.column(SEED, other.entry.x, other.entry.z).is_empty())
	# Saved and opened again: the same squares, whatever has been built since.
	log.request_edit(1, other.entry, T.STONE)
	env = JSON.parse_string(JSON.stringify(WorldSave.build_envelope(log)))
	Catacombs.close([])
	assert_true(WorldSave.use_terrain_of({"envelope": env, "log": log}))
	assert_eq(Catacombs.closed.keys(), [mine.heart])
	# The stairwell counts too: a chest set where the opening would be.
	var c := Ruins.heart_by_id(SEED, other.heart).center as Vector2i
	assert_eq(Catacombs.closed_by(SEED, [Vector3i(c.x, int(other.level) + 1, c.y + Catacombs.STAIR_FROM - 1)]), [other.heart] as Array[String])
	# Older ground stays as it was, and nonsense closes nothing.
	assert_true(WorldSave.use_terrain_of({"envelope": {"terrain_version": 7}, "log": log}))
	assert_eq(T.version, 7)
	Catacombs.close([3, "x", null, "h1_2"])
	assert_eq(Catacombs.closed.keys(), ["h1_2"])
	Catacombs.close("x")
	T.use_version(T.VERSION)


func _structures(c: BuildingController) -> StructureSync:
	var s := StructureSync.new()
	s.light_data = BlockLightData.load_file(c.registry)
	host.add_child(s)
	s.setup(SEED, c, 1)
	return s


func test_the_lamps_open_the_vault_and_the_lens_shows_the_rest() -> void:
	Catacombs.close([])
	T.use_version(T.VERSION)
	var p := _plan()
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	var s := _structures(c)
	var things := Catacombs.things_of(p)
	s.add_placement(things)
	var at: String = things.id + "/"
	assert_true(Regions.is_place_key(at + "vault"), "remembered in the save")
	assert_true(s.is_sealed(at + "vault"))
	assert_false(s.is_sealed(at + "secret"))
	for i in Catacombs.LAMPS:
		assert_eq(s.lamps_dark(at), Catacombs.LAMPS - i)
		assert_true(s.is_sealed(at + "vault"))
		c.world_edit(s.lamps[at + "lamp%d" % i].cell, BlockLibrary.LANTERN)
	assert_false(s.is_sealed(at + "vault"))
	assert_eq(s._lamp_lights.size(), 0, "no lighthouse beams down here")
	# A message for the Dawn Lens alone.
	var trail: Dictionary = s.spots[at + "trail"]
	var eye: Vector3 = trail.center + Vector3(0, 0, 1.2)
	assert_eq(s.spot_in_view(eye, Vector3.FORWARD), {})
	assert_false((s._glows[at + "trail"][2] as Node3D).visible)
	assert_true(s.reveal_near(eye, ElementSync.LIGHT_RANGE).has(at + "trail"))
	assert_eq(s.spot_in_view(eye, Vector3.FORWARD).get("key"), at + "trail")
	assert_true((s._glows[at + "trail"][2] as Node3D).visible)
	s._process(StructureSync.REVEAL_SECONDS + 1.0)
	assert_eq(s.spot_in_view(eye, Vector3.FORWARD), {})
	assert_false((s._glows[at + "trail"][2] as Node3D).visible)
	var plain: Dictionary = s.spots[at + "welcome"]
	assert_eq(s.spot_in_view(plain.center + Vector3(0, 0, 1.2), Vector3.FORWARD).get("key"), at + "welcome", "ordinary words need no lens")
	for m: Dictionary in p.markers:
		if m.has("text"):
			assert_true(Strings.has(m.text) and Strings.has(m.title), m.text)
		for item: String in m.get("loot", {}):
			assert_true(reg.has_item(item), item)
	s.free()
	c.free()


func test_shadows_down_there_at_noon_but_not_by_a_lamp() -> void:
	Catacombs.close([])
	T.use_version(T.VERSION)
	var p := _plan()
	var s := ShadowSync.new()
	s.set_process(false)
	host.add_child(s)
	s.setup(SEED, ShadowRules.load_file(), null, null, 1)
	s.lights = LightChooser.new()
	s.hour = func() -> float: return 12.0
	var body := Node3D.new()
	host.add_child(body)
	body.global_position = Vector3(p.entry) + Vector3(0.5, 0, 0.5)
	s.bodies = func() -> Dictionary: return {1: body}
	assert_eq(Catacombs.at(SEED, body.global_position).get("id"), p.id)
	for i in 400:
		s.tick(1.0)
		if not s.wisps.is_empty():
			break
	assert_eq(s.wisps.size(), 1)
	var w: ShadowSync.Wisp = s.wisps.values()[0]
	assert_eq(w.halls, p.id)
	assert_near(w.pos.y, float(p.entry.y) + 1.3, 0.3)
	# In the light nobody is followed, and what is there fades.
	s.lights.beacons[p.entry] = 60.0
	for i in 5:
		s.tick(1.0)
	assert_eq(s.wisps.size(), 0)
	s.lights.beacons.clear()
	body.global_position.y = float(p.level) + 1.0
	for i in 200:
		s.tick(1.0)
	assert_eq(s.wisps.size(), 0, "not up in the square by day")
	s.free()
	body.free()


func test_dark_below_and_found_from_below() -> void:
	Catacombs.close([])
	T.use_version(T.VERSION)
	var p := _plan()
	var look := {"sun_energy": 1.2, "moon_energy": 0.0, "ambient": 1.0, "fog_color": Color.WHITE, "fog_density": 0.002}
	var down := DayNight.with_halls(look, 1.0)
	assert_eq(down.sun_energy, 0.0)
	assert_true(down.ambient < 0.3 and down.ambient > 0.05, "dark, but not black")
	assert_eq(DayNight.with_halls(look, 0.0), look)
	var here := Vector3(p.entry) + Vector3(0.5, 0, 0.5)
	assert_true(Landmarks.reached(Landmarks.around(SEED, here), here, {}).has(p.id))
	var above := Vector3(here.x, p.level + 1, here.z)
	assert_false(Landmarks.reached(Landmarks.around(SEED, above), above, {}).has(p.id))
	assert_eq(Landmarks.far(SEED, p.id).get("id"), p.id)
	assert_true(Strings.has(p.name_key))
	assert_eq(Catacombs.by_id(SEED, "u9999_x"), {})


func test_no_jeep_stands_on_the_stairs() -> void:
	Catacombs.close([])
	T.use_version(T.VERSION)
	for sd: int in SEEDS:
		var m := JeepMotion.new(JeepRules.load_file(), func(c: Vector3i) -> int: return T.block_at(sd, c.x, c.y, c.z))
		var taken: Array[Vector3] = []
		for i in JeepFleet.COUNT:
			var at := JeepRules.home(sd, m, i, taken)
			assert_false(Catacombs.on_stairs(sd, at.pos, 2.5), "jeep %d, seed %d, at %s" % [i, sd, at.pos])
			taken.append(at.pos)
	# One saved where an older world has now been given a stairwell is moved beside it, with all its parts.
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	var p := Catacombs.by_id(SEED, "u20_5")
	var on := Vector3(321.5, float(p.level) + 1.0, 87.5)
	assert_true(Catacombs.on_stairs(SEED, on, 0.0))
	assert_false(Catacombs.on_stairs(SEED, on + Vector3(20, 0, 0), 3.0))
	var f := JeepFleet.new()
	f.setup(c, SEED, 1, [{"pos": [on.x, on.y, on.z], "yaw": PI / 2.0, "found": true, "parts": {"log": 4}}, {"pos": [315.5, on.y, 78.5], "yaw": 0.0}])
	var moved: JeepSync = f.jeeps[0]
	assert_false(Catacombs.on_stairs(SEED, moved.motion.pos, 2.5))
	assert_true(moved.motion.pos.distance_to(on) < 25.0, "still in its square: %s" % moved.motion.pos)
	assert_true(moved.motion.pos.distance_to(f.jeeps[1].motion.pos) >= 6.0)
	assert_true(moved.motion.ground(moved.motion.pos, moved.motion.yaw).ok)
	assert_true(moved.found)
	assert_eq(moved.parts, {"log": 4})
	assert_eq(f.jeeps[1].motion.pos, Vector3(315.5, on.y, 78.5), "the others stay")
	f.free()
	c.free()


func test_the_main_thread_does_not_wait_for_a_new_maze() -> void:
	Catacombs.close([])
	T.use_version(T.VERSION)
	Catacombs.finish_tasks()
	Catacombs._plans = {}
	var c := T.first_ruinwood_center(SEED)
	assert_eq(Catacombs.near(SEED, c, 200.0, false), [], "not worked out yet")
	assert_true(not Catacombs._asked.is_empty())
	var t0 := Time.get_ticks_msec()
	while Catacombs.near(SEED, c, 200.0, false).is_empty() and Time.get_ticks_msec() - t0 < 10000:
		OS.delay_msec(5)
	assert_false(Catacombs.near(SEED, c, 200.0, false).is_empty(), "there a little later")
	Catacombs.finish_tasks()
	assert_eq(Catacombs._asked, {}, "and nothing left running")
