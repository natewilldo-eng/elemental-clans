extends "res://tests/base_test.gd"
## S20-2: the map: what has been seen (shared, saved), how the land is drawn, flags, and the window.

const SEED := 12345
const HOST_ID := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const A_ID := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"


func _world() -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	var body := Node3D.new()
	host.add_child(body)
	var w := {"c": c, "body": body, "sent": []}
	w.s = _sync(w, 1)
	return w


func _sync(w: Dictionary, host_mode: int) -> MapSync:
	var s := MapSync.new()
	s.id_for = func(id: int) -> String: return {1: HOST_ID, 2: A_ID}.get(id, "")
	s.bodies = func() -> Dictionary: return {2: w.body}
	s.transport = func(peer: int, method: StringName, args: Array) -> void: w.sent.append([peer, method, args])
	host.add_child(s)
	s.setup(w.c, SEED, host_mode)
	return s


func _free(w: Dictionary) -> void:
	w.s.free()
	w.body.free()
	w.c.free()


func test_squares_that_are_seen() -> void:
	var seen := {}
	for at: Vector2 in [Vector2(5, 5), Vector2(-700, 300), Vector2(250, -250)]:
		assert_false(MapDrawing.has_seen(seen, MapDrawing.cell_of(at)))
		var tiles := MapDrawing.see(seen, at, 88.0)
		assert_true(tiles.has(MapDrawing.tile_of(at)))
		assert_true(MapDrawing.has_seen(seen, MapDrawing.cell_of(at)))
		assert_true(MapDrawing.has_seen(seen, MapDrawing.cell_of(at + Vector2(60, 0))) and MapDrawing.has_seen(seen, MapDrawing.cell_of(at + Vector2(0, -60))))
		assert_false(MapDrawing.has_seen(seen, MapDrawing.cell_of(at + Vector2(160, 0))) or MapDrawing.has_seen(seen, MapDrawing.cell_of(at + Vector2(0, 160))))
		assert_true(MapDrawing.see(seen, at, 88.0).is_empty(), "nothing new")
	# The last square of a tile is the sign bit of its number.
	var one := {}
	MapDrawing.see(one, Vector2(240, 240), 5.0)
	assert_eq(one, {Vector2i.ZERO: 1 << 63})
	assert_true(MapDrawing.has_seen(one, Vector2i(7, 7)) and not MapDrawing.has_seen(one, Vector2i(6, 7)))


func test_how_far_one_sees() -> void:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var ground := float(TerrainGenerator.height_at(SEED, 0, 0))
	assert_eq(MapSync.sight_from(SEED, Vector3(0, ground + 1, 0)), MapSync.SIGHT)
	assert_true(MapSync.sight_from(SEED, Vector3(0, ground + 60, 0)) > MapSync.SIGHT + 40.0)
	assert_eq(MapSync.sight_from(SEED, Vector3(0, 319, 0)), MapSync.FAR_SIGHT)
	assert_eq(MapSync.sight_from(SEED, Vector3(0, ground - 12, 0)), MapSync.BELOW_SIGHT)


func test_the_host_marks_and_tells_and_saves() -> void:
	var w := _world()
	var s: MapSync = w.s
	w.body.global_position = Vector3(-300, 45, 90)
	s.check()
	assert_true(w.sent.is_empty(), "nobody asked yet")
	s.handle_request(2)
	assert_eq([w.sent[0][1], w.sent[1][1], w.sent[1][2]], [&"map_all", &"map_flag", [null]])
	var guest := _sync(w, 0)
	guest.receive(w.sent[0][2][0], true)
	assert_eq(guest.seen, s.seen)
	w.sent.clear()
	s.check()
	assert_true(w.sent.is_empty(), "standing still")
	w.body.global_position = Vector3(-100, 45, 90)
	s.check()
	assert_eq(w.sent.size(), 1)
	guest.receive(w.sent[0][2][0], false)
	assert_eq(guest.seen, s.seen)
	guest.receive([[1, 2], "x", null, [1, 2, "3"]], false)
	guest.receive("nonsense", true)
	assert_eq(guest.seen, s.seen, "malformed news is left out")
	guest.free()
	# Saved, through JSON, bit by bit.
	assert_true(s.handle_flag(2, Vector2(40.5, -7)))
	s.seen[Vector2i(9, -9)] = 1 << 63
	s.seen[Vector2i(9, -8)] = -1
	var saved: Variant = JSON.parse_string(JSON.stringify(s.to_save()))
	var again := _sync(w, 1)
	again.load_saved(saved)
	assert_eq([again.seen, again.flags], [s.seen, s.flags])
	again.load_saved({"seen": {"1": "0000000000000001", "1,2": "zz", "3,4": 5, "5,6": "0000000000000001"}, "flags": {A_ID: ["x", 1], "bad": [1, 2]}})
	assert_eq([again.seen, again.flags], [{Vector2i(5, 6): 1}, {}])
	again.load_saved(null)
	assert_true(again.seen.is_empty())
	again.free()
	_free(w)


