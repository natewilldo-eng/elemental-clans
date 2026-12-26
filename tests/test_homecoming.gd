extends "res://tests/base_test.gd"
## S5-32: people come back to the places players mend.

const SEED := 12345
const LAMP := "lighthouse/lamp"
const DECK := "bridge_ruin/deck"


func _controller() -> BuildingController:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	return c


## One peer's side of a world (sharing blocks with others through `c`).
func _peer(c: BuildingController, mode: int, time: Array, saved: Variant = null) -> Dictionary:
	var s := StructureSync.new()
	s.light_data = BlockLightData.load_file(c.registry)
	host.add_child(s)
	s.setup(SEED, c, mode)
	var body := Node3D.new()
	host.add_child(body)
	var n := NpcSync.new()
	n.player_for = func(_id: int) -> Node3D: return body
	host.add_child(n)
	n._hour_override = 8.0
	n.setup(SEED, null, DialogueService.new(null) if mode == 1 else null, mode)
	var h := Homecoming.new()
	var sent: Array = []
	h.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	h.now = func() -> float: return time[0]
	host.add_child(h)
	h.setup(SEED, s, n, c, mode, saved)
	var heard: Array = []
	h.came_back.connect(func(t: String) -> void: heard.append(t))
	return {"s": s, "n": n, "h": h, "body": body, "sent": sent, "heard": heard}


func _free(p: Dictionary) -> void:
	for k: String in ["h", "n", "s", "body"]:
		(p[k] as Node).free()


func test_they_come_in_the_morning_after_a_while() -> void:
	assert_near(Homecoming.arrival(0.75), 1.0 + 8.0 / 24.0, 0.001, "lit at dusk: the next morning")
	assert_near(Homecoming.arrival(0.95), 2.0 + 8.0 / 24.0, 0.001, "lit near midnight: the morning after that")
	for i in 48:
		var since := i / 24.0
		var at := Homecoming.arrival(since)
		assert_true(at >= since + Homecoming.TRAVEL_DAYS - 0.001 and at < since + Homecoming.TRAVEL_DAYS + 1.001)


func test_a_lit_lamp_brings_a_keeper_who_stays() -> void:
	var c := _controller()
	var time := [0.5]
	var a := _peer(c, 1, time)
	var h: Homecoming = a.h
	var mm := host.get_node("/root/MultiplayerManager")
	mm.players[2] = {"name": "Guest", "id": "guest-player-0002"}
	assert_true(a.s.lamps.has(LAMP))
	h.tick()
	assert_eq(h.folk, {}, "nothing is mended")
	var cell: Vector3i = a.s.lamps[LAMP].cell
	assert_true(c.world_edit(cell, BlockLibrary.LANTERN).ok)
	h.tick()
	assert_true(h.folk.has(LAMP) and not h.folk[LAMP].here)
	assert_eq(a.heard, [], "not at once")
	# Dark again before the morning: they do not come until it burns.
	c.world_edit(cell, 0)
	time[0] = 5.0
	h.tick()
	assert_false(h.folk[LAMP].here)
	c.world_edit(cell, BlockLibrary.LANTERN)
	h.tick()
	h.refresh()
	assert_true(h.folk[LAMP].here)
	assert_eq(a.heard.size(), 1)
	assert_false(str(a.heard[0]).contains("{"), str(a.heard))
	assert_eq(a.sent, [[2, &"folk_here", [[LAMP], LAMP]]])
	var key := LAMP + ":0"
	assert_true(a.n.residents.has(key))
	# A guest sees the same person in the same place, and hears of it.
	var g := _peer(c, 0, time)
	g.h.folk_here([LAMP], LAMP)
	assert_eq(g.heard, a.heard)
	assert_eq(g.n.where(key), a.n.where(key))
	assert_eq(g.n.display_name(key), a.n.display_name(key))
	assert_eq(g.n.residents[key].npc.look, a.n.residents[key].npc.look)
	# They talk.
	a.body.global_position = a.n.where(key).pos
	var r: Dictionary = await a.n.handle_talk(1, key)
	assert_true(r.ok and str(r.line).length() > 5, str(r))
	var happy: Dictionary = a.n.residents[key].npc.fallback_lines
	# The lamp goes dark: they stay, and say what is needed.
	c.world_edit(cell, 0)
	for p: Dictionary in [a, g]:
		p.h.refresh()
		assert_true(p.n.residents.has(key), "nobody leaves")
		assert_true(p.n.residents[key].npc.fallback_lines != happy)
	c.world_edit(cell, BlockLibrary.TORCH)
	a.h.refresh()
	assert_eq(a.n.residents[key].npc.fallback_lines, happy, "glad again")
	h.tick()
	assert_eq(a.heard.size(), 1, "told only once")
	# Saved, and there again when the world is opened, without a message.
	var saved: Variant = JSON.parse_string(JSON.stringify(h.to_save()))
	var later := _peer(c, 1, time, saved)
	assert_true(later.n.residents.has(key))
	later.h.tick()
	assert_eq(later.heard, [])
	mm.players.erase(2)
	for p: Dictionary in [a, g, later]:
		_free(p)
	c.free()


