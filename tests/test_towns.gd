extends "res://tests/base_test.gd"
## S15-1 (docs/TOWNS.md): what counts as a home, a shop, a garden and a bridge (TownLook), who comes for it (TownFolk), and the host doing it
## (TownSync).

const T := preload("res://scripts/systems/building/terrain_generator.gd")
const SEED := 12345
const PLANKS := BlockLibrary.PLANKS
const AT := Vector3i(0, 60, 0)  # (well over the land: only what the test builds)


func _look() -> TownLook:
	T.use_version(T.VERSION)
	var l := TownLook.new()
	l.world_seed = SEED
	l.middle = AT
	l.kind = TownLook.kinds(BlockLightData.load_file(ItemRegistry.load_file()).gives_light)
	return l


## A floor to walk on, `far` blocks to each side of the middle.
func _ground(l: TownLook, far: int) -> void:
	for x in range(-far, far + 1):
		for z in range(-far, far + 1):
			l.edits[AT + Vector3i(x, -1, z)] = PLANKS


## A house of 7 by 7 with a door to the south, whose corner is at `o` (on the ground).
func _house(l: TownLook, o: Vector3i, with: Dictionary, leave_out: String = "") -> void:
	for x in 7:
		for z in 7:
			for y in 5:
				var edge := x == 0 or z == 0 or x == 6 or z == 6
				if y == 4 and leave_out != "roof" or y < 4 and edge and not (leave_out == "walls" and z > 1):
					l.edits[o + Vector3i(x, y, z)] = PLANKS
	if leave_out != "walls":
		l.edits[o + Vector3i(3, 0, 6)] = BlockLibrary.DOOR
		l.edits[o + Vector3i(3, 1, 6)] = BlockLibrary.DOOR_TOP
	if leave_out != "light":
		l.edits[o + Vector3i(1, 2, 1)] = BlockLibrary.LANTERN
	for at: Vector3i in with:
		l.edits[o + at] = with[at]


const BED := {Vector3i(5, 0, 1): BlockLibrary.BED, Vector3i(5, 0, 2): BlockLibrary.BED_HEAD}


func _garden(l: TownLook, o: Vector3i) -> void:
	for x in 4:
		for z in 4:
			l.edits[o + Vector3i(x, 0, z)] = T.FLOWER


func test_a_home_has_a_roof_walls_a_light_and_a_bed() -> void:
	for without: String in ["", "roof", "walls", "light"]:
		var l := _look()
		_ground(l, 20)
		_house(l, AT + Vector3i(-10, 0, -10), BED, without)
		var s := l.survey([])
		assert_eq([s.homes.size(), s.unready.size()], [1, 0] if without == "" else [0, 1], without)
		if without != "":
			assert_eq(s.unready[0].missing, [without], without)
	var l := _look()
	_ground(l, 20)
	_house(l, AT + Vector3i(-10, 0, -10), BED)
	_house(l, AT + Vector3i(4, 0, -10), {})
	var s := l.survey([AT + Vector3i(-5, 0, -9)])
	assert_eq([s.homes, s.players, s.vacant.size(), s.shop], [[], 1, 1, {}], "nobody moves in with a player")


func test_a_shop_a_garden_and_a_bridge() -> void:
	var l := _look()
	_ground(l, 24)
	_house(l, AT + Vector3i(-10, 0, -10), {Vector3i(3, 0, 1): BlockLibrary.TABLE})
	_house(l, AT + Vector3i(4, 0, -10), {Vector3i(3, 1, 1): BlockLibrary.WALL_SIGN})
	var s := l.survey([])
	assert_true(s.shop.sign and s.shop.cell.x > 4, "a sign settles it")
	assert_eq([s.garden, s.bridge], [{}, {}])
	_garden(l, AT + Vector3i(6, 0, 6))
	for x in range(-24, 25):  # a river with planks over it
		for z in range(10, 17):
			l.edits[AT + Vector3i(x, -1, z)] = T.WATER
	assert_eq(l.survey([]).bridge, {})
	for z in range(10, 17):
		l.edits[AT + Vector3i(-3, 0, z)] = PLANKS
	s = l.survey([])
	assert_eq([s.garden.plants, s.bridge.long], [16, 7])


