extends "res://tests/base_test.gd"
## S9-5: villages that grow: a board, what players bring, the building of it, and who moves in.

const SEED := 12345
const A := 2
const B := 3


## The nearest village of each style: {style: place}.
func _nearest() -> Dictionary:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var out := {}
	for p: Dictionary in Villages.near(SEED, Vector2.ZERO, 4000.0):
		var style := Villages.style_of(p.biome)
		if not out.has(style):
			out[style] = p
	return out


func _made(cell: Vector3i) -> int:
	return TerrainGenerator.block_at(SEED, cell.x, cell.y, cell.z)


func _world(saved: Variant = null, edits: Variant = null) -> Dictionary:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	if edits != null:
		c.edit_log = edits
		edits.terrain_getter = c._made_at.bind(SEED)
	var p: Dictionary = Villages.near(SEED, Vector2.ZERO, 2600.0)[0]
	var people := VillagePeople.people(SEED, p)
	var n := NpcSync.new()
	host.add_child(n)
	n.setup(SEED, null, null, 1, {"nobody": {}})
	n._hour_override = 12.9
	n.set_process(false)
	n.add_village(p.structures[0], people)
	var signs := SignSync.new()
	signs.transport = func(_peer: int, _m: StringName, _a: Array) -> void: pass
	host.add_child(signs)
	signs.setup(c, 1)
	signs.set_process(false)
	var w := {"c": c, "n": n, "signs": signs, "p": p, "id": p.id, "people": people, "bodies": {}, "sent": [], "day": 10.0, "news": [], "way": []}
	for peer: int in [A, B]:
		var b := Node3D.new()
		host.add_child(b)
		b.global_position = Vector3(p.center.x, p.floor + 1, p.center.y)
		w.bodies[peer] = b
		c.inventories[peer] = Inventory.new(reg)
	var v := VillageSync.new()
	v.transport = func(peer: int, m: StringName, a: Array) -> void: w.sent.append([peer, m, a.duplicate(true)])
	v.signs = signs
	v.player_for = func(id: int) -> Node3D: return w.bodies.get(id)
	v.id_for = func(id: int) -> String: return "id%d" % id
	v.name_for = func(id: int) -> String: return {A: "Ellie", B: "Sam"}.get(id, "")
	v.now = func() -> float: return w.day
	v.in_the_way = func() -> Array: return w.way
	v.news_told.connect(func(text: String) -> void: w.news.append(text))
	host.add_child(v)
	v.set_process(false)
	v.setup(SEED, c, n, 1, saved)
	v.wake(p, people)
	w["v"] = v
	return w


func _free(w: Dictionary) -> void:
	for b: Node3D in w.bodies.values():
		b.free()
	for node: String in ["v", "signs", "n", "c"]:
		w[node].free()


## `peer` brings all of what is still wanted.
func _bring_all(w: Dictionary, peer: int) -> void:
	var g: Dictionary = w.v.growth(w.id)
	var needs := VillageGrowth.needs(g.n)
	for item: String in needs:
		var left: int = needs[item] - int(g.given.get(item, 0))
		if left > 0:
			w.c.inventories[peer].add(item, left)
			assert_eq(w.v.handle_bring(peer, w.id, item, left), "", item)


## Lets the builders work until they are done.
func _build(w: Dictionary) -> int:
	var rounds := 0
	for b: Node3D in w.bodies.values():
		b.global_position += Vector3(500, 0, 0)
	while not (w.v._work as Dictionary).is_empty() and rounds < 2000:
		w.v.lay()
		rounds += 1
	for b: Node3D in w.bodies.values():
		b.global_position -= Vector3(500, 0, 0)
	return rounds


func test_the_steps_are_whole() -> void:
	var reg := ItemRegistry.load_file()
	var d := VillagePeople.data()
	assert_true(VillageGrowth.steps().size() >= 5)
	for i in VillageGrowth.steps().size():
		var one: Dictionary = VillageGrowth.steps()[i]
		assert_true(Strings.has("growth.%s.name" % one.id) and Strings.has("growth.%s.about" % one.id), one.id)
		assert_true(VillageGrowth.needs(i).size() >= 3)
		for item: String in VillageGrowth.needs(i):
			assert_true(reg.has_item(item), item)
		assert_true(d.roles.values().any(func(r: Dictionary) -> bool: return r.at == one.work), "somebody does that work")
		var offers: Array = Trades.data().offers[one.work]
		assert_true(offers.size() > int(Trades.data().shown) + 1)
		for o: Array in offers:
			for k: int in [0, 2]:
				assert_true(reg.has_item(o[k]) and Trades.data().worth.has(o[k]), str(o))
			var gets := float(Trades.data().worth[o[2]]) * int(o[3])
			var gives := float(Trades.data().worth[o[0]]) * int(o[1])
			assert_true(gets <= gives and gets >= gives * 0.65, "fair: %s" % [o])