func test_a_mended_bridge_brings_two_wardens_and_their_lanterns() -> void:
	for version in [5, 8]:
		TerrainGenerator.use_version(version)
		var c := _controller()
		var time := [1.0]
		var a := _peer(c, 1, time)
		assert_true(a.s.rebuilds.has(DECK))
		for cell: Vector3i in a.s.rebuilds[DECK].cells:
			c.world_edit(cell, BlockLibrary.PLANKS)
		a.h.tick()
		var before: int = c.edit_log.seq
		time[0] = 3.0
		a.h.tick()
		a.h.refresh()
		assert_true(a.n.residents.has(DECK + ":0") and a.n.residents.has(DECK + ":1"))
		assert_eq(c.edit_log.seq, before + 2, "two lanterns")
		assert_true(a.n.display_name(DECK + ":0") != a.n.display_name(DECK + ":1"))
		# Someone takes a lantern: it is not hung again.
		a.h.tick()
		assert_eq(c.edit_log.seq, before + 2)
		# Broken again: each waits on their own side, on what is left of the deck.
		c.world_edit(a.s.rebuilds[DECK].cells[4], 0)
		a.h.refresh()
		var one: Vector3 = a.n.where(DECK + ":0").pos
		var two: Vector3 = a.n.where(DECK + ":1").pos
		assert_true(one.distance_to(two) > 12.0)
		for at: Vector3 in [one, two]:
			assert_true(BuildingController.is_solid(c.block_at(Vector3i(at.floor()) + Vector3i.DOWN)), "stands on the bridge")
		_free(a)
		c.free()


func test_two_arrivals_on_one_morning_are_told_apart() -> void:
	var c := _controller()
	var time := [1.0]
	var a := _peer(c, 1, time)
	for cell: Vector3i in a.s.rebuilds[DECK].cells:
		c.world_edit(cell, BlockLibrary.PLANKS)
	c.world_edit(a.s.lamps[LAMP].cell, BlockLibrary.LANTERN)
	a.h.tick()
	time[0] = 4.0
	a.h.tick()
	assert_eq(a.heard.size(), 1)
	for i in Homecoming.CHECKS_APART:
		a.h.tick()
	assert_eq(a.heard.size(), 2)
	_free(a)
	c.free()


const LIBRARY := "library/repair"


## Repairs the library as a player might: a flat roof of planks, glass and a door in the walls.
func _repair(c: BuildingController, r: Dictionary) -> void:
	var size: Vector3i = r.size
	for z in size.z:
		for x in size.x:
			var at: Vector3i = r.origin + Vector3i(x, 0, z)
			var edge := x == 0 or z == 0 or x == size.x - 1 or z == size.z - 1
			for y in ([1, 2, 3] if edge and not (z == size.z - 1 and x == 6) else [0, 9]):
				if BlockLibrary.walk_through(c.block_at(at + Vector3i(0, y, 0))):
					c.world_edit(at + Vector3i(0, y, 0), BlockLibrary.GLASS if edge else BlockLibrary.PLANKS)
	c.world_edit(r.origin + Vector3i(10, 1, 1), BlockLibrary.LANTERN)