func test_a_counter_and_shelves_make_a_shop() -> void:
	var l := _look()
	_ground(l, 24)
	_house(l, AT + Vector3i(-10, 0, -10), {Vector3i(5, 0, 5): BlockLibrary.WORKBENCH, Vector3i(1, 0, 5): BlockLibrary.CHEST, Vector3i(1, 0, 4): BlockLibrary.KILN})
	assert_true(l.survey([]).shop.cell.x < 0)
	var o := AT + Vector3i(4, 0, -10)
	var things := {}
	for x in range(2, 5):
		things[Vector3i(x, 0, 2)] = PLANKS
	_house(l, o, things)
	assert_eq(l.survey([]).vacant.size(), 1, "three blocks are only three blocks")
	l.edits[o + Vector3i(2, 0, 4)] = PLANKS
	l.edits[o + Vector3i(2, 1, 4)] = PLANKS
	var s := l.survey([])
	assert_eq([s.vacant, s.shop.sign, s.shop.cell.z], [[], false, o.z + 1], "the keeper is behind the counter, away from the door")
	assert_eq(s.shop.face, Vector3i(0, 0, 1))
	var legs := TownFolk.ways(l, s, {"n": 0, "work": "shop", "bed": null})
	var day := TownFolk.route(legs)
	assert_eq(day.at(23.0, 200.0).facing, Vector3(0, 0, 1), "over the counter, to who comes in")
	for leg: Array in legs:
		for p: Vector3 in leg[1]:
			assert_eq(p.y, 60.0, "round the counter, not over it")
	l.edits[AT + Vector3i(-7, 1, -9)] = BlockLibrary.WALL_SIGN
	assert_true(l.survey([]).shop.sign, "a sign still settles it")
	l.edits.erase(AT + Vector3i(-7, 1, -9))
	for y in 4:
		for x in range(2, 5):
			l.edits[o + Vector3i(x, y, 2)] = PLANKS
	assert_true(l.survey([]).shop.cell.x < 0, "a wall is no counter")


func test_ways_lead_through_doors_and_never_through_walls() -> void:
	var l := _look()
	_ground(l, 20)
	_house(l, AT + Vector3i(-10, 0, -10), BED)
	var from: Vector3i = l.survey([]).homes[0].cell
	var w := l.way(from, AT)
	assert_true(w.size() >= 2 and w[0] == l.feet(from) and w[-1] == l.feet(AT))
	var door := false
	for i in range(1, w.size()):
		var n := ceili(w[i].distance_to(w[i - 1]) * 2.0)
		for k in n + 1:
			var c := Vector3i(w[i - 1].lerp(w[i], float(k) / n).floor())
			assert_true(l.stands(c), str(c))
			door = door or l.is_kind(c, TownLook.DOOR)
	assert_true(door)
	var off := l.apart(from, 3)
	assert_true(off != from and l.stands(off))
	l.edits[AT + Vector3i(-7, 0, -4)] = PLANKS
	l.edits[AT + Vector3i(-7, 1, -4)] = PLANKS
	assert_eq(l.way(from, AT), [] as Array[Vector3])


func test_somebody_for_everything_and_nobody_sent_away() -> void:
	var a := Vector3i(1, 0, 0)
	var b := Vector3i(2, 0, 0)
	var trades: Array = TownFolk.data().neighbours
	var seen := {"homes": [{"bed": a, "cell": a}, {"bed": b, "cell": b}], "shop": {"cell": a}, "garden": {"cell": a}}
	var folk := TownFolk.settle([], seen, 5.0, trades)
	assert_eq(folk.map(func(p: Dictionary) -> Array: return [p.n, p.work, p.bed]), [[0, "shop", null], [1, "garden", null], [2, trades[0], a], [3, trades[1], b]])
	assert_eq(TownFolk.settle(folk, seen, 9.0, trades), folk)
	seen.homes = [{"bed": b, "cell": b}]
	seen.shop = {}
	var after := TownFolk.settle(folk, seen, 9.0, trades)
	assert_eq(after.map(func(p: Dictionary) -> Variant: return p.bed), [null, null, null, b])
	seen.homes.append({"bed": a + Vector3i(0, 0, 9), "cell": a})
	assert_eq(TownFolk.settle(after, seen, 9.0, trades)[2].bed, a + Vector3i(0, 0, 9), "a new home for who had lost theirs")
	assert_eq(TownFolk.settle(after, seen, 9.0, trades).size(), 4)