func test_flags_belong_to_their_player() -> void:
	var w := _world()
	var s: MapSync = w.s
	assert_true(s.handle_flag(2, Vector2(10, 20)))
	assert_eq([s.flag, w.sent], [null, [[2, &"map_flag", [Vector2(10, 20)]]]])
	for bad: Variant in ["x", Vector2(INF, 0), Vector2(1e7, 0), 5]:
		assert_false(s.handle_flag(2, bad), str(bad))
	assert_false(s.handle_flag(9, Vector2.ZERO), "nobody we know")
	s.request_flag(Vector2(1, 2))
	assert_eq(s.flag, Vector2(1, 2))
	s.request_flag(null)
	assert_eq([s.flag, s.flags], [null, {A_ID: Vector2(10, 20)}])
	_free(w)


func test_an_older_world_starts_with_what_was_found_and_built() -> void:
	var w := _world()
	var c: BuildingController = w.c
	for i in 20:
		c.edit_log.request_edit(1, Vector3i(500 + i, 60, 500), TerrainGenerator.STONE)
	c.edit_log.request_edit(1, Vector3i(-900, 60, 0), TerrainGenerator.STONE)
	w.s.remember([Vector2(-300, 0)])
	var known := func(x: int, z: int) -> bool: return MapDrawing.has_seen(w.s.seen, MapDrawing.cell_of(Vector2(x, z)))
	assert_eq([known.call(-300, 0), known.call(505, 500), known.call(-900, 0), known.call(0, 0)], [true, true, false, false])
	_free(w)


func test_the_land_is_drawn_and_meets_at_the_edges() -> void:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var tint := BiomeTint.new(SEED)
	var n := MapDrawing.SIDE
	var a := MapDrawing.land(SEED, Vector2i(0, 0), tint)
	var b := MapDrawing.land(SEED, Vector2i(1, 0), tint)
	assert_eq(a.get_size(), Vector2i(n + 2, n + 2))
	var same := 0
	for j in range(1, n + 1):
		if a.get_pixel(n, j).is_equal_approx(b.get_pixel(0, j)):
			same += 1
	assert_true(same > n * 0.8, "the pixel past an edge is the neighbour's (but for its trees): %d" % same)
	# Only what has been seen shows.
	var seen := {}
	MapDrawing.see(seen, Vector2(128, 128), 60.0)
	var v := MapDrawing.veiled(a, Vector2i.ZERO, seen)
	assert_eq([v.get_pixel(33, 33).a, v.get_pixel(1, 1).a, v.get_pixel(64, 64).a], [1.0, 0.0, 0.0])
	assert_eq(a.get_pixel(1, 1).a, 1.0, "the land itself is left as it is")


func test_what_is_built_shows_from_above() -> void:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var edits := {}
	var top := TerrainGenerator.height_at(SEED, 5, 5)
	edits[Vector3i(5, top + 3, 5)] = TerrainGenerator.STONE
	edits[Vector3i(6, top - 9, 5)] = TerrainGenerator.STONE  # (in a mine)
	edits[Vector3i(7, top + 3, 5)] = TerrainGenerator.AIR
	edits[Vector3i(-1, 200, -1)] = TerrainGenerator.STONE
	assert_true(MapDrawing.built(SEED, edits, {}).is_empty(), "nobody has been there")
	var out := MapDrawing.built(SEED, edits, {Vector2i.ZERO: 1, Vector2i(-1, -1): 1 << 63})
	assert_eq(out.size(), 2)
	var img: Image = out[Vector2i.ZERO]
	assert_eq([img.get_pixel(5, 5).a, img.get_pixel(6, 5).a, img.get_pixel(7, 5).a], [1.0, 0.0, 0.0])
	assert_eq((out[Vector2i(-1, -1)] as Image).get_pixel(255, 255).a, 1.0)


func test_the_window_moves_and_zooms() -> void:
	var w := _world()
	w.s.is_host = true
	var compass := CompassSync.new()
	host.add_child(compass)
	compass.home = Vector3(500, 30, -20)
	var players := Node3D.new()
	host.add_child(players)
	var bar := CompassBar.new()
	host.add_child(bar)
	bar.setup(compass, players, func() -> Camera3D: return null)
	var p := MapPanel.new()
	host.add_child(p)
	p.setup(w.s, bar, func() -> Variant: return w.body)
	p.folder = ""
	w.body.global_position = Vector3(100, 40, 60)
	p.set_open(true)
	assert_true(p.is_open())
	assert_eq(p.middle, Vector2(100, 60))
	var at := p.place_at(Vector2(30, 40))
	assert_true(p.on_view(at).distance_to(Vector2(30, 40)) < 0.01)
	p.change_zoom(1, Vector2(30, 40) - p._view.size / 2.0)
	assert_true(p.place_at(Vector2(30, 40)).distance_to(at) < 0.01, "what the mouse is on stays there")
	for i in 30:
		p.change_zoom(-1)
	assert_eq(p.zoom, 0)
	p.to_home()
	assert_eq(p.middle, Vector2(500, -20))
	p.put_flag(Vector2(50, 50))
	var kinds: Array = p.marks().map(func(m: Dictionary) -> String: return m.kind)
	assert_true(kinds.has("home") and kinds.has("flag"), str(kinds))
	p.put_flag(Vector2(52, 50))
	assert_eq(w.s.flag, null, "a click on it takes it away")
	p.set_open(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for n: Node in [p, bar, players, compass]:
		n.free()
	_free(w)
