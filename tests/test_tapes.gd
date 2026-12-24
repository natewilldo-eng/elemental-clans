extends "res://tests/base_test.gd"
## S7-6: cassette tapes and tape players: what is on each tape, recording and copying, that no tape is ever lost, that
## everyone hears the same, and that a player's own music keeps quiet meanwhile.

const A := 2
const B := 3
const CELL := Vector3i(3, 60, 3)


func _world(saved: Variant = null) -> Dictionary:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(12345, reg, Inventory.new(reg))
	host.add_child(c)
	c.world_edit(CELL, BlockLibrary.TAPE_PLAYER)
	var body := Node3D.new()
	host.add_child(body)
	body.global_position = Vector3(CELL) + Vector3(2, 0, 0)
	for peer: int in [A, B]:
		c.inventories[peer] = Inventory.new(reg)
	var w := {"c": c, "body": body, "sent": [], "season": false, "reg": reg}
	var t := TapeSync.new()
	t.transport = func(peer: int, m: StringName, a: Array) -> void: w.sent.append([peer, m, a])
	t.player_for = func(_peer: int) -> Node3D: return body
	t.christmas = func() -> bool: return w.season
	host.add_child(t)
	t.set_process(false)
	t.setup(c, 1, saved)
	w["t"] = t
	return w


func _free(w: Dictionary) -> void:
	for n: String in ["t", "body", "c"]:
		w[n].free()


func test_every_piece_has_its_tape() -> void:
	var reg := ItemRegistry.load_file()
	for piece: String in MusicPlayer.pieces() + MusicPlayer.carols():
		var item := Tapes.with(piece)
		assert_true(reg.has_item(item), piece)
		assert_true(reg.display_name(item).ends_with(Tapes.title(item)), item)
		assert_true(ItemIcons.image_for(item, reg) != null)
	assert_eq(Tapes.all().size(), MusicPlayer.pieces().size() + MusicPlayer.carols().size())
	var crafter := Crafter.load_file(reg)
	for item: String in Tapes.all():
		assert_eq(crafter.recipes.has(item), MusicMaker.CAROLS.has(Tapes.piece_of(item)), "carols are made, the others recorded")


func test_a_tape_goes_in_plays_stops_and_comes_out() -> void:
	var w := _world()
	var t: TapeSync = w.t
	var inv: Inventory = w.c.inventories[A]
	assert_eq(t.handle_use(A, CELL, 0, ""), "empty")
	inv.add("tape_joy", 1)
	assert_eq(t.handle_use(A, CELL, 0, ""), "playing")
	assert_true(t.is_playing(CELL) and inv.count("tape_joy") == 0)
	assert_true(w.sent.any(func(m: Array) -> bool: return m[0] == B and m[1] == &"tape_now" and m[2] == [CELL, "tape_joy", 0.0]), "everyone hears of it")
	assert_eq(w.c.keep_block.call(CELL), "tape_inside", "it is not broken with a tape in it")
	# Another tape: the one inside comes back.
	inv.add("tape_lamplight", 1)
	assert_eq(t.handle_use(A, CELL, 0, ""), "playing")
	assert_eq([t.tape_at(CELL), inv.count("tape_joy"), inv.count("tape_lamplight")], ["tape_lamplight", 1, 0])
	inv.remove("tape_joy", 1)
	assert_eq(t.handle_use(A, CELL, 0, ""), "stopped")
	assert_true(t.tape_at(CELL) != "" and not t.is_playing(CELL))
	# No room: it stays where it is.
	inv.add("dirt", 64 * inv.slot_count())
	assert_eq(t.handle_use(A, CELL, 0, ""), "no_space")
	assert_eq(t.tape_at(CELL), "tape_lamplight")
	inv.remove("dirt", 64)
	assert_eq(t.handle_use(A, CELL, 0, ""), "taken")
	assert_eq([t.tape_at(CELL), inv.count("tape_lamplight"), w.c.keep_block.call(CELL)], ["", 1, ""])
	for odd: Array in [[3, 0, ""], [CELL, 99, ""], [CELL, "0", ""], [CELL, 0, null]]:
		assert_eq(t.handle_use(A, odd[0], odd[1], odd[2]), "malformed")
	assert_eq(t.handle_use(A, CELL + Vector3i.UP, 0, ""), "gone")
	w.body.global_position += Vector3(20, 0, 0)
	assert_eq(t.handle_use(A, CELL, 0, ""), "too_far")
	_free(w)


