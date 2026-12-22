extends "res://tests/base_test.gd"
## Coming back where you left off (PlaceSync): remembering, saving, rejoining, and safe spots.

const ALICE := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const BOB := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"


## A host with flat ground up to y 30 and `blocks` (Vector3i -> id) on top of it.
func _sync(sent: Array, blocks: Dictionary = {}) -> PlaceSync:
	var s := PlaceSync.new()
	s.setup(1)
	s.players_info = func() -> Dictionary: return {1: {"name": "Ada", "id": ALICE}, 7: {"name": "Bo", "id": BOB}}
	s.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	s.block_at = func(c: Vector3i) -> int:
		return blocks.get(c, TerrainGenerator.STONE if c.y <= 30 else TerrainGenerator.AIR)
	return s


func test_you_come_back_where_you_left_off() -> void:
	var sent: Array = []
	var s := _sync(sent)
	s.remember(1, Vector3(300.5, 31, -80.2), 1.5)
	s.remember(7, Vector3(-9.5, 31, 40.5), -2.0)
	s.remember(99, Vector3.ZERO, 0.0)
	var env := WorldSave.build_envelope(WorldEditLog.new())
	env["places"] = s.to_save()
	var back := _sync(sent)
	back.load_saved(JSON.parse_string(JSON.stringify(env)).places)
	assert_eq(back.places.size(), 2, "an unknown peer is not kept")
	var heard: Array = []
	back.place_known.connect(func(at: Variant, yaw: float) -> void: heard.append([at, yaw]))
	back.request()
	assert_eq(heard.size(), 1)
	assert_true((heard[0][0] as Vector3).is_equal_approx(Vector3(300.5, 31.05, -80.2)), "the host itself: %s" % str(heard))
	assert_near(heard[0][1], 1.5)
	back.handle_request(7)
	assert_eq(sent[-1][1], &"place_is")
	assert_true((sent[-1][2][0] as Vector3).is_equal_approx(Vector3(-9.5, 31.05, 40.5)), "and a guest")
	s.free()
	back.free()


func test_someone_new_starts_at_the_spawn() -> void:
	var sent: Array = []
	var s := _sync(sent)
	s.handle_request(7)
	assert_eq(sent, [[7, &"place_is", [null, 0.0]]])
	var heard: Array = []
	s.place_known.connect(func(at: Variant, _yaw: float) -> void: heard.append(at))
	s.request()
	s.receive_place("nonsense", 0.0)
	s.receive_place(Vector3(INF, 0, 0), 0.0)
	assert_eq(heard, [null, null, null])
	s.free()


func test_a_joining_body_at_the_spawn_does_not_overwrite_the_saved_place() -> void:
	var sent: Array = []
	var s := _sync(sent)
	var body := Node3D.new()
	host.add_child(body)
	body.global_position = Vector3(0.5, 31, 0.5)  # the spawn
	s.player_for = func(peer: int) -> Node3D: return body if peer == 7 else null
	s.places[BOB] = {"pos": Vector3(200, 31, 200), "yaw": 0.0}
	s.tick(5.0)
	assert_eq(s.places[BOB].pos, Vector3(200, 31, 200), "not placed yet")
	s.handle_placed(7)
	s.tick(1.0)
	assert_eq(s.places[BOB].pos, Vector3(200, 31, 200), "their move may still be on its way")
	body.global_position = Vector3(201, 31, 200)
	s.tick(1.0)
	assert_eq(s.places[BOB].pos, Vector3(201, 31, 200), "followed from here on")
	s.handle_request(7)
	body.global_position = Vector3(0.5, 31, 0.5)
	s.tick(9.0)
	assert_eq(s.places[BOB].pos, Vector3(201, 31, 200), "back again: left alone until placed")
	body.free()
	s.free()


func test_the_spot_is_safe() -> void:
	var sent: Array = []
	var s := _sync(sent)
	assert_true((s.safe_spot(Vector3(4.5, 30.99999, 4.5)) as Vector3).is_equal_approx(Vector3(4.5, 31.04999, 4.5)), "standing: there, a touch above the ground")
	assert_near((s.safe_spot(Vector3(4.5, 90, 4.5)) as Vector3).y, 31.05, 0.001, "gliding: the ground below")
	s.free()
	s = _sync(sent, {Vector3i(4, 31, 4): TerrainGenerator.STONE, Vector3i(4, 32, 4): TerrainGenerator.STONE, Vector3i(4, 34, 4): TerrainGenerator.STONE,
		Vector3i(9, 30, 9): TerrainGenerator.WATER, Vector3i(9, 29, 9): TerrainGenerator.WATER})
	assert_near((s.safe_spot(Vector3(4.5, 31, 4.5)) as Vector3).y, 35.05, 0.001, "built over: up to where there is room to stand")
	assert_near((s.safe_spot(Vector3(9.5, 60, 9.5)) as Vector3).y, 30.05, 0.001, "over water: at its surface, not its bed")
	s.free()
	s = _sync(sent)
	s.block_at = func(_c: Vector3i) -> int: return TerrainGenerator.AIR
	assert_eq(s.safe_spot(Vector3(0, 50, 0)), null, "dug right through: the spawn instead")
	s.free()


func test_older_saves_and_bad_data() -> void:
	var m := WorldSave.migrate({"format_version": 11, "saved_unix": 0, "world": {}})
	assert_true(m.ok)
	assert_eq(m.envelope.places, {}, "everyone starts at the spawn once more")
	var sent: Array = []
	var s := _sync(sent)
	s.load_saved({"nope": [1, 2, 3, 0], ALICE: [1, 2, 3], BOB: [1, "x", 3, 0]})
	assert_eq(s.places, {})
	s.load_saved(null)
	assert_eq(s.places, {})
	s.free()
