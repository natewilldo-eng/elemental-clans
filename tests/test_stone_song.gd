extends "res://tests/base_test.gd"
## S11-6: the singing stones of the shrines: their tune, ringing it back, who may, what is kept and shared.


func _peer(is_host: bool, body: Node3D, saved: Variant = null) -> Dictionary:
	var s := PuzzleSync.new()
	var sent: Array = []
	s.transport = func(_peer: int, method: StringName, args: Array) -> void: sent.append([method, args.duplicate(true)])
	s.player_for = func(_id: int) -> Node3D: return body
	host.add_child(s)
	s.setup(null, 1 if is_host else 0, saved)
	var p := StructurePlacer.Placement.new()
	p.id = "shrine"
	p.origin = Vector3i(100, 40, 100)
	p.structure = StructurePlacer.structure("shrine")
	s.add_song(p, p.structure.markers_of("song")[0])
	return {"s": s, "sent": sent}


func test_every_tune_can_be_told_apart() -> void:
	var seen := {}
	for i in 60:
		var t := StoneSong.tune("q%d_3/shrine/song" % i)
		assert_eq(t.size(), StoneSong.LENGTH)
		assert_eq(t, StoneSong.tune("q%d_3/shrine/song" % i))
		for k in range(1, t.size()):
			assert_true(t[k] != t[k - 1] and t[k] >= 0 and t[k] < StoneSong.KEYS.size())
		seen[t] = true
	assert_true(seen.size() > 30, "not the same everywhere")
	for i in StoneSong.KEYS.size():
		assert_true(StoneSong.ring(i).data.size() > 1000)


func test_the_stones_are_pillars_and_the_chest_has_room() -> void:
	var s := StructurePlacer.structure("shrine")
	var m: Dictionary = s.markers_of("song")[0]
	assert_eq((m.stones as Array).size(), StoneSong.KEYS.size())
	for c: Array in m.stones:
		assert_true(BuildingController.is_solid(s.block_at(Vector3i(int(c[0]), int(c[1]), int(c[2])))), "%s" % [c])
	for chest in s.markers_of("chest"):
		if chest.get("lock") == "song":
			assert_eq(s.block_at(chest.pos), TerrainGenerator.AIR)
			assert_true(BuildingController.is_solid(s.block_at(chest.pos + Vector3i.DOWN)))
			return
	assert_true(false, "there is a chest")


func test_ringing_the_tune_wakes_them() -> void:
	var body := Node3D.new()
	host.add_child(body)
	body.global_position = Vector3(104.5, 41, 104.5)
	var a := _peer(true, body)
	var b := _peer(false, body)
	var s: PuzzleSync = a.s
	var key := "shrine/song"
	var woken: Array = []
	s.solved.connect(func(k: String) -> void: woken.append(k))
	assert_eq(s.handle_ring(1, key, -1), "", "the post hums it")
	assert_eq([s.handle_ring(1, key, 5), s.handle_ring(1, "x", 0)], ["unknown", "unknown"])
	body.global_position += Vector3(30, 0, 0)
	assert_eq(s.handle_ring(1, key, 0), "far")
	var tune := StoneSong.tune(key)
	var stand := func(stone: int) -> void: body.global_position = Vector3(s.songs[key].stones[stone]) + Vector3(0.5, 0, 0.5)
	stand.call(tune[0])
	s.handle_ring(1, key, tune[0])
	assert_eq(s.sung[key], 1)
	var wrong := (tune[1] + 1) % 5
	stand.call(wrong)
	s.handle_ring(1, key, wrong)
	assert_true(s.sung[key] <= 1, "from the beginning")
	s.sung.erase(key)
	for stone in tune:
		stand.call(stone)
		assert_false(s.is_solved(key))
		assert_eq(s.handle_ring(1, key, stone), "")
	assert_true(s.is_solved(key))
	assert_eq(woken, [key])
	stand.call(0)
	assert_eq(s.handle_ring(1, key, 0), "", "they still ring, for the joy of it")
	assert_eq(woken.size(), 1)
	# A guest hears it all, and it is kept.
	var g: PuzzleSync = b.s
	var heard: Array = []
	g.heard.connect(func(_k: String, stone: int, _r: int) -> void: heard.append(stone))
	for m: Array in a.sent:
		if m[0] == &"rang":
			g.rang(m[1][0], m[1][1], m[1][2])
		elif m[0] == &"puzzle_state":
			g.puzzle_state(m[1][0])
	assert_true(heard.size() >= tune.size() and g.is_solved(key))
	g.rang(key, 77, 1)
	g.rang(3, "x", null)
	var kept: Variant = JSON.parse_string(JSON.stringify(s.to_save()))
	var again := _peer(true, body, kept)
	assert_true(again.s.is_solved(key))
	for w: Dictionary in [a, b, again]:
		(w.s as PuzzleSync).free()
	body.free()


func test_the_look_finds_a_stone_and_the_card_says_how_far() -> void:
	var body := Node3D.new()
	host.add_child(body)
	var a := _peer(true, body)
	var s: PuzzleSync = a.s
	var post := Vector3(s.songs["shrine/song"].post) + Vector3(0.5, 0.9, 0.5)
	var spot := s.spot_in_view(post + Vector3(0, 0.7, 2.5), Vector3(0, -0.27, -0.96).normalized())
	assert_eq([spot.get("type"), spot.get("index")], ["song", -1])
	var stone := Vector3(s.songs["shrine/song"].stones[1]) + Vector3(0.5, 0.9, 0.5)
	spot = s.spot_in_view(stone + Vector3(2.5, 0.7, 0), Vector3(-1, 0.1, 0).normalized())
	assert_eq([spot.get("type"), spot.get("index")], ["song", 1])
	assert_eq(s.spot_in_view(post + Vector3(0, 0, 30), Vector3(0, 0, -1)), {})
	var st := StructureSync.new()
	var goal := PlaceGoals.at(post, st, s)
	assert_eq(goal.title, Strings.t("goal.title.song"))
	s.states["shrine/song"] = {"steps": [], "solved": true}
	assert_eq(PlaceGoals.at(post, st, s), {})
	st.free()
	s.free()
	body.free()
