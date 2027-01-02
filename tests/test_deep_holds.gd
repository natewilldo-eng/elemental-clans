extends "res://tests/base_test.gd"
## S28-3: the lampholds of Underhaven, and the doors that lead down from home.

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


func _holds() -> Array[Dictionary]:
	return DeepHolds.near(SEED, Vector2.ZERO, 1100.0)


func _building() -> BuildingController:
	var reg := ItemRegistry.load_file()
	var out := BuildingController.new()
	out.setup(SEED, reg, Inventory.new(reg))
	return out


func test_each_far_country_has_its_hall_and_one_can_walk_to_the_chest() -> void:
	before_each()
	var kinds := {}
	var all := _holds()
	var lands := 0
	for x in range(-3, 4):
		for z in range(-3, 4):
			lands += 1 if DeepLands.in_square(SEED, Vector2i(x, z)).kind != "woods" else 0
	assert_true(all.size() >= lands * 0.6, "%d halls in about %d countries" % [all.size(), lands])
	for h in all:
		kinds[h.kind] = int(kinds.get(h.kind, 0)) + 1
		if kinds[h.kind] > 2 or h.kind == DeepHolds.SUN:
			continue
		var c: Vector2i = h.center
		assert_eq(Underhaven.block_at(SEED, h.lamp.x, h.lamp.y, h.lamp.z), T.DEEP_LAMP, "%s: the lamp" % h.id)
		for at: Vector3i in [h.chest, h.note]:
			for up in 2:
				assert_eq(Underhaven.block_at(SEED, at.x, at.y + up, at.z), T.AIR, "%s: room at %s" % [h.id, at])
			assert_true(BuildingController.is_solid(Underhaven.block_at(SEED, at.x, at.y - 1, at.z)), "%s: ground" % h.id)
		# In by a gate: level floor through the wall, and no step higher than one on the way to it.
		var gate := DeepHolds.turned(Vector2i(1, 0), h.turn)
		var was: int = h.floor
		for i in range(5, 15):
			var g := Underhaven.hollow(SEED, c.x + gate.x * i, c.y + gate.y * i)
			assert_true(absi(g.x - was) <= 1, "%s: %d out, from %d to %d" % [h.id, i, was, g.x])
			was = g.x
			if i < 10:
				for up in range(1, 4):
					assert_eq(Underhaven.block_at(SEED, c.x + gate.x * i, h.floor + up, c.y + gate.y * i), T.AIR, "%s: the gate is open" % h.id)
	for kind: String in ["crystal", "sea", "ember"]:
		assert_true(kinds.has(kind), "a hall: %s" % kind)


func test_the_great_hall_is_level_with_six_stones_and_nothing_in_the_way() -> void:
	before_each()
	for s: int in [SEED, 777, 4]:
		var h := DeepHolds.great(s)
		assert_false(h.is_empty(), "seed %d" % s)
		var c: Vector2i = h.center
		assert_true(Vector2(c).length() < 1100.0, "%d: %s" % [s, c])
		assert_eq(DeepHolds.by_id(s, "k_sun").center, c)
		assert_true(DeepWays.near(s, Vector2(c), 88.0).is_empty())
		var solid := 0
		for x in range(-20, 21, 2):
			for z in range(-20, 21, 2):
				if Vector2(x, z).length() > 21.0:
					continue
				assert_true(BuildingController.is_solid(Underhaven.block_at(s, c.x + x, h.floor, c.y + z)), "a floor")
				for up in range(1, 20, 3):
					solid += 1 if Underhaven.block_at(s, c.x + x, h.floor + up, c.y + z) != T.AIR else 0
		assert_true(solid < 40, "only the stones: %d" % solid)
		var stones := DeepHolds.stones(h)
		assert_eq(stones.size(), DeepHolds.STONES)
		for at in stones:
			for up in DeepHolds.STONE_TALL:
				assert_true(BuildingController.is_solid(Underhaven.block_at(s, floori(at.x), h.floor + 1 + up, floori(at.z))), "stone at %s" % at)
			assert_eq(Underhaven.block_at(s, floori(at.x), h.floor + 1 + DeepHolds.STONE_TALL, floori(at.z)), T.AIR)


func test_asked_for_one_block_or_made_in_one_go_it_is_the_same() -> void:
	before_each()
	var bad := 0
	for h: Dictionary in _holds().slice(0, 2):
		for o: Vector2i in [Vector2i(-1, 0), Vector2i(0, 0)]:
			var from := Vector3i((floori(h.center.x / 16.0) + o.x) * 16, floori(h.floor / 16.0) * 16, (floori(h.center.y / 16.0) + o.y) * 16)
			var b := VoxelBuffer.new()
			b.create(16, 16, 16)
			Underhaven.fill(b, SEED, from, {}, [])
			for x in 16:
				for y in 16:
					for z in 16:
						bad += 1 if b.get_voxel(x, y, z, VoxelBuffer.CHANNEL_TYPE) != Underhaven.block_at(SEED, from.x + x, from.y + y, from.z + z) else 0
	assert_eq(bad, 0)