func test_every_building_fits_beside_its_village() -> void:
	var villages := _nearest()
	var ids := BlockLibrary.block_ids()
	ids.append(TerrainGenerator.AIR)
	assert_true(villages.size() >= 3, str(villages.keys()))
	for style: String in villages:
		var p: Dictionary = villages[style]
		var known := {}
		var made := func(cell: Vector3i) -> int:
			if not known.has(cell):
				known[cell] = _made(cell)
			return known[cell]
		var used: Array[int] = []
		var laid := {}
		for n in VillageGrowth.steps().size():
			var site := -1
			for s in VillageGrowth.SITES:
				if not s in used and VillageGrowth.has_room(SEED, p, n, s, made, func(cell: Vector3i) -> bool: return laid.has(cell)):
					site = s
					break
			if site < 0:
				continue
			used.append(site)
			var plan := VillageGrowth.plan(SEED, p, n, site, made)
			assert_eq(str(plan), str(VillageGrowth.plan(SEED, p, n, site, made)), "the same twice")
			for e: Array in plan:
				assert_true(e[1] in ids, str(e))
				laid[e[0]] = e[1]
			var at := func(cell: Vector3i) -> int: return laid[cell] if laid.has(cell) else made.call(cell)
			var route := VillageGrowth.route(SEED, p, n, site)
			assert_true(route != null, "%s: a day for building %d" % [style, n])
			var blocked := {}
			for leg: Dictionary in route.legs:
				for i in range(1, leg.path.size()):
					var a: Vector3 = leg.path[i - 1]
					var b: Vector3 = leg.path[i]
					if a.y != b.y:
						continue  # (up the stairs)
					var steps := maxi(1, ceili(a.distance_to(b) * 3.0))
					for k in steps + 1:
						var cell := Vector3i(a.lerp(b, float(k) / steps).floor())
						for up in 2:
							var id: int = at.call(cell + Vector3i(0, up, 0))
							if not BlockLibrary.walk_through(id) and not BlockLibrary.is_door(id):
								blocked[cell] = id
						if BlockLibrary.walk_through(at.call(cell + Vector3i.DOWN)):
							blocked[cell] = "no floor"
			assert_eq(blocked, {}, "%s: building %d at %d" % [style, n, site])
		assert_true(used.size() >= 4, "%s: room for %d" % [style, used.size()])


func test_the_board_stands_clear_of_the_square() -> void:
	var taken := {}
	for i in (Favors.data().stages as Array).size():
		taken.merge(Favors.decorations(i))
	assert_false(taken.has(VillageGrowth.BOARD_SPOTS[0]))
	var w := _world()
	var board: Vector3i = w.v.growth(w.id).board
	assert_eq(w.c.block_at(board), VillageGrowth.BOARD)
	assert_eq(w.v.board_at(board), w.id)
	assert_eq(w.v.board_at(board + Vector3i.UP), "")
	w.v.tick()
	assert_eq(w.signs.words.get(board), Strings.t("growth.board"))
	assert_eq(str(w.c.keep_block.call(board)), "village_board", "nobody breaks it")
	for r: Dictionary in w.n.residents.values():
		for leg: Dictionary in (r.route as NpcRoute).legs:
			for i in range(1, leg.path.size()):
				var near := Geometry3D.get_closest_point_to_segment(Vector3(board) + Vector3(0.5, 0, 0.5), leg.path[i - 1], leg.path[i])
				assert_true(near.distance_to(Vector3(board) + Vector3(0.5, 0, 0.5)) > 0.7, "nobody walks through it")
	_free(w)


