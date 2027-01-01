extends "res://tests/base_test.gd"
## S25-5: what comes home from Hoarfell: ice and froststone to build with, iron rings, the beacon lamp and the sled winch.

const SEED := 12345
const DT := 1.0 / 60.0
const TOP := 60
const A := 2


## A snowy hill going down towards +z, one block in three; from z = 40 on it is flat. `_cliff`: a wall of so many blocks at z = 12.
var _cliff := 0


func _height(z: int) -> int:
	return TOP - clampi(z, 0, 40) / 3 - (_cliff if z >= 12 else 0)


func _hill(cell: Vector3i) -> int:
	return TerrainGenerator.SNOW if cell.y <= _height(cell.z) else TerrainGenerator.AIR


func test_they_can_be_made_built_with_and_taken_up() -> void:
	var reg := ItemRegistry.load_file()
	var blocks := {"beacon_lamp": BlockLibrary.BEACON_LAMP, "sled_winch": BlockLibrary.WINCH, "frost_bricks": BlockLibrary.FROST_BRICKS, "frost_slab": BlockLibrary.FROST_SLAB,
		"frost_stairs": BlockLibrary.FROST_STAIRS, "blue_ice": TerrainGenerator.BLUE_ICE, "glass_ice": TerrainGenerator.GLASS_ICE, "iron_ring": TerrainGenerator.ICE_RING}
	var recipes: Dictionary = JsonUtil.read_file("res://data/recipes.json")
	for item: String in blocks:
		assert_eq(reg.block_id(item), blocks[item], item)
		assert_true((recipes.recipes as Array).any(func(r: Dictionary) -> bool: return r.outputs.has(item)), item)
		assert_eq(BlockLibrary.item_block(blocks[item]), blocks[item], item)
	for i in 4:
		assert_eq(BlockLibrary.item_block(BlockLibrary.FROST_STAIRS + i), BlockLibrary.FROST_STAIRS)
	assert_eq([BlockLibrary.item_block(BlockLibrary.TOP_FROST_SLAB), BlockLibrary.item_block(BlockLibrary.WINCH + 1)], [BlockLibrary.FROST_SLAB, BlockLibrary.WINCH])
	assert_true(BlockLibrary.is_top_slab(BlockLibrary.TOP_FROST_SLAB) and not BlockLibrary.is_top_slab(239), "a snowman is no slab")
	assert_eq(BlockLibrary.placed(BlockLibrary.WINCH, Vector3i(1, 0, 0)), BlockLibrary.WINCH + 1)
	assert_eq(BlockLibrary.joined(BlockLibrary.FROST_SLAB, BlockLibrary.TOP_FROST_SLAB), BlockLibrary.FROST_BRICKS)
	for key: String in ["ui.interact.winch", "ui.interact.winch_up", "ui.interact.winch_off", "sled.winched", "sled.winch_loose", "sled.winch_far", "item.tip.beacon_lamp", "item.tip.sled_winch"]:
		assert_true(Strings.has(key), key)


func test_a_ring_catches_the_hook_where_glass_ice_does_not() -> void:
	for ring: bool in [false, true]:
		var at := func(c: Vector3i) -> int: return (TerrainGenerator.ICE_RING if ring and c == Vector3i(1, 5, -10) else TerrainGenerator.GLASS_ICE) if c.z <= -10 else TerrainGenerator.AIR
		assert_eq(Grapple.aim(at, Vector3(0.5, 5.5, 0.5), Vector3.FORWARD).get("holds"), ring)


func _controller() -> BuildingController:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	return c


func test_the_lamp_keeps_the_mist_off_and_melts_snow() -> void:
	var c := _controller()
	var old := Vector3i(100, 60, 100)
	c.world_edit(old, BlockLibrary.BEACON_LAMP)
	var lights := LightChooser.new()
	var lamps := BeaconLamps.new()
	host.add_child(lamps)
	lamps.setup(c, lights, null)
	assert_true(lamps.cells.has(old), "one that stood there when the world opened")
	assert_eq(DarkMist.light_clear(Vector3(120, 62, 100), lights, {}), 0.0)
	assert_true(DarkMist.light_clear(Vector3(150, 62, 100), lights, {}) > 0.9)
	assert_true(lamps.melts(Vector2i(104, 100)) and not lamps.melts(Vector2i(112, 100)))
	c.world_edit(old, TerrainGenerator.AIR)
	assert_true(lights.beacons.is_empty() and lamps.cells.is_empty() and not lamps.melts(Vector2i(104, 100)))
	var cold := ColdWatch.new()
	cold.world_seed = SEED
	var was := TerrainGenerator.version
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var spot := Vector3i(Hoarfell.camp_spot(SEED, 0).floor()) + Vector3i(0, 0, 0)
	cold._note(spot, BlockLibrary.BEACON_LAMP)
	assert_eq(cold.hearths.get(spot), BeaconLamps.WARM)
	TerrainGenerator.use_version(was)
	cold.free()
	lamps.free()
	c.free()


# --- The winch ------------------------------------------------------------------------------------------