func test_a_repaired_library_brings_the_librarian_and_the_books() -> void:
	var c := _controller()
	var time := [1.0]
	var a := _peer(c, 1, time)
	var s: StructureSync = a.s
	var r: Dictionary = s.repairs[LIBRARY]
	assert_eq(r.missing, RepairCheck.PARTS, "a ruin needs everything")
	var note: Dictionary = s.spots["library/letter"]
	assert_true(s.note_text(note).contains(Strings.t("repair.missing.roof")))
	var others: Array = s.spots.values().filter(func(v: Dictionary) -> bool: return v.type == "note" and str(v.key).get_slice("/", 0) in ["lighthouse", "shrine", "falls_nook"])
	assert_true(others.size() >= 1)
	for v: Dictionary in others:
		assert_false(s.note_text(v).contains("Pencilled"), "only what can be repaired has a list: %s" % v.key)
	var heard: Array = []
	s.repaired.connect(func(k: String) -> void: heard.append(k))
	_repair(c, r)
	s.check_repairs()
	assert_eq(r.missing, [] as Array[String])
	assert_eq(heard, [LIBRARY])
	assert_false(s.note_text(note).contains("Pencilled"))
	a.h.tick()
	time[0] = 3.0
	a.h.tick()
	a.h.refresh()
	var key := LIBRARY + ":0"
	assert_true(a.n.residents.has(key))
	assert_eq(a.n.residents[key].npc.role, "librarian")
	assert_eq(a.n.residents[key].route.legs.size(), 3, "the usual day")
	assert_true(a.h._books.has(LIBRARY) and a.h._books[LIBRARY].multimesh.instance_count > 20)
	# A wide open entrance is a style, not damage.
	for z in range(4, 8):
		for y in [1, 2, 3]:
			c.world_edit(r.origin + Vector3i(12, y, z), 0)
	s.check_repairs()
	assert_eq(r.missing, [] as Array[String])
	# Every book can be read, each by looking at it, and none has the pencilled list.
	var tales := {}
	for k: String in s.spots:
		if s.spots[k].type == "book":
			var spot: Dictionary = s.spots[k]
			assert_eq(s.spot_in_view(spot.center + Vector3(0, 0.6, 1.6), Vector3(0, -0.6, -1.6).normalized()), spot, k)
			tales[s.note_text(spot)] = true
			assert_true(Strings.has(str(spot.marker.title)) and Strings.has(str(spot.marker.text)), k)
			assert_true(s.note_text(spot).length() in range(300, 1000), "%s fits on the page: %d" % [k, s.note_text(spot).length()])
	assert_eq(tales.size(), 12)
	var words := " ".join(tales.keys()).to_lower()
	for w: String in load("res://tests/test_dialogue.gd").FORBIDDEN_IP_WORDS:
		assert_false(words.contains(w), "'%s'" % w)
	# A table in the way: they stand where there is room, the same on every PC.
	c.world_edit(r.cell, BlockLibrary.PLANKS)
	s.check_repairs()
	a.h.refresh()
	var g := _peer(c, 0, time)
	g.h.folk_here([LIBRARY], "")
	var at: Vector3 = a.n.where(key).pos
	assert_eq(g.n.where(key).pos, at)
	assert_true(BlockLibrary.walk_through(c.block_at(Vector3i(at.floor()))))
	# A shelf taken down: no books hang in the air.
	var before: int = a.h._books[LIBRARY].multimesh.instance_count
	c.world_edit(r.cell + Vector3i(1, 0, -1), 0)
	s.check_repairs()
	a.h.refresh()
	assert_true(a.h._books[LIBRARY].multimesh.instance_count < before)
	assert_eq(s.spots.values().filter(func(v: Dictionary) -> bool: return v.type == "book").size(), 10, "and its two tales go with it")
	# The light gone: they stay, and the note says so.
	c.world_edit(r.origin + Vector3i(10, 1, 1), 0)
	s.check_repairs()
	a.h.refresh()
	assert_eq(r.missing, ["light"] as Array[String])
	assert_true(a.n.residents.has(key))
	assert_true(s.note_text(note).contains(Strings.t("repair.missing.light")))
	_free(a)
	_free(g)
	c.free()