func test_players_bring_what_they_can() -> void:
	var w := _world()
	var v: VillageSync = w.v
	var inv: Inventory = w.c.inventories[A]
	assert_eq(v.handle_bring(A, w.id, "planks", 5), "not_enough")
	for bad: Array in [[7, "planks", 1], [w.id, 3, 1], [w.id, "planks", "1"], [w.id, "planks", 0], [w.id, "planks", -4]]:
		assert_eq(v.handle_bring(A, bad[0], bad[1], bad[2]), "malformed", str(bad))
	assert_eq(v.handle_bring(A, "nowhere", "planks", 1), "no_need")
	inv.add("dirt", 5)
	assert_eq(v.handle_bring(A, w.id, "dirt", 5), "no_need")
	inv.add("planks", 60)
	w.bodies[A].global_position += Vector3(30, 0, 0)
	assert_eq(v.handle_bring(A, w.id, "planks", 5), "too_far")
	w.bodies[A].global_position -= Vector3(30, 0, 0)
	assert_eq(v.handle_bring(A, w.id, "planks", 5), "")
	assert_eq([inv.count("planks"), v.growth(w.id).given], [55, {"planks": 5}])
	assert_eq(v.handle_bring(A, w.id, "planks", 999), "")
	assert_eq([inv.count("planks"), v.growth(w.id).given], [12, {"planks": 48}], "no more than is wanted")
	assert_eq(v.handle_bring(A, w.id, "planks", 1), "no_need")
	assert_true(w.sent.has([A, &"bring_done", ["no_need"]]))
	assert_true(w.sent.any(func(s: Array) -> bool: return s[0] == B and s[1] == &"villages_now" and s[2][0][w.id][2].given == {"planks": 48}), "everyone sees it")
	_free(w)


func test_a_village_builds_and_somebody_moves_in() -> void:
	var w := _world()
	var v: VillageSync = w.v
	_bring_all(w, A)
	var g := v.growth(w.id)
	assert_true(g.site >= 0 and not g.open, "they begin at once")
	assert_eq(w.news.size(), 1)
	assert_eq(v.handle_bring(A, w.id, "planks", 1), "no_need")
	var b := VillageGrowth.building(SEED, w.p, 0, g.site)
	# With somebody near, block by block.
	w.bodies[A].global_position = Vector3(b.at) + Vector3(5, 1, 4)
	var before: int = v._work[w.id].size()
	v.lay()
	assert_true(before - v._work[w.id].size() in range(1, VillageGrowth.SITES), "a few at a time")
	assert_true(_build(w) < 400)
	g = v.growth(w.id)
	assert_eq([g.n, g.site, (g.sites as Array).size(), g.given, g.open], [1, -1, 1, {}, false])
	for cell: Vector3i in b.structure.blocks:
		assert_eq(w.c.block_at(b.at + cell), b.structure.blocks[cell], str(cell))
	var key := "%s:person%d" % [v.awake[w.id].home, VillageGrowth.FIRST]
	assert_true(w.n.residents.has(key), "somebody lives there")
	var who: String = w.n.display_name(key)
	assert_false(w.people.any(func(o: Dictionary) -> bool: return str(o.display_name).get_slice(" ", 0) == who.get_slice(" ", 0)), "with a name of their own")
	assert_true(w.news.back().contains(who), w.news.back())
	assert_eq(v.grown_by("id%d" % A), ["%s/0" % w.id])
	assert_eq(v.grown_by("id%d" % B), [])
	# They rest, then dream of the next one.
	assert_eq(v.handle_bring(A, w.id, "planks", 1), "no_need")
	w.day += 1.1
	v.tick()
	assert_true(v.growth(w.id).open)
	# They swap things, too.
	var t := TradeSync.new()
	t.transport = v.transport
	host.add_child(t)
	t.setup(SEED, w.c, v, 1)
	var offers := t.offers_of(key)
	assert_eq(offers.size(), 3)
	assert_true((Trades.data().offers.loom as Array).any(func(o: Array) -> bool: return o[0] == offers[0].want and o[2] == offers[0].give))
	t.free()
	_free(w)


func test_a_village_can_be_grown_to_the_end() -> void:
	var w := _world()
	for n in VillageGrowth.steps().size():
		w.day += 2.0
		w.v.tick()
		_bring_all(w, A if n % 2 == 0 else B)
		_build(w)
		assert_eq(w.v.growth(w.id).n, n + 1)
	var g: Dictionary = w.v.growth(w.id)
	w.day += 5.0
	w.v.tick()
	assert_false(w.v.growth(w.id).open, "nothing more is asked for")
	var used := {}
	for s: int in g.sites:
		used[s] = true
	assert_eq(used.size(), VillageGrowth.steps().size(), "each in a place of its own")
	var names := {}
	for r: Dictionary in w.n.residents.values():
		names[str(r.npc.display_name).get_slice(" ", 0)] = true
	assert_eq(names.size(), w.n.residents.size(), "no two are called the same")
	_free(w)


func test_what_players_built_stays() -> void:
	var w := _world()
	var b := VillageGrowth.building(SEED, w.p, 0, 0)
	var mine: Vector3i = b.at + Vector3i(5, 1, 5)
	w.c.world_edit(mine, BlockLibrary.STONE_BRICKS)
	_bring_all(w, A)
	assert_true(w.v.growth(w.id).site != 0, "another place is found")
	# Something put in the way while they build stays as well.
	b = VillageGrowth.building(SEED, w.p, 0, w.v.growth(w.id).site)
	var late: Vector3i = b.at + Vector3i(5, 4, 5)
	w.v._work.clear()
	w.c.world_edit(late, BlockLibrary.STONE_BRICKS)
	w.v.tick()
	_build(w)
	assert_eq([w.c.block_at(mine), w.c.block_at(late)], [BlockLibrary.STONE_BRICKS, BlockLibrary.STONE_BRICKS])
	_free(w)