func test_it_is_found_by_its_name_and_only_from_below() -> void:
	before_each()
	var h: Dictionary = _holds()[0]
	assert_eq(DeepHolds.by_id(SEED, h.id).center, h.center)
	for bad: String in ["", "k", "k1", "kx_y", "k99999999_0", "c0_0"]:
		assert_eq(DeepHolds.by_id(SEED, bad), {}, bad)
	var at := Vector3(h.center.x, h.floor + 1, h.center.y)
	var has := func(pos: Vector3) -> bool: return Landmarks.around(SEED, pos).any(func(l: Dictionary) -> bool: return l.id == h.id)
	assert_true(bool(has.call(at)))
	assert_false(bool(has.call(Vector3(at.x, 30, at.z))))
	assert_eq(Landmarks.find(SEED, [], h.id).name_key, h.name_key)
	var things := DeepHolds.things_of(h)
	assert_true(has.call(at + Vector3(300, 0, 300)) == false)
	assert_eq(things.structure.markers.size(), 2)
	var reg := ItemRegistry.load_file()
	for kind: String in DeepHolds.LOOT:
		for item: String in DeepHolds.LOOT[kind]:
			assert_true(reg.has_item(item), item)
		assert_true(Strings.has("note.hold.%s" % kind))
	T.use_version(19)
	assert_eq(DeepHolds.near(SEED, Vector2.ZERO, 900.0), [] as Array[Dictionary])


func _doors(b: BuildingController, at: Dictionary, moved: Array) -> DeepDoors:
	var d := DeepDoors.new()
	d.transport = func(peer: int, method: StringName, args: Array) -> void: moved.append([peer, method, args])
	var body := Node3D.new()
	host.add_child(body)
	at["body"] = body
	d.player_for = func(peer: int) -> Node3D: return body if peer in [1, 2] else null
	d.move = func(peer: int, to: Vector3, _yaw: float) -> void:
		moved.append([peer, to])
		body.global_position = to
	d.setup(b, SEED, 1, [])
	return d


func test_a_door_at_home_leads_down_and_up_again() -> void:
	before_each()
	var b := _building()
	var moved := []
	var it := {}
	var d := _doors(b, it, moved)
	var home := Vector3i(40, T.height_at(SEED, 40, 40) + 1, 40)
	assert_true(bool(b.world_edit(home, T.DEEP_DOOR).ok))
	assert_eq(d.handle(1, home), "malformed", "from far away")
	it.body.global_position = Vector3(home) + Vector3(1, 0, 1)
	assert_eq(d.handle(1, home), "")
	assert_eq(d.pairs.size(), 2)
	var below: Vector3i = d.pairs[home]
	assert_true(below.y < Underhaven.FROM and Vector2(below.x - 40, below.z - 40).length() <= DeepDoors.AROUND + 1.0, str(below))
	assert_eq(b.block_at(below), T.DEEP_DOOR)
	assert_true(BuildingController.is_solid(b.block_at(below + Vector3i.DOWN)))
	assert_true(below.y - 1 > Underhaven.LAKE, "dry")
	assert_true(it.body.global_position.distance_to(Vector3(below)) < 2.0)
	assert_eq(d.handle(1, below), "")
	assert_true(it.body.global_position.distance_to(Vector3(home)) < 2.0, "and up")
	# It is kept with the world.
	var again := DeepDoors.new()
	again.setup(b, SEED, 1, JSON.parse_string(JSON.stringify(d.to_save())))
	assert_eq(again.pairs, d.pairs)
	again.load_saved([[1, 2], "x", [1, 2, 3, 4, 5, "a"], null, [1, 1, 1, 1, 1, 1]])
	assert_eq(again.pairs, {})
	# Something on the other side: one stays.
	b.world_edit(below + Vector3i.UP, T.STONE)
	assert_eq(d.handle(1, home), "blocked")
	b.world_edit(below + Vector3i.UP, T.AIR)
	# Asleep or in a fight: not now.
	d.busy = func(_p: int) -> bool: return true
	assert_eq(d.handle(1, home), "resting")
	d.busy = Callable()
	# Taken up: the other half is gone too.
	b.world_edit(home, T.AIR)
	assert_eq(d.pairs, {})
	assert_eq(b.block_at(below), T.AIR)
	assert_eq(d.handle(1, home), "malformed")
	d.free()
	again.free()
	it.body.queue_free()


func test_a_door_laid_below_leads_to_dry_land_above() -> void:
	before_each()
	var b := _building()
	var moved := []
	var it := {}
	var d := _doors(b, it, moved)
	var spot: Variant = d.spot_for(Vector3i(40, 30, 40))
	assert_true(spot is Vector3i)
	b.world_edit(spot, T.DEEP_DOOR)
	it.body.global_position = Vector3(spot as Vector3i)
	assert_eq(d.handle(2, spot), "")
	var up: Vector3i = d.pairs[spot]
	assert_true(up.y > T.SEA_LEVEL, str(up))
	assert_eq(b.block_at(up), T.DEEP_DOOR)
	assert_eq(d.handle(2, "x"), "malformed")
	assert_eq(d.handle(3, up), "malformed")
	d.free()
	it.body.queue_free()
