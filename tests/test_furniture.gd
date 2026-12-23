extends "res://tests/base_test.gd"
## S6-8: furniture: every way it faces, chairs to sit on, signs to write on, and what of it is saved.

const SEED := 12345
const A := 2
const B := 3


func _world() -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	var y := TerrainGenerator.height_at(SEED, 40, 40) + 1
	var cell := Vector3i(40, y, 40)
	for dx in range(-3, 4):  # a floor with room over it
		for dz in range(-3, 4):
			c.world_edit(cell + Vector3i(dx, -1, dz), BlockLibrary.PLANKS)
			for up in 3:
				if c.block_at(cell + Vector3i(dx, up, dz)) != TerrainGenerator.AIR:
					c.world_edit(cell + Vector3i(dx, up, dz), TerrainGenerator.AIR)
	var bodies := {}
	for peer in [A, B]:
		var b := Node3D.new()
		host.add_child(b)
		b.global_position = Vector3(cell) + Vector3(1.5, 0, 0.5)
		bodies[peer] = b
		c.inventories[peer] = Inventory.new(reg)
	return {"c": c, "cell": cell, "bodies": bodies, "sent": []}


func _free(w: Dictionary) -> void:
	for b: Node3D in w.bodies.values():
		b.free()
	w.c.free()


func _seats(w: Dictionary) -> SeatSync:
	var s := SeatSync.new()
	s.player_for = func(id: int) -> Node3D: return w.bodies.get(id)
	s.transport = func(peer: int, method: StringName, args: Array) -> void: w.sent.append([peer, method, args])
	host.add_child(s)
	s.setup(w.c, 1)
	s.set_process(false)
	return s


func _signs(w: Dictionary, saved: Variant = null) -> SignSync:
	var s := SignSync.new()
	s.player_for = func(id: int) -> Node3D: return w.bodies.get(id)
	s.transport = func(peer: int, method: StringName, args: Array) -> void: w.sent.append([peer, method, args])
	host.add_child(s)
	s.setup(w.c, 1, saved)
	s.set_process(false)
	return s


func test_furniture_faces_the_player_and_breaks_back_into_its_item() -> void:
	for item: int in [BlockLibrary.CHAIR, BlockLibrary.ARMCHAIR, BlockLibrary.BOOKSHELF, BlockLibrary.SIGN]:
		for i in 4:
			var id := BlockLibrary.placed(item, BlockLibrary.DIRS[i])
			assert_eq([id, BlockLibrary.item_block(id), BlockLibrary.way_of(id)], [item + i, item, i])
			for box in BlockLibrary.boxes(id):
				assert_true(AABB(Vector3.ZERO, Vector3.ONE).grow(0.001).encloses(box), "%d stays in its cell: %s" % [id, box])
	assert_eq(BlockLibrary.item_block(BlockLibrary.WALL_SIGN + 2), BlockLibrary.SIGN)
	assert_true(BuildingController.is_solid(BlockLibrary.TABLE), "a torch stands on a table")
	assert_false(BuildingController.is_solid(BlockLibrary.CHAIR))


func test_a_sign_hangs_on_a_wall_or_stands_on_its_post() -> void:
	var w := _world()
	var c: BuildingController = w.c
	var cell: Vector3i = w.cell
	var inv: Inventory = c.inventories[A]
	inv.add("sign", 2)
	c.world_edit(cell + Vector3i(0, 0, -1), BlockLibrary.PLANKS)
	var eye := Vector3(cell) + Vector3(0.5, 1.5, 3.0)  # looking towards -z
	assert_true(c.host_edit(A, cell, BlockLibrary.SIGN, eye, inv).ok)
	assert_eq(BlockLibrary.run_start(c.block_at(cell)), BlockLibrary.WALL_SIGN)
	assert_true(c.host_edit(A, cell + Vector3i(2, 0, 0), BlockLibrary.SIGN, eye + Vector3(2, 0, 0), inv).ok)
	assert_eq(BlockLibrary.run_start(c.block_at(cell + Vector3i(2, 0, 0))), BlockLibrary.SIGN)
	for id: int in [c.block_at(cell), c.block_at(cell + Vector3i(2, 0, 0))]:
		assert_true(SignSync.label_at(cell, id).basis.z.is_equal_approx(Vector3(0, 0, 1)), "it is read from where the player stood")
	_free(w)