func test_a_spare_bed_is_for_the_shopkeeper_then_the_gardener() -> void:
	var l := _look()
	_ground(l, 24)
	var o := AT + Vector3i(-10, 0, -10)
	_house(l, o, BED.merged({Vector3i(1, 0, 4): BlockLibrary.BED, Vector3i(1, 0, 3): BlockLibrary.BED_HEAD}))
	_house(l, AT + Vector3i(4, 0, -10), {Vector3i(3, 0, 1): BlockLibrary.TABLE})
	_garden(l, AT + Vector3i(6, 0, 6))
	var s := l.survey([])
	assert_eq([s.homes.size(), s.spare.size()], [1, 1])
	var folk := TownFolk.settle([], s, 5.0, TownFolk.data().neighbours)
	assert_eq(folk.map(func(p: Dictionary) -> Variant: return p.bed), [s.spare[0].bed, null, s.homes[0].bed])
	assert_eq(TownFolk.settle(folk, s, 9.0, TownFolk.data().neighbours), folk)
	var day := TownFolk.route(TownFolk.ways(l, s, folk[0]))
	assert_true(day.at(23.5, 200.0).home and (day.at(23.5, 200.0).pos as Vector3).distance_to(Vector3(s.spare[0].bed)) < 3.0)
	assert_true((day.at(10.0, 200.0).pos as Vector3).x > 4.0, "and at work by day")
	assert_eq(l.lie(o + Vector3i(5, 0, 1)), [SleepSync.bed_top(o + Vector3i(5, 0, 1)) + Vector3(0, 0, 0.5), Vector3(0, 0, -1)])
	assert_eq(l.lie(AT), [])
	var theirs := l.survey([s.homes[0].bed])
	assert_eq([theirs.homes, theirs.spare], [[], []], "nobody sleeps in the house of a player")


func test_nobody_shares_the_bedroom_of_a_player() -> void:
	# As a family built it: two beds side by side, half steps round their feet, which part the room for whoever looks from one side only.
	var l := _look()
	_ground(l, 24)
	var o := AT + Vector3i(-10, 0, -10)
	var things := {Vector3i(4, 0, 2): BlockLibrary.BED, Vector3i(4, 0, 3): BlockLibrary.BED_HEAD, Vector3i(5, 0, 2): BlockLibrary.BED, Vector3i(5, 0, 3): BlockLibrary.BED_HEAD}
	_house(l, o, things)
	for z in range(1, 6):
		for y in 2:
			l.edits[o + Vector3i(3, y, z)] = PLANKS if z != 1 else T.AIR
	for x in [4, 5]:
		l.edits[o + Vector3i(x, 0, 4)] = T.AIR
	for foot in [Vector3i(4, 0, 2), Vector3i(5, 0, 2)]:
		var s := l.survey([o + foot])
		assert_eq([s.homes, s.spare, s.players, s.unready], [[], [], 1, []], str(foot))
	var s := l.survey([])
	assert_eq([s.homes.size() + s.spare.size(), s.players], [2, 0])
	# Whoever had moved in there gets a bed elsewhere, a spare one if there is no other.
	var folk := [{"n": 2, "work": "yard", "bed": o, "since": 1.0, "here": true}]
	var after := TownFolk.settle(folk, {"homes": [], "spare": [{"bed": AT, "cell": AT}], "shop": {}, "garden": {}}, 5.0, TownFolk.data().neighbours)
	assert_eq([after.size(), after[0].bed], [1, AT])
	assert_eq(TownFolk.settle(after, {"homes": [], "spare": [{"bed": AT, "cell": AT}], "shop": {"cell": AT}, "garden": {}}, 6.0, TownFolk.data().neighbours)[0].bed, AT, "and keeps it")


