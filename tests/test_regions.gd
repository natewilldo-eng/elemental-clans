extends "res://tests/base_test.gd"
## S5-2: the draft of terrain version 6: the coast and Ruinwood in the biome map, and places spread
## over the whole world (Regions), with the compass and their chests.

const SEEDS := [12345, 777, 4242]
const ALICE := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"


## Runs `check` on the draft terrain, then puts the released version back.
func _in_draft(check: Callable) -> void:
	TerrainGenerator.use_draft()
	check.call()
	TerrainGenerator.use_version(TerrainGenerator.VERSION)


## The first place of `kind` around spawn in seed `s` ({} if none within `reach`).
func _place(s: int, kind: String, reach: float = 3000.0) -> Dictionary:
	for p: Dictionary in Regions.places_near(s, Vector2.ZERO, reach):
		if p.kind == kind:
			return p
	return {}


func test_the_draft_is_not_a_version_anyone_can_play_yet() -> void:
	if TerrainGenerator.VERSION >= TerrainGenerator.DRAFT_VERSION:
		return  # released
	assert_false(TerrainGenerator.supports(TerrainGenerator.DRAFT_VERSION), "no save or guest can use it")
	assert_eq(TerrainGenerator.version, TerrainGenerator.VERSION, "new worlds are made with the released version")
	for x in range(-2000, 2001, 200):
		assert_true(TerrainGenerator.biome_at(12345, x, 700) in ["meadow", "grove", "highlands"])
	assert_eq(Regions.places_near(12345, Vector2.ZERO, 2000.0), [], "no far places before version 6")
	assert_eq(Landmarks.around(12345, Vector3(900, 40, 900)), [])


func test_five_biomes_and_a_sensible_walk_to_the_new_ones() -> void:
	_in_draft(func() -> void:
		for s: int in SEEDS:
			var nearest := {}
			for r in range(0, 1200, 20):
				for k in 48:
					var p := Vector2.from_angle(TAU * k / 48.0) * r
					var b := TerrainGenerator.biome_at(s, int(p.x), int(p.y))
					if not nearest.has(b):
						nearest[b] = r
			nearest.erase("hoarfell")  # (S25-1: not equally far in every world)
			nearest.erase("sandhallow")
			assert_eq(nearest.size(), 6, "seed %d has %s" % [s, nearest.keys()])
			assert_true(nearest.get("coast", 9999) >= 200 and nearest.get("coast", 9999) <= 450, "seed %d: coast at %s" % [s, nearest.get("coast")])
			assert_true(nearest.get("ruinwood", 9999) >= 150 and nearest.get("ruinwood", 9999) <= 400, "seed %d: Ruinwood at %s" % [s, nearest.get("ruinwood")])
			var r := TerrainGenerator.first_ruinwood_center(s)
			assert_eq(TerrainGenerator.biome_at(s, int(r.x), int(r.y)), "ruinwood")
			var h := TerrainGenerator.first_highlands_center(s)
			assert_eq(TerrainGenerator.biome_at(s, int(h.x), int(h.y)), "highlands", "the first peak keeps its place")
			var g := TerrainGenerator.first_grove_center(s)
			assert_eq(TerrainGenerator.biome_at(s, int(g.x), int(g.y)), "grove")
			assert_eq(TerrainGenerator.biome_at(s, 0, 0), "meadow"))


func test_biomes_blend_with_no_hard_edges() -> void:
	_in_draft(func() -> void:
		for s: int in SEEDS:
			for z: int in [-1430, -610, 250, 940, 2310]:
				var last := {}
				for x in range(-1500, 1501):
					var now := {"coast": TerrainGenerator.coast_weight(s, x, z), "ruinwood": TerrainGenerator.ruinwood_weight(s, x, z),
						"highlands": TerrainGenerator.highland_weight(s, x, z), "grove": TerrainGenerator.grove_weight(s, x, z)}
					for b: String in now:
						if last.has(b) and absf(float(now[b]) - float(last[b])) > 0.2:
							assert_true(false, "seed %d: %s jumps at %d, %d" % [s, b, x, z])
							return
					last = now)


