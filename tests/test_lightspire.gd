extends "res://tests/base_test.gd"
## S22-1: Lightspire, the island in the first sea (Lightspire), and waking its spires (LightspireSync).

const T := preload("res://scripts/systems/building/terrain_generator.gd")
const SEED := 12345


func _fresh(which: Array = []) -> void:
	T.use_version(T.VERSION)
	Lightspire.light(which)


func test_the_island_lies_in_the_sea_and_only_there() -> void:
	_fresh()
	for world_seed: int in [SEED, 777]:
		var c := Vector2i(Lightspire.center(world_seed))
		assert_eq(T.biome_at(world_seed, c.x, c.y), "lightspire")
		var wet := 0
		for i in 40:
			var way := Vector2.from_angle(TAU * i / 40.0)
			var off := Vector2i(Lightspire.center(world_seed) + way * 205.0)
			wet += 1 if T.height_at(world_seed, off.x, off.y) < T.SEA_LEVEL else 0
			for r: float in [215.0, 300.0]:
				var p := Vector2i(Lightspire.center(world_seed) + way * r)
				T.use_version(13)
				var was := T.height_at(world_seed, p.x, p.y)
				T.use_version(14)
				if r > 260.0:
					assert_eq(T.height_at(world_seed, p.x, p.y), was, "nothing else has moved")
		assert_true(wet >= 36, "water all round, but for a rock or two: %d of 40" % wet)
	T.use_version(13)
	assert_false(Lightspire.on(SEED, int(Lightspire.center(SEED).x), int(Lightspire.center(SEED).y)))
	_fresh()


func test_every_spire_can_be_walked_up_to() -> void:
	_fresh()
	for world_seed: int in [SEED, 777, -5]:
		var sites := Lightspire.sites(world_seed)
		assert_eq(sites.size(), Lightspire.RIM + 1)
		var near: Dictionary = sites[0]
		for s: Dictionary in sites:
			assert_eq(Lightspire.district(world_seed, s.at.x, s.at.y), s.i, "a spire stands in its own district")
			assert_eq(Lightspire.district(world_seed, s.heart.x, s.heart.z), s.i)
			assert_true(Vector2(s.at).length() >= Vector2(near.at).length() or s.i == Lightspire.GREAT, "the first is the one nearest to where players start")
			var h: Vector3i = s.heart
			assert_eq(T.block_at(world_seed, h.x, h.y, h.z), T.HEARTSTONE_LIT if s.i == 0 else T.HEARTSTONE)
			assert_eq(T.block_at(world_seed, h.x, h.y - 1, h.z), T.SPIRE_BRICKS)
			assert_true(T.block_at(world_seed, s.at.x, int(s.level) + 20, s.at.y) in [T.LIGHT_CRYSTAL, T.DARK_CRYSTAL])
			var spot := Vector3i(Lightspire.camp_spot(world_seed, s.i).floor())
			for y in 2:
				assert_eq(T.block_at(world_seed, spot.x, spot.y + y, spot.z), T.AIR, "room to stand at spire %d" % s.i)
			assert_true(T.block_at(world_seed, spot.x, spot.y - 1, spot.z) != T.AIR)


func test_a_camp_only_where_a_spire_burns() -> void:
	_fresh()
	var found := {}
	for i in 2:
		var s: Dictionary = Lightspire.sites(SEED)[i]
		var n := {}
		for x in range(-14, 15):
			for z in range(-14, 15):
				for y in 6:
					var id := T.block_at(SEED, s.heart.x + x, s.heart.y + y, s.heart.z + z)
					n[id] = int(n.get(id, 0)) + 1
		found[i] = n
	var lit: Dictionary = found[0]
	assert_eq([lit.get(BlockLibrary.BED), lit.get(BlockLibrary.BED_HEAD), lit.get(BlockLibrary.HEARTH)], [2, 2, 1])
	assert_true(lit.has(T.LIGHT_CRYSTAL) and not lit.has(T.DARK_CRYSTAL))
	var dark: Dictionary = found[1]
	assert_true(dark.has(T.DARK_CRYSTAL) and not dark.has(T.LIGHT_CRYSTAL) and not dark.has(BlockLibrary.BED))


func test_waking_a_spire_changes_what_the_seed_says_it_does() -> void:
	_fresh()
	var changes := Lightspire.changes(SEED, 2)
	assert_true(changes.size() > 500)
	var heart: Vector3i = Lightspire.sites(SEED)[2].heart
	assert_eq(changes[0], [heart, T.HEARTSTONE_LIT], "from the heart outwards")
	var before: Array = []
	for k in range(0, changes.size(), 23):
		var c: Vector3i = changes[k][0]
		before.append(T.block_at(SEED, c.x, c.y, c.z))
	Lightspire.light(["l2"])
	assert_eq(Lightspire.lit, {0: true, 2: true})
	var at := 0
	for k in range(0, changes.size(), 23):
		var c: Vector3i = changes[k][0]
		assert_eq(T.block_at(SEED, c.x, c.y, c.z), changes[k][1], str(c))
		assert_true(before[at] != changes[k][1], str(c))
		at += 1
	_fresh()