func test_a_blank_tape_records_what_is_heard_or_copies() -> void:
	var w := _world()
	var t: TapeSync = w.t
	var inv: Inventory = w.c.inventories[A]
	inv.add(Tapes.BLANK, 4)
	assert_eq(t.handle_use(A, CELL, 0, ""), "nothing_heard")
	assert_eq(t.handle_use(A, CELL, 0, "a hit from the radio"), "nothing_heard")
	assert_eq(t.handle_use(A, CELL, 0, "silent_night"), "nothing_heard", "nobody hears carols in July")
	assert_eq(inv.count(Tapes.BLANK), 4)
	assert_eq(t.handle_use(A, CELL, 0, "old_garden"), "recorded")
	w.season = true
	assert_eq(t.handle_use(A, CELL, 0, "silent_night"), "recorded")
	assert_eq([inv.count(Tapes.BLANK), inv.count("tape_old_garden"), inv.count("tape_silent_night")], [2, 1, 1])
	t.change(CELL, "tape_joy", 0.0)
	assert_eq(t.handle_use(A, CELL, 0, "old_garden"), "copied")
	assert_eq([t.tape_at(CELL), inv.count("tape_joy"), inv.count(Tapes.BLANK)], ["tape_joy", 1, 1])
	_free(w)


func test_saved_and_the_same_for_a_guest() -> void:
	var w := _world()
	w.t.change(CELL, "tape_faithful", 12.0)
	assert_near(w.t.seconds_of(CELL), 12.0, 0.5)
	var kept: Variant = JSON.parse_string(JSON.stringify(w.t.to_save()))
	var odd: Array = [3, {"pos": [0, 0, 0], "tape": "tape_joy"}, {"pos": [1, "x"], "tape": "tape_joy"}, {"pos": [3, 60, 3], "tape": "planks"}]
	var again := _world(odd + kept)
	assert_eq([again.t.players.keys(), again.t.tape_at(CELL), again.t.is_playing(CELL)], [[CELL], "tape_faithful", true])
	var g := TapeSync.new()
	g.transport = func(_p: int, _m: StringName, _a: Array) -> void: pass
	host.add_child(g)
	g.set_process(false)
	g.setup(w.c, 0)
	g.receive_all([[CELL, "tape_faithful", 30.0], 5, [1, 2], [CELL + Vector3i.UP, "planks", 0.0], [CELL + Vector3i.UP, "tape_joy", NAN]])
	assert_eq(g.players.keys(), [CELL])
	assert_near(g.seconds_of(CELL), 30.0, 0.5, "from the same place in the music")
	assert_eq(w.c.world_edit(CELL, TerrainGenerator.AIR).error, "tape_inside")
	w.t.change(CELL, "", -1.0)
	w.c.world_edit(CELL, TerrainGenerator.AIR)
	assert_true(g.players.is_empty() and w.t.players.is_empty(), "gone with its player")
	g.free()
	_free(again)
	_free(w)


func test_it_is_heard_near_it_and_other_music_waits() -> void:
	var w := _world()
	var t: TapeSync = w.t
	var m := MusicPlayer.new()
	host.add_child(m)
	m.set_process(false)
	m.volume = 0.5
	t.music = m
	t.change(CELL, "tape_deck_the_halls", 5.0)
	t.listen(Vector3(CELL) + Vector3(100, 0, 0))
	assert_true(t._sounds.is_empty() and not m.hushed)
	t.listen(Vector3(CELL) + Vector3(5, 0, 0))
	assert_true(t._sounds.size() == 1 and m.hushed)
	m._process(1000.0)
	assert_eq(m.playing, "", "nothing begins meanwhile")
	t.change(CELL, "tape_deck_the_halls", -1.0)
	t.listen(Vector3(CELL))
	assert_true(t._sounds.is_empty() and not m.hushed)
	assert_eq([TapeSync.place_in(5.0, 60.0), TapeSync.place_in(61.0, 60.0), TapeSync.place_in(66.0, 60.0)], [5.0, -1.0, 2.0], "again and again")
	m.free()
	_free(w)


func test_what_the_prompt_and_messages_say() -> void:
	var w := _world()
	var t: TapeSync = w.t
	var said: Array = []
	t.told.connect(func(text: String) -> void: said.append(text))
	for held: String in ["", "tape_joy", Tapes.BLANK]:
		for state: Array in [["", -1.0], ["tape_joy", 1.0], ["tape_joy", -1.0]]:
			t.change(CELL, state[0], state[1])
			var words := t.prompt_for(CELL, held)
			assert_true(words != "" and not words.contains("{") and not words.contains("tape."), words)
	for what: String in TapeSync.TOLD:
		t.show_told(what, "tape_joy")
	t.show_told("x", "tape_joy")
	assert_eq(said.size(), TapeSync.TOLD.size())
	assert_false(said.any(func(s: String) -> bool: return s.contains("{") or s.begins_with("tape.")))
	_free(w)


func test_the_block_faces_whoever_put_it_down() -> void:
	for i in 4:
		var id := BlockLibrary.placed(BlockLibrary.TAPE_PLAYER, BlockLibrary.DIRS[i])
		assert_eq([id, BlockLibrary.item_block(id), BlockLibrary.is_tape_player(id)], [BlockLibrary.TAPE_PLAYER + i, BlockLibrary.TAPE_PLAYER, true])
		assert_eq(BlockLibrary.tiles_for(id).count(BlockTextures.Tile.TAPE_FRONT), 1)
		assert_true(BlockLibrary.is_tape_player(BlockLibrary.turned(id)))
		for b in BlockLibrary.boxes(id):
			assert_true(AABB(Vector3.ZERO, Vector3.ONE).encloses(b))