func test_they_sleep_at_night_and_wake_when_spoken_to() -> void:
	var w := _world()
	var s: TownSync = w.s
	var npcs: NpcSync = w.npcs
	s.setup(SEED, w.b, npcs, 1)
	s.tick()
	s.finish()
	s.hurry()
	var shop := "town_h1_1:person0"
	var home := "town_h1_1:person2"
	npcs._hour_override = 12.0
	assert_false(npcs.asleep(home))
	npcs._hour_override = 23.0
	npcs._place_all(0.1)
	assert_true(npcs.asleep(home) and npcs.asleep(shop))
	var bed: Array = npcs.residents[home].bed
	var body: NpcBody = npcs.residents[home].body
	var cam := host.get_viewport().get_camera_3d()
	if cam != null:
		cam.clear_current(false)  # (another test's: nobody is drawn that far from it)
	assert_true(npcs.sleeps_at(bed[0]) and not npcs.sleeps_at((bed[0] as Vector3) + Vector3(3, 0, 0)))
	assert_eq([body.bed, body.asleep, (npcs.residents[shop].body as NpcBody).bed], [bed, true, []])
	for i in 20:
		body._process(0.1)
		npcs._place_all(0.0)
	assert_true(absf((body.global_transform * Vector3(0, 0.8, 0)).y - (bed[0] as Vector3).y) < 0.4 and absf(body.global_basis.y.y) < 0.01, "flat on the bed")
	assert_true((body.global_basis.y).dot(-(bed[1] as Vector3)) > 0.9, "the head on the pillow")
	npcs.face(home, body.position)
	npcs._place_all(0.0)
	assert_false(body.asleep)
	for i in 20:
		body._process(0.1)
		npcs._place_all(0.0)
	assert_true(body.global_basis.y.y > 0.99, "sits up")
	npcs._hour_override = 9.0
	npcs._face_left = 0.0
	for i in 20:
		npcs._place_all(0.1)
		body._process(0.1)
	assert_true(body.bed.is_empty() and body.position.is_equal_approx(npcs.where(home).pos))
	npcs._hour_override = 23.0
	var me := Node3D.new()
	host.add_child(me)
	me.global_position = npcs.where(home).pos
	npcs.player_for = func(_p: int) -> Node3D: return me
	var r: Dictionary = await npcs.handle_talk(1, home)
	assert_true(r.line in VillagePeople.data().sleepy)
	me.free()
	_free(w)


func test_their_words_and_what_they_swap() -> void:
	var names := {}
	for n in 10:
		for work: String in ["shop", "garden"] + (TownFolk.data().neighbours as Array):
			var p := TownFolk.person(SEED, "h1_1", Vector2i(9, 9), n, work, "Ourtown", ["bridge", "garden", "shop", "square"])
			names[n] = str(p.display_name).get_slice(" ", 0)
			assert_false(Trades.offers(SEED, {"center": Vector2i(9, 9), "biome": "ruinwood"}, n, 3, true, work).is_empty(), work)
			var said := JSON.stringify(p.fallback_lines)
			assert_false(said.contains("{"+"name}") or said.contains("{"+"village}") or said.contains("{"+"town}"))
			assert_false((str(p.persona_prompt) + str(p.knowledge) + str(p.location)).contains("Ourtown"), "what players wrote is never sent to the AI")
			assert_true(said.contains("Ourtown"))
	assert_eq(names.values().size(), 10)
	var once := {}
	for n: String in names.values():
		once[n] = true
	assert_eq(once.size(), 10, "no two have the same name")