const TOWER := "watchtower/repair"


func test_a_mended_and_lit_lookout_brings_the_watch_back() -> void:
	var c := _controller()
	var time := [1.0]
	var a := _peer(c, 1, time)
	var s: StructureSync = a.s
	var r: Dictionary = s.repairs[TOWER]
	assert_eq(r.missing, ["walls", "light"] as Array[String], "the floor is sound but for the stair")
	var changed: Array = []
	s.repair_changed.connect(func(k: String) -> void: changed.append([k, s.repairs[k].done]))
	var note: String = s.note_text(s.spots["watchtower/note"])
	assert_true(note.contains(Strings.t("repair.missing.lookout")) and note.contains(Strings.t("repair.missing.lookout_light")))
	assert_false(s.note_text(s.spots["watchtower/carving"]).contains("Pencilled"), "nobody pencils on stone")
	var tower: Vector3i = StructurePlacer.placements(SEED)[0].origin
	for y in [12, 13]:
		for i in 7:
			for at: Vector3i in [Vector3i(3 + i, y, 3), Vector3i(3 + i, y, 9), Vector3i(3, y, 3 + i), Vector3i(9, y, 3 + i)]:
				if BlockLibrary.walk_through(c.block_at(tower + at)):
					c.world_edit(tower + at, BlockLibrary.STONE_BRICKS)
	c.world_edit(tower + Vector3i(9, 14, 6), BlockLibrary.LANTERN)
	s.check_repairs()
	assert_eq(r.missing, ["light"] as Array[String], "two lights, not one")
	c.world_edit(tower + Vector3i(10, 14, 6), BlockLibrary.LANTERN)
	s.check_repairs()
	assert_eq(r.missing, ["light"] as Array[String], "not one that hangs outside")
	c.world_edit(tower + Vector3i(3, 15, 9), BlockLibrary.LANTERN)  # (on the wall, or a block higher, as well as inside)
	s.check_repairs()
	assert_eq(changed, [[TOWER, true]])
	a.h.tick()
	time[0] = 3.0
	a.h.tick()
	a.h.refresh()
	assert_false(str(a.heard).contains("{"))
	var one := TOWER + ":0"
	var two := TOWER + ":1"
	assert_true(a.n.residents.has(one) and a.n.residents.has(two) and a.n.residents.has("watchtower:keeper"), "Wren stays")
	for hour: float in [22.0, 2.0, 4.5]:
		a.n._hour_override = hour
		for k: String in [one, two]:
			assert_near(a.n.where(k).pos.y, tower.y + 13.0, 0.01, "on the lookout at %.1f" % hour)
	a.n._hour_override = 12.0
	for k: String in [one, two]:
		assert_near(a.n.where(k).pos.y, float(tower.y), 0.01, "beside the tower by day")
	# A lantern in the way of the rounds: they still go up, and keep to the top of the stair.
	c.world_edit(tower + Vector3i(6, 13, 7), BlockLibrary.LANTERN)
	s.check_repairs()
	a.h.refresh()
	a.n._hour_override = 23.0
	assert_eq(a.n.where(one).pos, Vector3(tower) + Vector3(5.5, 13, 8.5))
	# The stair walled up: they stay below.
	c.world_edit(tower + Vector3i(7, 14, 8), BlockLibrary.PLANKS)
	c.world_edit(tower + Vector3i(6, 13, 8), BlockLibrary.PLANKS)
	s.check_repairs()
	a.h.refresh()
	assert_near(a.n.where(one).pos.y, float(tower.y), 0.01)
	# Dark again.
	for at: Vector3i in [Vector3i(9, 14, 6), Vector3i(3, 15, 9), Vector3i(6, 13, 7)]:
		c.world_edit(tower + at, 0)
	s.check_repairs()
	assert_eq(changed.back(), [TOWER, false])
	assert_true(a.n.residents.has(one))
	_free(a)
	c.free()