func _sync(c: BuildingController, bodies: Dictionary, sent: Array, saved: Variant = null) -> SledSync:
	var s := SledSync.new()
	s.bodies = func() -> Dictionary: return bodies
	s.player_for = func(id: int) -> Node3D: return bodies.get(id)
	s.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	s.setup(c, 1, saved)
	host.add_child(s)
	s.set_process(false)
	s.set_physics_process(false)
	return s


func _put(s: SledSync, z: float) -> BoatSync.Boat:
	return s._add(Vector3(6.5, _height(floori(z)) + 1.0, z), 0.0)


func _until(s: SledSync, b: BoatSync.Boat, seconds: float) -> float:
	var t := 0.0
	while b.winch != null and t < seconds:
		s.tick(DT)
		t += DT
	return t


func test_the_winch_pulls_sleds_up() -> void:
	for cliff: int in [0, 7]:
		_cliff = cliff
		var c := _controller()
		c.edit_log.terrain_getter = _hill
		var w := Vector3i(6, TOP + 1, -2)
		c.world_edit(w, BlockLibrary.WINCH)
		var bodies := {1: Node3D.new(), A: Node3D.new()}
		for b: Node3D in bodies.values():
			host.add_child(b)
		(bodies[1] as Node3D).global_position = Vector3(8, TOP + 1, -2)
		(bodies[A] as Node3D).global_position = Vector3(6, _height(45) + 1, 45)
		var sent: Array = []
		var s := _sync(c, bodies, sent)
		assert_eq(s.handle_winch(1, w, 0), "winch_far", "no sled")
		assert_eq([s.handle_winch(1, 7, 500), s.handle_winch(A, w, 1000), s.handle_winch(1, w + Vector3i(1, 0, 0), 1500)], ["malformed", "too_far", "gone"])
		var a := _put(s, 45.0)
		assert_eq(s.handle_winch(1, w, 2000), "winched")
		assert_eq(sent.filter(func(m: Array) -> bool: return m[1] == &"sled_winched").back(), [0, &"sled_winched", [a.id, w]])
		var took := _until(s, a, 40.0)
		assert_true(took < 25.0 and a.motion.pos.distance_to(Vector3(6.5, TOP + 1, -1.5)) < 3.2, "cliff %d: %s after %.1f s" % [cliff, a.motion.pos, took])
		assert_true(absf(angle_difference(a.motion.yaw, PI)) < 0.3, "ready to go down: %.2f" % a.motion.yaw)
		for i in 60:
			s.tick(DT)
		assert_true(a.motion.at_rest(), "it stays up there")
		# Somebody at the bottom, on the front one of a train.
		s.receive_gone(a.id)
		a = _put(s, 45.0)
		var b := _put(s, 47.5)
		assert_eq(s.handle_hook(A, b.id, 3000), "hooked")
		assert_eq(s.handle_winch(A, null, 4000), "winch_far", "not on a sled")
		assert_eq(s.handle_use(A, b.id, 5000), "row")
		a.shown = a.net.duplicate()
		assert_eq(s.winch_near(A), w)
		assert_eq(s.handle_winch(A, null, 6000), "winched")
		assert_eq([s.winch_near(A), s.winch_word(A)], [null, "off"], "it pulls already")
		assert_eq(s.handle_winch(A, null, 6300), "winch_loose")
		assert_eq(s.winch_word(A), "up")
		assert_eq(s.handle_winch(A, null, 6600), "winched")
		for i in 120:
			s.tick(DT)
		assert_true(a.motion.pos.z < 40.0 and a.motion.pos.distance_to(b.motion.pos) < SledSync.ROPE + 1.5, "the train follows: %s %s" % [a.motion.pos, b.motion.pos])
		assert_eq(s.handle_winch(1, w, 7000), "winch_loose")
		assert_eq(s.handle_winch(1, w, 8000), "winched")
		_until(s, a, 40.0)
		assert_true(a.motion.pos.y > TOP and b.motion.pos.y > TOP - 3.0, "%s %s" % [a.motion.pos, b.motion.pos])
		# S lets go, and so does taking the winch away.
		s.receive_gone(b.id)
		s.receive_gone(a.id)
		a = _put(s, 45.0)
		assert_eq(s.handle_use(A, a.id, 9000), "out", "(off the one that is gone)") if s.is_riding(A) else null
		assert_eq(s.handle_use(A, a.id, 10000), "row")
		assert_eq(s.handle_winch(A, null, 11000), "winched")
		s.tick(DT)
		s.take_keys(A, -1.0, 0.0)
		s.tick(DT)
		assert_eq(a.winch, null)
		assert_eq(s.handle_winch(A, null, 12000), "winched")
		c.world_edit(w, TerrainGenerator.AIR)
		s.tick(DT)
		assert_eq(a.winch, null)
		assert_true(s.winches.is_empty())
		s.receive_winched(a.id, "x")
		s.receive_winched(99, null)
		assert_eq(a.winch, null)
		s.free()
		for body: Node3D in bodies.values():
			body.free()
		c.free()
	_cliff = 0