func test_bells_hang_on_the_houses_for_the_bell_thief() -> void:
	var l := _look()
	_ground(l, 24)
	_house(l, AT + Vector3i(-14, 0, -14), BED)
	assert_eq(l.survey([]).bells.size() in [0, 5], true)
	_house(l, AT + Vector3i(6, 0, -14), BED)
	_house(l, AT + Vector3i(6, 0, 6), BED)
	_house(l, AT + Vector3i(-14, 0, 6), {Vector3i(3, 0, 1): BlockLibrary.TABLE})
	var bells: Array = l.survey([AT + Vector3i(6, 0, 6) + Vector3i(5, 0, 1)]).bells
	assert_eq(bells.size(), 5)
	assert_true(TownSync._is_bells(bytes_to_var(var_to_bytes(bells))))
	var roofs := {}
	for b: Array in bells.slice(1):
		roofs[b[0]] = true
		assert_eq([b[0].y, b[1].y], [AT.y + 5.0, float(AT.y)], "on the roof, and on the ground")
		var spot := Vector3i((b[1] as Vector3).floor())
		assert_true(l.stands(spot) and not l._roofed(spot))
		assert_true(l.is_kind(Vector3i((b[2] as Vector3 - b[3] * 0.3).floor()), TownLook.WALL), "on a wall")
		assert_true((b[2] as Vector3).distance_to(b[1]) < 2.6)
	assert_eq(roofs.size(), 4, "a house each")
	for bad: Variant in [null, [1], [Vector3i.ZERO, [], [], [], []], [Vector3i.ZERO, [1, 2, 3, 4], 3, 4, 5]]:
		assert_false(TownSync._is_bells(bad))
	# And he comes.
	var s := TownSync.new()
	s.towns = {"h1_1": {"sees": {"bells": bells}}, "h2_2": {"sees": {"bells": []}}}
	var all := s.with_bells()
	assert_eq(all.keys(), ["town_h1_1"])
	var there: Dictionary = ThiefSync.layout_of(Callable(), all.town_h1_1)
	assert_eq([there.roofs.size(), there.spots.size(), there.hooks.size()], [4, 4, 4])
	s.free()


func _world() -> Dictionary:
	T.use_version(T.VERSION)
	var reg := ItemRegistry.load_file()
	var s := TownSync.new()
	var b := BuildingController.new()
	host.add_child(b)
	b.setup(SEED, reg, Inventory.new(reg))
	b.inventories[7] = Inventory.new(reg)
	var npcs := NpcSync.new()
	host.add_child(npcs)
	var l := _look()
	_ground(l, 20)
	_house(l, AT + Vector3i(-10, 0, -10), BED)
	_house(l, AT + Vector3i(4, 0, -10), {Vector3i(3, 0, 1): BlockLibrary.TABLE})
	_garden(l, AT + Vector3i(6, 0, 6))
	for c: Vector3i in l.edits:
		b.edit_log.request_edit(1, c, l.edits[c])
	var time := [10.5]
	s.now = func() -> float: return time[0]
	s.places = func() -> Dictionary: return {"h1_1/heart/repair": {"kind": "ruinwood/heart", "mended": true, "at": AT + Vector3i.DOWN}, "library/repair": {"kind": "library", "mended": true, "at": AT}}
	var lights := BlockLightData.load_file(reg)
	s.gives_light = lights.gives_light
	var beds: Array = []
	s.beds = func() -> Array: return beds
	var sent: Array = []
	s.transport = func(peer: int, m: StringName, args: Array) -> void: sent.append([peer, m, args])
	host.add_child(s)
	s.set_process(false)
	return {"s": s, "b": b, "npcs": npcs, "time": time, "beds": beds, "sent": sent, "lights": lights}


func _free(w: Dictionary) -> void:
	for n: String in ["s", "npcs", "b"]:
		(w[n] as Node).free()