func test_a_long_trip_any_way_finds_new_coast_ruinwood_and_landmarks() -> void:
	_in_draft(func() -> void:
		for s: int in SEEDS:
			for k in 12:
				var way := Vector2.from_angle(TAU * k / 12.0)
				var seen := {}
				var marks := {}
				# "Passes" is within sight: the biome up to 100 blocks either side, a place within 200.
				for d in range(500, 3001, 25):
					for side: int in [-100, 0, 100]:
						var p := way * d + way.orthogonal() * side
						seen[TerrainGenerator.biome_at(s, int(p.x), int(p.y))] = true
					if d % 100 == 0:
						for place: Dictionary in Regions.places_near(s, way * d, 200.0):
							marks[place.id] = place.built
				assert_true(seen.has("coast"), "seed %d, way %d: coast" % [s, k])
				assert_true(seen.has("ruinwood"), "seed %d, way %d: Ruinwood" % [s, k])
				assert_true(marks.size() >= 4, "seed %d, way %d: at least four places (%d)" % [s, k, marks.size()])
				assert_true(marks.values().count(true) >= 2, "seed %d, way %d: two or more of them landmarks already" % [s, k]))


func test_places_are_the_same_every_time_inside_their_square_and_away_from_spawn() -> void:
	_in_draft(func() -> void:
		var kinds := {}
		for s: int in SEEDS:
			var list := Regions.places_near(s, Vector2.ZERO, 2500.0)
			Regions._cache.clear()
			assert_eq(str(Regions.places_near(s, Vector2.ZERO, 2500.0).map(func(p: Dictionary) -> Array: return [p.id, p.kind, p.center])),
				str(list.map(func(p: Dictionary) -> Array: return [p.id, p.kind, p.center])), "the same again")
			for p: Dictionary in list:
				kinds[p.kind] = true
				var c: Vector2i = p.center
				assert_true(Vector2(c).length() >= Regions.HOME)
				var q := Regions.square_of(c.x, c.y)
				var local := c - q * Regions.QUARTER
				assert_true(mini(local.x, local.y) >= Regions.MARGIN and maxi(local.x, local.y) <= Regions.QUARTER - Regions.MARGIN)
				assert_eq(Regions.by_id(s, p.id).get("center"), c, "found again by its id")
				if p.built:
					assert_true(Strings.has(p.name_key), "%s has a name" % p.kind)
		for kind: String in [Regions.VILLAGE, Regions.LIGHTHOUSE, Regions.FALLS, Regions.SHRINE, Regions.GLADE, Regions.GROVE]:
			assert_true(kinds.has(kind), "somewhere there is a %s" % kind))


func test_places_with_malformed_ids_are_nowhere() -> void:
	_in_draft(func() -> void:
		for id: String in ["", "q", "q1", "qa_b", "q1_2_3", "watchtower", "q99999999999999999999999999_1", "q01_2"]:
			assert_eq(Regions.by_id(12345, id), {}, id))


func test_far_waterfalls_shrines_and_glades_stand_in_the_ground() -> void:
	_in_draft(func() -> void:
		for s: int in SEEDS:
			var f: Dictionary = _place(s, Regions.FALLS)
			var lip: Vector2i = f.falls.lip
			var out: Vector2i = lip + (f.falls.dir as Vector2i)
			assert_eq(TerrainGenerator.block_at(s, out.x, int(f.falls.bottom) + 5, out.y), TerrainGenerator.WATERFALL, "water falls")
			assert_eq(TerrainGenerator.height_at(s, lip.x, lip.y), int(f.falls.top) - 1, "the stream's bed")
			var nook: StructurePlacer.Placement = f.structures[0]
			assert_eq(StructurePlacer.at_column(s, nook.origin.x + 2, nook.origin.z + 2), nook, "with its nook")
			var g: Dictionary = _place(s, Regions.GLADE)
			assert_true(Glades.inside(s, Vector3(g.center.x, 40, g.center.y)), "creatures are easier to befriend there")
			var t: Dictionary = g.glade.trees[0]
			assert_eq(TerrainGenerator.block_at(s, t.x, t.base, t.z), TerrainGenerator.BIRCH_LOG, "its silver trees stand")
			assert_true(TerrainGenerator.block_at(s, t.x, int(t.base) - 1, t.z) in BlockLibrary.SOIL, "on the ground")
		var shrine: Dictionary = _place(12345, Regions.SHRINE)
		var at: StructurePlacer.Placement = shrine.structures[0]
		assert_true(StructurePlacer.near(12345, at.origin.x - 2, at.origin.z, 3)))