func test_nobody_is_built_in() -> void:
	var w := _world()
	_bring_all(w, A)
	var b := VillageGrowth.building(SEED, w.p, 0, w.v.growth(w.id).site)
	w.way = [Vector3(b.at) + Vector3(0.5, 1, 0.5), Vector3(b.at) + Vector3(5.5, 1, 1.5)]
	for i in 200:
		w.v.lay()
	for at: Vector3 in w.way:
		assert_true(BlockLibrary.walk_through(w.c.block_at(Vector3i(at.floor()))))
	assert_eq(w.v.growth(w.id).n, 0, "they wait for whoever stands there")
	w.way = []
	_build(w)
	assert_eq(w.v.growth(w.id).n, 1)
	_free(w)


func test_growing_is_saved_and_goes_on() -> void:
	var w := _world()
	_bring_all(w, A)
	for i in 5:
		w.v.lay()
	var saved: Variant = JSON.parse_string(JSON.stringify(w.v.to_save()))
	var site: int = w.v.growth(w.id).site
	var board: Vector3i = w.v.growth(w.id).board
	var edits: WorldEditLog = w.c.edit_log
	_free(w)
	var again := _world(saved, edits)
	assert_eq([again.v.growth(again.id).site, again.v.growth(again.id).board], [site, board])
	_build(again)
	assert_eq(again.v.growth(again.id).n, 1)
	var b := VillageGrowth.building(SEED, again.p, 0, site)
	for cell: Vector3i in b.structure.blocks:
		assert_eq(again.c.block_at(b.at + cell), b.structure.blocks[cell], str(cell))
	assert_eq(again.v.grown_by("id%d" % A), ["%s/0" % again.id])
	_free(again)
	# Nonsense in a save does no harm.
	for bad: Variant in [{"grown": 99}, {"grown": 2, "sites": [1, 1, "x", 77]}, {"site": 55, "given": 3}, {"given": {"planks": -4, "dirt": 9}, "board": [1, 2]}, {"ready": "soon", "makers": [3, {"a": 1}]}]:
		var one: Dictionary = VillageSync._growth_from(bad)
		assert_true(one.grown == (one.sites as Array).size() and one.site < VillageGrowth.SITES and (one.given as Dictionary).is_empty() and one.board == null, str(bad))


func test_guests_see_the_same() -> void:
	var w := _world()
	_bring_all(w, A)
	_build(w)
	var g := VillageSync.new()
	g.transport = func(_peer: int, _m: StringName, _a: Array) -> void: pass
	var n := NpcSync.new()
	host.add_child(n)
	n.setup(SEED, null, null, 0, {"nobody": {}})
	n.add_village(w.p.structures[0], w.people)
	host.add_child(g)
	g.set_process(false)
	g.setup(SEED, w.c, n, 0)
	g.wake(w.p, w.people)
	var told: Array = []
	g.news_told.connect(func(text: String) -> void: told.append(text))
	for bad: Variant in [{w.id: [0, true]}, {w.id: [0, true, {}]}, {w.id: [0, true, {"n": 99, "given": {}, "open": true, "site": -1, "sites": [], "board": null}]}, 5]:
		g.villages_now(bad)
	assert_eq(g.growth(w.id), {})
	g.villages_now({w.id: w.v.asked[w.id]})
	assert_eq(told, [], "what was there before is no news")
	var key := "%s:person%d" % [g.awake[w.id].home, VillageGrowth.FIRST]
	assert_true(n.residents.has(key))
	assert_eq(n.display_name(key), w.n.display_name(key))
	g.free()
	n.free()
	_free(w)


func test_the_board_window() -> void:
	var w := _world()
	var panel := GrowthPanel.new()
	panel.setup(w.v, ItemRegistry.load_file(), w.c.inventories[A])
	host.add_child(panel)
	panel.open_for("nowhere")
	assert_false(panel.is_open())
	panel.open_for(w.id)
	assert_true(panel.is_open())
	assert_eq(panel._list.get_child_count(), VillageGrowth.needs(0).size())
	_bring_all(w, A)
	assert_eq(panel._list.get_child_count(), 0, "all there")
	panel.set_open(false)
	panel.free()
	_free(w)