func test_a_town_fills_one_morning_at_a_time() -> void:
	var w := _world()
	var s: TownSync = w.s
	s.setup(SEED, w.b, w.npcs, 1)
	var told: Array = []
	s.came.connect(func(t: String) -> void: told.append(t))
	s.tick()
	s.finish()
	assert_eq([s.towns.keys(), s.folk.h1_1.size(), s.towns.h1_1.folk], [["h1_1"], 3, []])
	assert_eq(s.goals_at(Vector3(AT)).lines.map(func(l: Dictionary) -> bool: return l.done), [false, true, true, false])
	s.tick()
	assert_eq(told, [], "not before the morning")
	w.time[0] = 11.4
	for i in 30:
		s.tick()
	assert_eq([told.size(), s.towns.h1_1.folk.size(), w.npcs.residents.size()], [3, 3, 3])
	assert_true(w.npcs.residents.has("town_h1_1:person0"))
	assert_eq([s.who("town_h1_1:person0").work, s.who("town_h1_1:person9"), s.who("library/repair:0")], ["shop", {}, {}])
	# The booklet has a page for it.
	var page := s.page("h1_1")
	assert_eq([page.people.size(), page.has.size() >= 5, page.has[1][2], page.has[3][2]], [3, true, true, false])
	for e: Array in page.people + page.has:
		assert_true(e[0] != "" and e[1] != "" and not "." in str(e[0]) and not "town." in str(e[1]), str(e))
	var kept := BookletSync.new()
	var reg := ItemRegistry.load_file()
	var panel := BookletPanel.new()
	panel.towns = s
	panel.setup(kept, reg, Crafter.load_file(reg))
	host.add_child(panel)
	panel.set_open(true)
	panel.show_page(BookletPanel.TOWN)
	var texts: Array = panel.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	assert_true(texts.has(page.people[0][0]) and texts.has(page.title))
	panel.set_open(false)
	panel.free()
	kept.free()
	# A guest is told, and sees the same people.
	var g := TownSync.new()
	host.add_child(g)
	g.set_process(false)
	var seen_there := NpcSync.new()
	host.add_child(seen_there)
	g.setup(SEED, w.b, seen_there, 0)
	var last: Array = w.sent.back()
	assert_eq([last[0], last[1]], [7, &"town_now"])
	var over: Array = bytes_to_var(var_to_bytes(last[2]))
	g.town_now(over[0], over[1], over[2])
	assert_eq(seen_there.residents.keys(), w.npcs.residents.keys())
	assert_eq(seen_there.residents["town_h1_1:person1"].npc.display_name, w.npcs.residents["town_h1_1:person1"].npc.display_name)
	for bad: Variant in [null, {}, {"name": 1}, (over[1] as Dictionary).merged({"folk": [[0, "king", []]]}, true), (over[1] as Dictionary).merged({"sees": {}}, true)]:
		g.town_now("bad", bad, -1)
	assert_eq(g.towns.keys(), ["h1_1"])
	# It is remembered.
	var again := TownSync.new()
	again.load_saved(JSON.parse_string(JSON.stringify(s.to_save())))
	assert_eq(again.to_save(), s.to_save())
	again.load_saved({"h1_1": [{"n": 1}, 4, {"n": 2, "work": "dragon", "since": 1.0}, {"n": 3, "work": "shop", "since": 1.0}], 5: []})
	assert_eq(again.folk.h1_1.size(), 1)
	again.free()
	g.free()
	seen_there.free()
	_free(w)


func test_it_is_looked_at_again_after_a_change_and_the_gardener_waters() -> void:
	var w := _world()
	var s: TownSync = w.s
	var b: BuildingController = w.b
	s.setup(SEED, b, w.npcs, 1)
	s.tick()
	s.finish()
	assert_eq(s.hurry(), 3)
	b.world_edit(AT + Vector3i(4, 0, -10) + Vector3i(3, 0, 1), T.AIR)
	b.world_edit(AT + Vector3i(9, 0, -9), BlockLibrary.BED)
	b.world_edit(AT + Vector3i(9, 0, -8), BlockLibrary.BED_HEAD)
	var soil := AT + Vector3i(0, -1, 8)
	b.world_edit(soil, Farming.FARMLAND)
	b.world_edit(soil + Vector3i.UP, Farming.WHEAT)
	s._clock += 5.0
	s.tick()
	assert_true(s._job.is_empty(), "not while they are at it")
	s._clock += TownLook.REACH
	s.tick()
	assert_false(s._job.is_empty())
	s.finish()
	assert_eq([s.towns.h1_1.sees.homes, s.towns.h1_1.sees.shop, s.folk.h1_1.size(), s.towns.h1_1.folk.size()], [2, false, 4, 3])
	s.water()
	assert_eq(b.block_at(soil), Farming.FARMLAND_WET)
	_free(w)


func test_an_older_save_has_no_towns() -> void:
	var env: Dictionary = JSON.parse_string(JSON.stringify(WorldSave.build_envelope(WorldEditLog.new(SEED))))
	env.erase("towns")
	env["format_version"] = 46
	assert_eq(WorldSave.migrate(env).envelope.towns, {})