func test_the_compass_finds_far_places_and_keeps_them() -> void:
	_in_draft(func() -> void:
		var s := CompassSync.new()
		s.setup(12345, 1)
		s.players_info = func() -> Dictionary: return {1: {"name": "Host", "id": ALICE}}
		s.transport = func(_p: int, _m: StringName, _a: Array) -> void: pass
		var f := _place(12345, Regions.FALLS)
		var at := Vector3(f.center.x, 60, f.center.y)
		assert_eq(s.check_player(1, at), [f.id] as Array[String])
		assert_eq(s.check_player(1, at), [] as Array[String], "once")
		assert_true(s.found_landmarks().any(func(l: Dictionary) -> bool: return l.id == f.id), "it is on the bar")
		var village := _place(12345, Regions.VILLAGE)
		assert_eq(s.check_player(1, Vector3(village.center.x, 40, village.center.y)), [village.id] as Array[String], "villages too")
		var again := CompassSync.new()
		again.setup(12345, 1)
		again.players_info = s.players_info
		again.load_saved(s.to_save())
		assert_true(again.mine.has(f.id), "saved")
		s.free()
		again.free())


func test_a_far_chest_can_be_opened_and_stays_open() -> void:
	_in_draft(func() -> void:
		var f := _place(12345, Regions.FALLS)
		var key: String = f.id + "/falls_nook/chest"
		var sync := StructureSync.new()
		sync.setup(12345, null, 1)
		assert_false(sync.spots.has(key), "not built until someone is near")
		sync.load_opened([key, "q1/bad", "nonsense"])  # from a save, before anyone has been there
		assert_eq(sync.opened_keys(), [key], "remembered, and saved again")
		var far := FarPlaces.new()
		far.world_seed = 12345
		far.structures = sync
		far.hour = func() -> float: return 12.0
		far.wake_near(Vector3(f.center.x + 50, 60, f.center.y))
		assert_true(sync.spots.has(key), "built as a player comes near")
		assert_true((sync._lids[key] as Node3D).rotation.x < -1.0, "and shown open")
		far.wake_near(Vector3(f.center.x, 60, f.center.y))
		var count := sync.get_child_count()
		far.wake_near(Vector3(f.center.x, 60, f.center.y))
		far.wake_near(Vector3(f.center.x + 50, 60, f.center.y))
		assert_eq(sync.get_child_count(), count, "once only")
		far.free()
		sync.free())


func test_a_far_place_is_worked_out_on_a_thread_before_it_is_made() -> void:  # S22-4
	_in_draft(func() -> void:
		var f := _place(12345, Regions.FALLS)
		var body := Node3D.new()
		host.add_child(body)
		body.global_position = Vector3(f.center.x + 50, 60, f.center.y)
		var sync := StructureSync.new()
		sync.setup(12345, null, 1)
		var far := FarPlaces.new()
		far.world_seed = 12345
		far.structures = sync
		far.hour = func() -> float: return 12.0
		far.bodies = func() -> Dictionary: return {1: body}
		far._process(0.0)
		assert_true(far.awake.is_empty(), "not in the frame they are put down there")
		WorkerThreadPool.wait_for_task_completion(far._task)
		far._task = -1
		far._looked = far._asked
		for i in 300:
			far._process(0.02)
		assert_true(sync.spots.has(f.id + "/falls_nook/chest"), "soon after")
		far.free()
		sync.free()
		body.free())