func test_one_to_a_chair_and_up_again() -> void:
	var w := _world()
	var s := _seats(w)
	var cell: Vector3i = w.cell
	assert_eq(s.handle_sit(A, cell), "gone", "no chair")
	w.c.world_edit(cell, BlockLibrary.CHAIR + 1)
	assert_eq(s.handle_sit(A, "here"), "malformed")
	assert_eq(s.handle_sit(A, cell), "")
	assert_eq(s.handle_sit(B, cell), "taken")
	assert_eq(w.sent.filter(func(m: Array) -> bool: return m[1] == &"seats_now").back()[2], [[[A, cell]]])
	assert_eq(s.stand_at(cell, Vector3.ZERO), Vector3(cell) + Vector3(1.5, 0.05, 0.5), "in front of it")
	s.handle_rise(A)
	assert_true(s.seats.is_empty())
	w.bodies[B].global_position += Vector3(20, 0, 0)
	assert_eq(s.handle_sit(B, cell), "too_far")
	s.busy = func(_peer: int) -> bool: return true
	assert_eq(s.handle_sit(A, cell), "busy")
	s.busy = Callable()
	s.handle_sit(A, cell)
	w.c.world_edit(cell, TerrainGenerator.AIR)
	s._process(1.0)
	assert_true(s.seats.is_empty(), "the chair is gone: up they get")
	s.receive_seats([[A, cell], ["x", 3], 7, [B]])
	assert_eq(s.seats, {A: cell})
	s.receive_seats("odd")
	assert_eq(s.seats, {A: cell})
	s.free()
	_free(w)


func test_signs_are_kind_short_shared_and_saved() -> void:
	var w := _world()
	var s := _signs(w)
	var cell: Vector3i = w.cell
	assert_eq(s.handle_write(A, cell, "Hello"), "gone")
	w.c.world_edit(cell, BlockLibrary.SIGN)
	assert_eq(s.handle_write(A, cell, "  Pet \n house  "), "")
	assert_eq(s.words, {cell: "Pet house"})
	assert_true(w.sent.has([B, &"sign_now", [cell, "Pet house"]]))
	assert_eq(s.handle_write(B, cell, "stupid"), "not_kind")
	assert_eq(s.words[cell], "Pet house", "the old words stay")
	assert_true(w.sent.has([B, &"sign_refused", ["not_kind"]]))
	assert_eq(s.handle_write(A, cell, 5), "malformed")
	assert_eq(SignSync.tidy("x".repeat(500)).length(), SignSync.MAX_LENGTH)
	var saved: Variant = JSON.parse_string(JSON.stringify(s.to_save()))
	var again := _signs(w, saved)
	assert_eq(again.words, {cell: "Pet house"})
	var odd := _signs(w, [3, {"pos": [1, 2]}, {"pos": [1, "a", 3], "text": "x"}, {"pos": [0, 0, 0], "text": "no sign here"}])
	assert_true(odd.words.is_empty())
	assert_eq(s.handle_write(A, cell, ""), "", "wiped clean")
	assert_true(s.words.is_empty())
	s.handle_write(A, cell, "Again")
	w.c.world_edit(cell, TerrainGenerator.AIR)
	assert_true(s.words.is_empty(), "its words go with it")
	for x: SignSync in [s, again, odd]:
		x.free()
	_free(w)
	for why: String in SignSync.ERRORS.values():
		assert_true(Strings.has(why))


func test_older_worlds_open_without_signs() -> void:
	var r := WorldSave.migrate({"format_version": 23})
	assert_eq([r.envelope.format_version, r.envelope.signs, r.envelope.villages], [WorldSave.FORMAT_VERSION, [], {}])