func test_they_only_walk_where_there_is_room() -> void:
	for id: String in ["lighthouse", "bridge_ruin", "bridge_ruin_long", "library", "watchtower"]:
		for turned in ([false, true] if id.begins_with("bridge") else [false]):
			var s := StructurePlacer.structure(id)
			var ladder := s.block_at(Vector3i(3, 10, 6))
			if turned:
				s = s.turned()
			var t := Homecoming.template(id)
			assert_false(t.is_empty(), id)
			var m: Dictionary = (s.markers_of("lamp") + s.markers_of("rebuild") + s.markers_of("repair"))[0]
			var filled := {}
			for c: Array in m.get("cells", []):
				filled[Vector3i(int(c[0]), int(c[1]), int(c[2]))] = true
			for mended in [true, false]:
				for person: Dictionary in t.people:
					var place := {"at": m.pos, "along_x": not turned, "mended": mended}
					var r := Homecoming.route(person, place)
					assert_true(r != null, "%s: every leg starts where the last one ended" % id)
					var legs := r.legs.duplicate()
					if person.has("short"):
						var short := Homecoming.route({"route": person.short}, place)
						assert_true(short != null, id)
						legs.append_array(short.legs)
					for leg: Dictionary in legs:
						var path: Array[Vector3] = leg.path
						for i in range(1, path.size()):
							for k in 41:
								var at := path[i - 1].lerp(path[i], k / 40.0)
								var cell := Vector3i(at.floor())
								var where := "%s%s at %s" % [id, " turned" if turned else "", cell]
								for up in 2:
									var b := s.block_at(cell + Vector3i(0, up, 0))
									assert_true(b == TerrainGenerator.AIR or (id == "lighthouse" and b == ladder), "room: " + where)
								if is_equal_approx(path[i].y, path[i - 1].y):
									var under := cell + Vector3i.DOWN
									assert_true(s.block_at(under) != TerrainGenerator.AIR or under.y < 0 or (id == "watchtower" and under.y == 0) or (id == "watchtower" and s.block_at(under + Vector3i.DOWN) != TerrainGenerator.AIR) or (mended and filled.has(under)) or (id == "library" and under.y == 0), "floor: " + where)


func test_the_people_are_whole_and_on_brand() -> void:
	var text := JSON.stringify(Homecoming.data()).to_lower()
	for w: String in load("res://tests/test_dialogue.gd").FORBIDDEN_IP_WORDS:
		assert_false(text.contains(w), "'%s'" % w)
	for kind: String in ["lighthouse", "bridge_ruin", "library", "watchtower", "ruinwood/heart"]:
		var t := Homecoming.template(kind)
		assert_true(Strings.has(str(t.came)))
		for mended in [true, false]:
			for who: Dictionary in Homecoming.people(SEED, Vector3i(100, 40, -60), t, mended):
				assert_false(JSON.stringify(who).contains("{name}") or JSON.stringify(who).contains("{other}") or JSON.stringify(who).contains("{trait}"))
				for situation: String in ["greet", "chat", "farewell"]:
					assert_true((who.fallback_lines[situation] as Array).size() >= 1)
					for line: String in who.fallback_lines[situation]:
						assert_true(line.length() <= 280, line)
	assert_eq(Homecoming.template("shrine"), {})