func test_which_spires_burn_is_read_with_care() -> void:
	Lightspire.light(["l1", "l9", "x3", 4, 2.0, null, "l", {}, NAN, -1, "k4_4"])
	var got := Lightspire.lit.keys()
	got.sort()
	assert_eq(got, [0, 1, 2, 4])
	assert_true(Lightspire.words().has("l4"))
	Lightspire.light("nonsense")
	assert_eq(Lightspire.lit, {0: true})
	_fresh()


func test_nothing_of_the_old_lands_is_there() -> void:
	_fresh()
	var c := Vector2i(Lightspire.center(SEED))
	var verses := 30
	var was: Array = []
	for v in [13, 14]:
		T.use_version(v)
		var all := StonePlacer.stones(SEED, verses)
		if v == 13:
			was = all
		assert_eq(all, was, "every memory stone where it was, with its verse")
	assert_eq(Grottoes.near(SEED, Vector2(c), 230.0), [])


# --- Older worlds -----------------------------------------------------------------------------------

func _older(edit: Variant) -> Dictionary:
	T.use_version(13)
	var log := WorldEditLog.new(SEED)
	log.terrain_getter = func(pos: Vector3i) -> int: return T.block_at(SEED, pos.x, pos.y, pos.z)
	if edit is Vector3i:
		assert_true(log.request_edit(1, edit, BlockLibrary.PLANKS).ok)
	var c := Lightspire.center(SEED)
	var env: Dictionary = JSON.parse_string(JSON.stringify(WorldSave.build_envelope(log)))
	env.erase("lightspire")
	env["format_version"] = 53
	env["boats"] = [{"pos": [c.x + 20.0, 23.0, c.y], "yaw": 0.0}, {"pos": [300.0, 23.0, 10.0], "yaw": 0.0}]
	env["places"] = {"abc": [c.x, 22.5, c.y - 3.0, 1.0]}
	return {"envelope": WorldSave.migrate(env).envelope, "log": log}


func test_an_older_world_is_given_the_island() -> void:
	var save := _older(Vector3i(10, 60, 10))
	assert_eq(save.envelope.lightspire, {})
	assert_true(WorldSave.use_terrain_of(save))
	assert_eq([T.version, save.envelope.terrain_version, Lightspire.lit], [17, 17, {0: true}], "and the Storm Isles (S23-2) , Bellhaven (S24-1) and Hoarfell (S25-1) with it")
	var boat: Array = save.envelope.boats[0].pos
	assert_true(T.height_at(SEED, floori(boat[0]), floori(boat[2])) < T.SEA_LEVEL - 1, "a boat that lay there floats beside it")
	assert_eq(save.envelope.boats[1].pos, [300.0, 23.0, 10.0])
	var at: Array = save.envelope.places.abc
	assert_true(T.height_at(SEED, floori(at[0]), floori(at[2])) < int(at[1]) and at[3] == 1.0, "nobody wakes inside the rock")
	_fresh()


func test_not_where_somebody_built() -> void:
	var c := Vector2i(Lightspire.center(SEED))
	var save := _older(Vector3i(c.x + 60, 24, c.y))
	assert_true(WorldSave.use_terrain_of(save))
	assert_eq([T.version, save.envelope.terrain_version], [13, 13])
	assert_true(T.height_at(SEED, c.x, c.y) < T.SEA_LEVEL)
	assert_true(WorldSave.use_terrain_of(save), "and the next time it is asked again")
	assert_eq(T.version, 13)
	_fresh()


func test_which_burn_is_saved() -> void:
	_fresh(["l3"])
	var log := WorldEditLog.new(SEED)
	var env := WorldSave.build_envelope(log)
	var sync := LightspireSync.new()
	env["lightspire"] = JSON.parse_string(JSON.stringify(sync.to_save()))
	sync.free()
	_fresh()
	assert_true(WorldSave.use_terrain_of({"envelope": env, "log": log}))
	assert_true(Lightspire.lit.has(3))
	_fresh()


# --- Waking one -------------------------------------------------------------------------------------

class Rig:
	var sync := LightspireSync.new()
	var building := BuildingController.new()
	var body := Node3D.new()
	var inv: Inventory
	var said: Array = []
	var sent: Array = []


