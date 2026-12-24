extends "res://tests/base_test.gd"
## S7-13: waystones: naming them, tying a compass to them (per player), what the compass shows, and what is saved.

const SEED := 12345
const A := 2
const B := 3
const HOST_ID := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const A_ID := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
const B_ID := "cccccccccccccccccccccccccccccccc"
const CELL := Vector3i(40, 60, 40)


func _world() -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	var bodies := {}
	for peer: int in [1, A, B]:
		var b := Node3D.new()
		host.add_child(b)
		b.global_position = Vector3(CELL) + Vector3(1.5, 0, 0.5)
		bodies[peer] = b
		c.inventories[peer] = Inventory.new(reg)
	return {"c": c, "bodies": bodies, "sent": [], "reg": reg}


func _free(w: Dictionary) -> void:
	for b: Node3D in w.bodies.values():
		b.free()
	w.c.free()


func _stones(w: Dictionary, saved: Variant = null, host_mode: int = 1) -> WaystoneSync:
	var s := WaystoneSync.new()
	s.player_for = func(id: int) -> Node3D: return w.bodies.get(id)
	s.id_for = func(id: int) -> String: return {1: HOST_ID, A: A_ID, B: B_ID}.get(id, "")
	s.transport = func(peer: int, method: StringName, args: Array) -> void: w.sent.append([peer, method, args])
	host.add_child(s)
	s.setup(w.c, host_mode, saved)
	s.set_process(false)
	return s


func test_a_waystone_can_be_made_put_down_and_taken_up() -> void:
	var w := _world()
	assert_eq(w.reg.item_for_block(BlockLibrary.WAYSTONE), "waystone")
	assert_eq(BlockLibrary.item_block(BlockLibrary.WAYSTONE), BlockLibrary.WAYSTONE)
	assert_eq(BlockLibrary.placed(BlockLibrary.WAYSTONE, Vector3i(0, 0, 1)), BlockLibrary.WAYSTONE)
	assert_eq(BlockLibrary.boxes(BlockLibrary.WAYSTONE).size(), 3)
	assert_true(BlockLightData.load_file(w.reg).gives_light(BlockLibrary.WAYSTONE))
	_free(w)


func test_names_are_kind_short_and_seen_by_everyone() -> void:
	var w := _world()
	var s := _stones(w)
	assert_eq(s.handle_name(A, CELL, "Farm"), "gone")
	w.c.world_edit(CELL, BlockLibrary.WAYSTONE)
	assert_eq(s.title_of(CELL), Strings.t("compass.waystone"))
	assert_eq(s.handle_name(A, CELL, "  Our \n farm "), "")
	assert_eq(s.names, {CELL: "Our farm"})
	assert_true(w.sent.has([B, &"waystone_now", [CELL, "Our farm"]]))
	assert_eq(s.handle_name(B, CELL, "stupid"), "not_kind")
	assert_eq(s.title_of(CELL), "Our farm", "the old name stays")
	assert_true(w.sent.has([B, &"waystone_refused", ["not_kind"]]))
	assert_eq(s.handle_name(A, CELL, 5), "malformed")
	s.handle_name(A, CELL, "x".repeat(200))
	assert_eq(s.title_of(CELL).length(), WaystoneSync.MAX_LENGTH)
	w.bodies[A].global_position += Vector3(30, 0, 0)
	assert_eq(s.handle_name(A, CELL, "Far"), "too_far")
	s.free()
	_free(w)
	for why: String in WaystoneSync.ERRORS.values():
		assert_true(Strings.has(why))


func test_each_player_ties_their_own_compass() -> void:
	var w := _world()
	var s := _stones(w)
	w.c.world_edit(CELL, BlockLibrary.WAYSTONE)
	assert_eq(s.handle_tie(A, CELL, true), "")
	assert_eq(s.ties, {A_ID: [CELL] as Array[Vector3i]})
	assert_true(w.sent.has([A, &"waystone_ties", [[CELL]]]))
	assert_false(w.sent.any(func(m: Array) -> bool: return m[0] == B), "nobody else is told")
	assert_true(s.mine.is_empty(), "the host's own compass is not tied")
	assert_eq(s.handle_tie(1, CELL, true), "")
	assert_eq(s.mine, [CELL] as Array[Vector3i])
	w.bodies[A].global_position += Vector3(500, 0, 0)
	assert_eq(s.handle_tie(A, CELL, false), "", "it is let go of from anywhere")
	assert_false(s.ties.has(A_ID))
	assert_eq(s.handle_tie(A, CELL, true), "too_far")
	assert_eq(s.handle_tie(A, "x", true), "malformed")
	assert_eq(s.handle_tie(99, CELL, true), "malformed", "nobody we know")
	s.free()
	_free(w)