func test_nonsense_is_skipped_and_older_saves_migrate() -> void:
	var h := Homecoming.new()
	h.load_saved({"lighthouse/lamp": {"since": 2, "here": true}, "x": 5, 3: {}, "y": {"since": "soon"}, "z".repeat(90): {"since": 1.0}})
	assert_eq(h.folk.keys(), ["lighthouse/lamp"])
	assert_eq(h.here, {"lighthouse/lamp": true})
	h.load_saved([])
	assert_eq(h.folk, {})
	h.is_host = false
	h.folk_here("x", 5)
	h.folk_here([4, "z".repeat(90), "bridge_ruin/deck"], "")
	assert_eq(h.here, {"bridge_ruin/deck": true}, "remembered until the world is ready")
	h.free()
	assert_eq(WorldSave.migrate({"format_version": 17}).envelope.get("folk"), {})


## An old city square (S5-39), made known near its peers as FarPlaces does.
func _square(c: BuildingController, a: Dictionary) -> String:
	var s: StructureSync = a.s
	var h: Dictionary = Ruins.hearts_near(SEED, TerrainGenerator.first_ruinwood_center(SEED), 500.0)[0]
	var p := Ruins.heart_placement(SEED, h)
	s.add_placement(p)
	return "%s/repair" % p.id


## Mends it as a player might: any blocks in the holes, wooden posts on the stumps, torches where they like.
func _mend_square(c: BuildingController, r: Dictionary) -> void:
	for z in 21:
		for x in 21:
			var at: Vector3i = r.origin + Vector3i(x, 0, z)
			var id := c.block_at(at)
			if Vector2(x - 10, z - 10).length() <= 9.5 and not (x in [9, 10, 11] and z >= 15 and z < 20) and (BlockLibrary.walk_through(id) or id in BlockLibrary.SOIL):
				if id != 0:
					c.world_edit(at, 0)
				c.world_edit(at, BlockLibrary.PLANKS)
	for post: Array in r.marker.columns:
		for y in range(1, 5):
			var at: Vector3i = r.origin + Vector3i(int(post[0]), y, int(post[1]))
			if BlockLibrary.walk_through(c.block_at(at)):
				c.world_edit(at, BlockLibrary.PLANKS)
	for lamp: Vector3i in [Vector3i(3, 1, 5), Vector3i(17, 1, 5), Vector3i(4, 1, 15), Vector3i(16, 1, 15)]:
		c.world_edit(r.origin + lamp, BlockLibrary.LANTERN)