func _rig() -> Rig:
	_fresh()
	var r := Rig.new()
	var registry := ItemRegistry.load_file()
	r.inv = Inventory.new(registry)
	host.add_child(r.building)
	r.building.setup(SEED, registry, r.inv)
	r.building.inventories[7] = Inventory.new(registry)
	host.add_child(r.body)
	host.add_child(r.sync)
	r.sync.set_process(false)
	r.sync.transport = func(peer: int, method: StringName, args: Array) -> void: r.sent.append([peer, method, args])
	r.sync.player_for = func(_p: int) -> Node3D: return r.body
	r.sync.told.connect(func(what: String) -> void: r.said.append(what))
	r.sync.setup(r.building, SEED, 1)
	return r


func test_a_heartstone_takes_eight_shards_and_its_spire_burns() -> void:
	var r := _rig()
	var heart: Vector3i = Lightspire.sites(SEED)[1].heart
	r.body.global_position = Vector3(heart) + Vector3(2, 0, 0)
	assert_eq(r.sync.spire_at(heart), 1)
	r.sync.request_kindle(heart)
	assert_eq(r.said, ["shards"])
	r.inv.add("light_shard", 10)
	r.sync.request_kindle(heart)
	assert_eq([r.inv.count("light_shard"), r.sync.waking], [2, 1])
	assert_eq(r.sent.back()[1], &"lightspire_now")
	assert_eq(r.sync.handle_kindle(1, 1), "waking")
	assert_false(Lightspire.lit.has(1))
	r.sync._process(3.0)
	assert_false(Lightspire.lit.has(1))
	r.sync._process(3.1)
	assert_true(Lightspire.lit.has(1) and r.sync.waking == -1)
	assert_eq(r.building.block_at(heart), T.HEARTSTONE_LIT)
	assert_eq(r.sent.back()[2][0].size(), 2, "guests are told")
	assert_eq(r.sync.handle_kindle(1, 1), "burns")
	_fresh()


func test_what_cannot_be_woken() -> void:
	var r := _rig()
	r.inv.add("light_shard", 20)
	r.body.global_position = Vector3.ZERO
	assert_eq(r.sync.handle_kindle(1, 2), "too_far")
	r.body.global_position = Vector3(Lightspire.sites(SEED)[Lightspire.GREAT].heart)
	assert_eq(r.sync.handle_kindle(1, Lightspire.GREAT), "great")
	for bad: Variant in [-1, 6, "1", null, 1.0]:
		assert_eq(r.sync.handle_kindle(1, bad), "malformed")
	assert_eq(r.inv.count("light_shard"), 20)
	assert_eq(r.sync.goals_at(r.body.global_position).title, Strings.t("lightspire.goal.great"))
	assert_eq(r.sync.goals_at(Vector3.ZERO), {})
	_fresh()


func test_hearts_and_dark_crystal_stay_where_they_are() -> void:
	var r := _rig()
	var heart: Vector3i = Lightspire.sites(SEED)[0].heart
	assert_eq(r.building.host_edit(1, heart, T.AIR, null, r.inv).error, "heartstone")
	var s: Dictionary = Lightspire.sites(SEED)[1]
	assert_eq(r.building.host_edit(1, Vector3i(s.at.x, int(s.level) + 9, s.at.y), T.AIR, null, r.inv).error, "dark_crystal")
	var burning: Dictionary = Lightspire.sites(SEED)[0]
	assert_true(r.building.host_edit(1, Vector3i(burning.at.x, int(burning.level) + 9, burning.at.y), T.AIR, null, r.inv).ok)
	assert_eq(r.inv.count("light_crystal"), 1)


func test_who_is_dazed_there_wakes_in_the_nearest_camp() -> void:
	var r := _rig()
	var far: Dictionary = Lightspire.sites(SEED)[3]
	r.body.global_position = Vector3(far.heart)
	assert_eq(r.sync.camp_for(1), Lightspire.camp_spot(SEED, 0))
	Lightspire.light(["l3"])
	assert_eq(r.sync.camp_for(1), Lightspire.camp_spot(SEED, 3))
	r.body.global_position = Vector3(0, 40, 0)
	assert_eq(r.sync.camp_for(1), null)
	_fresh()


func test_a_guest_hears_which_burn() -> void:
	var r := _rig()
	r.sync.is_host = false
	var woke: Array = []
	r.sync.woke.connect(func(i: int) -> void: woke.append(i))
	r.sync.receive_state(["l0", "l4", "l77", 3], 2, 4.0)
	assert_eq([woke, r.sync.waking], [[4], 2])
	r.sync.receive_state("no", 2, 4.0)
	r.sync.receive_state([], 99, 1.0)
	assert_eq(r.sync.waking, -1)
	assert_true(Lightspire.lit.has(4), "none goes out")
	_fresh()