func test_a_compass_holds_five() -> void:
	var w := _world()
	var s := _stones(w)
	for i in WaystoneSync.MAX_TIES + 1:
		w.c.world_edit(CELL + Vector3i(0, i, 0), BlockLibrary.WAYSTONE)
		w.bodies[A].global_position = Vector3(CELL) + Vector3(1.5, i, 0.5)
		assert_eq(s.handle_tie(A, CELL + Vector3i(0, i, 0), true), "" if i < WaystoneSync.MAX_TIES else "too_many_ties")
	s.handle_tie(A, CELL, false)
	assert_eq(s.handle_tie(A, CELL + Vector3i(0, WaystoneSync.MAX_TIES, 0), true), "", "one let go of makes room")
	s.free()
	_free(w)


func test_a_broken_waystone_lets_every_compass_go() -> void:
	var w := _world()
	var s := _stones(w)
	w.c.world_edit(CELL, BlockLibrary.WAYSTONE)
	s.handle_name(A, CELL, "Farm")
	s.handle_tie(A, CELL, true)
	s.handle_tie(1, CELL, true)
	w.sent.clear()
	w.c.world_edit(CELL, TerrainGenerator.AIR)
	assert_true(s.names.is_empty() and s.ties.is_empty() and s.mine.is_empty())
	assert_true(w.sent.has([A, &"waystone_ties", [[]]]))
	s.free()
	_free(w)


func test_names_and_ties_are_saved() -> void:
	var w := _world()
	var s := _stones(w)
	w.c.world_edit(CELL, BlockLibrary.WAYSTONE)
	s.handle_name(A, CELL, "Farm")
	s.handle_tie(A, CELL, true)
	s.handle_tie(1, CELL, true)
	var saved: Variant = JSON.parse_string(JSON.stringify(s.to_save()))
	var again := _stones(w, saved)
	assert_eq([again.names, again.ties, again.mine], [s.names, s.ties, s.mine])
	for odd: Variant in [null, 3, {}, {"names": 1, "ties": 2}, {"names": [4, {"pos": [1], "text": "x"}, {"pos": [0, 0, 0], "text": "no stone"}],
			"ties": {"short": [[40, 60, 40]], A_ID: [[0, 0, 0], "x", [1, "a", 2]], B_ID: 7}}]:
		var o := _stones(w, odd)
		assert_true(o.names.is_empty() and o.ties.is_empty() and o.mine.is_empty())
		o.free()
	s.free()
	again.free()
	_free(w)
	var r := WorldSave.migrate({"format_version": 32})
	assert_eq([r.envelope.format_version, r.envelope.waystones], [WorldSave.FORMAT_VERSION, {}])


func test_a_guest_hears_only_what_makes_sense() -> void:
	var w := _world()
	var s := _stones(w, null, 0)
	assert_true(w.sent.has([1, &"req_waystones", []]))
	s.receive_all([[CELL, "Farm"], 3, ["x", "y"], [CELL]])
	assert_eq(s.names, {CELL: "Farm"})
	s.receive_ties([CELL, "odd"])
	assert_eq(s.mine, [CELL] as Array[Vector3i])
	s.receive_ties("odd")
	assert_eq(s.mine, [CELL] as Array[Vector3i])
	s.receive_one(CELL, "")
	assert_true(s.names.is_empty())
	s.free()
	_free(w)


func test_the_compass_shows_the_stones_it_is_tied_to() -> void:
	var w := _world()
	var s := _stones(w)
	w.c.world_edit(CELL, BlockLibrary.WAYSTONE)
	s.handle_tie(1, CELL, true)
	var bar := CompassBar.new()
	bar.sync = CompassSync.new()
	bar.waystones = s
	var south := Vector3(CELL) + Vector3(0.5, 0, 100.5)
	var ours := func(m: Dictionary) -> bool: return m.kind == "waystone"
	var ahead: Array = bar.marks(south, Vector3.FORWARD).filter(ours)
	assert_eq(ahead.size(), 1)
	assert_true(ahead[0].near and absf(ahead[0].at) < 0.01)
	assert_eq(ahead[0].text, Strings.t("compass.waystone_far", {"name": Strings.t("compass.waystone"), "distance": 100}))
	s.handle_name(1, CELL, "Farm")
	assert_true(bar.marks(south, Vector3.FORWARD).filter(ours)[0].text.begins_with("Farm"))
	assert_true(bar.marks(south, Vector3.BACK).filter(ours).is_empty(), "not behind you")
	s.handle_tie(1, CELL, false)
	assert_true(bar.marks(south, Vector3.FORWARD).filter(ours).is_empty())
	bar.sync.free()
	bar.free()
	s.free()
	_free(w)