func test_a_mended_square_opens_the_chest_and_brings_the_wardens() -> void:
	var c := _controller()
	var time := [1.0]
	var a := _peer(c, 1, time)
	var s: StructureSync = a.s
	var key := _square(c, a)
	var place := key.get_base_dir()
	var r: Dictionary = s.repairs[key]
	var chest := place + "/wardens_chest"
	assert_eq(r.missing, RepairCheck.SQUARE_PARTS, "an old square needs everything")
	assert_true(s.is_sealed(chest))
	var note := s.note_text(s.spots[place + "/note"])
	assert_true(note.contains(Strings.t("repair.missing.columns")) and note.contains(Strings.t("repair.missing.paving")))
	assert_false(s.note_text(s.spots[place + "/light_note"]).contains("Pencilled"), "the note about the light has its own puzzle")
	var changed: Array = []
	s.repair_changed.connect(func(k: String) -> void: changed.append([k, s.repairs[k].done]))
	# S9-1: reading the note marks just the empty places, and they go out one by one as they are filled.
	var marked := s.show_gaps(place + "/note")
	assert_true(marked > 0 and marked == s.gap_cells().size())
	for at in s.gap_cells():
		var id := c.block_at(at)
		assert_true(BlockLibrary.walk_through(id) or id in BlockLibrary.SOIL)
	assert_eq(s.show_gaps(place + "/light_note"), 0, "the other note has nothing to mend")
	s.show_gaps(place + "/note")
	var first := s.gap_cells()[0]
	if c.block_at(first) != 0:
		c.world_edit(first, 0)
	c.world_edit(first, BlockLibrary.PLANKS)
	s.check_repairs()
	assert_false(s.gap_cells().has(first))
	assert_eq(s.gap_cells().size(), marked - 1)
	_mend_square(c, r)
	s.check_repairs()
	assert_eq(r.missing, [] as Array[String])
	s._process(0.1)
	assert_eq([s.gap_cells().size(), s._gap_marks], [0, null], "nothing left to mark")
	assert_eq(changed, [[key, true]])
	assert_false(s.is_sealed(chest), "the wardens' chest opens")
	a.h.tick()
	time[0] = 3.0
	a.h.tick()
	a.h.refresh()
	for i in 2:
		assert_eq(a.n.residents["%s:%d" % [key, i]].npc.role, "street-warden")
		assert_true(a.n.residents["%s:%d" % [key, i]].route.legs.size() >= 3, "on their rounds, not standing about")
	# Somebody who comes near later finds it mended, and hears of it for the mist.
	var later := _peer(c, 1, time)
	var heard: Array = []
	later.s.repair_changed.connect(func(k: String) -> void: heard.append(k))
	assert_eq(_square(c, later), key)
	assert_eq(heard, [key])
	# In the game what was generated there is worked out on a worker thread: the same is found, a little later.
	var quiet := _peer(c, 1, time)
	quiet.s.in_background = true
	_square(c, quiet)
	quiet.s.check_repairs()
	assert_false(quiet.s.repairs[key].done, "not known yet")
	for i in 600:
		if quiet.s.repairs[key].done:
			break
		await host.get_tree().process_frame
	assert_eq(quiet.s.repairs[key].missing, [] as Array[String])
	_free(quiet)
	# A light out: the wardens stay, the chest waits, and the note says what is wrong.
	c.world_edit(r.origin + Vector3i(3, 1, 5), 0)
	s.check_repairs()
	a.h.refresh()
	assert_eq(r.missing, ["light"] as Array[String])
	assert_true(s.is_sealed(chest) and a.n.residents.has(key + ":0"))
	assert_true(s.note_text(s.spots[place + "/note"]).contains(Strings.t("repair.missing.square_light")))
	_free(a)
	_free(later)
	c.free()


func test_the_wardens_rounds_are_clear_of_everything_in_the_square() -> void:
	var s := StructurePlacer.structure(Ruins.HEART)
	var t := Homecoming.template(Ruins.HEART)
	var things: Array = s.markers.filter(func(m: Dictionary) -> bool: return m.type in ["chest", "note"]).map(func(m: Dictionary) -> Vector3i: return m.pos)
	for plan: Dictionary in PuzzleSync.layouts("city"):
		for c: Array in plan.mirrors + plan.prisms + plan.stones:
			things.append(Vector3i(int(c[0]), 1, int(c[1])))
	for m: Dictionary in s.markers:
		if m.type in ["chest", "note"]:
			assert_eq(s.block_at(m.pos), 0, "%s stands in the open" % m.id)
	for person: Dictionary in t.people:
		var paths: Array = (person.route as Array).map(func(leg: Dictionary) -> Array: return leg.path)
		for at: Array in person.spots:
			paths.append([at, at])
		for path: Array in paths:
			for i in range(1, path.size()):
				var from := Vector3(path[i - 1][0], path[i - 1][1], path[i - 1][2])
				var to := Vector3(path[i][0], path[i][1], path[i][2])
				for k in 21:
					var cell := Vector3i((from.lerp(to, k / 20.0) + Vector3(10.5, 1, 10.5)).floor())
					assert_eq(s.block_at(cell), 0, "%s is free" % cell)
					assert_false(things.has(cell), "nothing stands at %s" % cell)
					assert_false(cell.x in [9, 10, 11] and cell.z >= 15, "nobody falls down the stairs at %s" % cell)
