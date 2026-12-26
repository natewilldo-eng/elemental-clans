extends "res://tests/base_test.gd"
## S6-9: villages that take notice: favors, thanks, news of what was mended, and a square that grows prettier.

const SEED := 12345
const A := 2
const B := 3


func _village() -> Dictionary:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	return Villages.near(SEED, Vector2.ZERO, 2600.0)[0]


func _world(saved: Variant = null) -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	var p := _village()
	var people := VillagePeople.people(SEED, p)
	var n := NpcSync.new()
	host.add_child(n)
	n.setup(SEED, null, null, 1, {"nobody": {}})
	n._hour_override = 12.9
	n.add_village(p.structures[0], people)
	var signs := SignSync.new()
	signs.transport = func(_peer: int, _m: StringName, _a: Array) -> void: pass
	host.add_child(signs)
	signs.setup(c, 1)
	signs.set_process(false)
	var w := {"c": c, "n": n, "signs": signs, "p": p, "id": p.id, "people": people, "bodies": {}, "sent": [], "day": 10.0, "mended": {}, "reg": reg}
	for peer: int in [A, B]:
		var b := Node3D.new()
		host.add_child(b)
		b.global_position = Vector3(p.center.x, p.floor + 1, p.center.y)
		w.bodies[peer] = b
		c.inventories[peer] = Inventory.new(reg)
	var v := VillageSync.new()
	v.transport = func(peer: int, m: StringName, a: Array) -> void: w.sent.append([peer, m, a])
	n.transport = v.transport
	v.signs = signs
	v.player_for = func(id: int) -> Node3D: return w.bodies.get(id)
	v.id_for = func(id: int) -> String: return "id%d" % id
	v.name_for = func(id: int) -> String: return {A: "Ellie", B: "Sam"}.get(id, "")
	v.now = func() -> float: return w.day
	v.places = func() -> Dictionary: return w.mended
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


## The resident asking now, with `peer` beside them.
func _asker(w: Dictionary, peer: int) -> String:
	for key: String in w.n.residents:
		if not w.v.favor_at(key).is_empty():
			w.bodies[peer].global_position = w.n.where(key).pos
			return key
	return ""


func _do_favor(w: Dictionary, peer: int) -> void:
	var key := _asker(w, peer)
	var f: Dictionary = w.v.favor_at(key)
	w.c.inventories[peer].add(f.item, f.count)
	assert_eq(w.v.handle_give(peer, key, f.n), "")
	w.day += 1.0
	w.v.tick()


func test_every_favor_can_be_asked_and_answered() -> void:
	var reg := ItemRegistry.load_file()
	var d := Favors.data()
	var works := {}
	for style: Dictionary in Villages.STYLES.values():
		for plot: String in style.plots:
			works[plot] = true
	works["square"] = true
	for at: String in works:
		assert_true((d.favors[at] as Array).size() >= 3, at)
		for f: Dictionary in d.favors[at]:
			assert_true(reg.has_item(f.item) and int(f.count) <= reg.max_stack(f.item), str(f.item))
			assert_true(str(f.ask).contains("{items}") and str(f.thanks).contains("{name}"), f.ask)
	for g: Dictionary in d.gifts:
		assert_true(reg.has_item(g.item) and int(g.count) <= reg.max_stack(g.item), str(g.item))
	for kind: String in Booklet.data().pages.mends:
		assert_true(kind == "jeep" or (d.news.has(kind) and (d.news[kind].lines as Array).size() >= 2), kind)
	for line: String in d.point + d.waiting + d.friend:
		assert_false(DialogueValidator.new() == null or line.length() > 220, line)
	var p := _village()
	var people := Villages.people_count(SEED, p.center)
	for n in 30:
		var f := Favors.favor(SEED, p, n)
		assert_eq(str(f), str(Favors.favor(SEED, p, n)), "the same on every PC")
		assert_true(f.who < people and f.who != Favors.favor(SEED, p, n + 1).who, "they take turns")
		assert_true(f.item != Favors.favor(SEED, p, n + people).item, "nobody asks the same thing twice running")


func test_a_favor_changes_hands_all_or_nothing() -> void:
	var w := _world()
	var key := _asker(w, A)
	var f: Dictionary = w.v.favor_at(key)
	var inv: Inventory = w.c.inventories[A]
	assert_true(w.n.residents[key].body.asking, "a mark over their head")
	assert_eq(w.v.handle_give(A, key, 0), "not_enough")
	assert_true(w.sent.has([A, &"give_refused", ["not_enough"]]))
	assert_eq(w.v.handle_give(A, 7, 0), "malformed")
	assert_eq(w.v.handle_give(A, key, "0"), "malformed")
	assert_eq(w.v.handle_give(A, key, 1), "gone", "not that one")
	inv.add(f.item, f.count)
	w.bodies[A].global_position += Vector3(20, 0, 0)
	assert_eq(w.v.handle_give(A, key, 0), "too_far")
	assert_eq(inv.count(f.item), f.count, "still theirs")
	_asker(w, A)
	var helped: Array = []
	w.v.helped.connect(func(peer: int, id: String, _g: Dictionary) -> void: helped.append([peer, id]))
	assert_eq(w.v.handle_give(A, key, 0), "")
	assert_eq([inv.count(f.item) - (f.gift.count if f.gift.item == f.item else 0), inv.count(f.gift.item) >= f.gift.count], [0, true])
	assert_eq(helped, [[A, "%s/0" % w.id]])
	var line: Array = w.sent.filter(func(m: Array) -> bool: return m[1] == &"npc_line").back()
	assert_eq([line[0], line[2][0]], [A, key])
	assert_true(str(line[2][1]).contains("Ellie") and not str(line[2][1]).contains("{"), line[2][1])
	assert_true(w.sent.any(func(s: Array) -> bool: return s[0] == B and s[1] == &"villages_now" and s[2][0][w.id].slice(0, 2) == [1, false]), "everyone knows")
	assert_eq(_asker(w, B), "", "a rest between favors")
	assert_eq(w.v.handle_give(B, key, 0), "gone", "only once")
	w.day += 0.5
	w.v.tick()
	assert_true(_asker(w, B) not in ["", key], "somebody else is asking")
	_free(w)


func test_a_full_pack_loses_nothing() -> void:
	var w := _world()
	var key := _asker(w, A)
	var f: Dictionary = w.v.favor_at(key)
	var inv: Inventory = w.c.inventories[A]
	var most: int = w.reg.max_stack(f.item)
	inv.add(f.item, most * inv.slot_count())  # (what is asked leaves no slot free)
	if most > f.count:
		assert_eq(w.v.handle_give(A, key, 0), "no_space")
		assert_eq(inv.count(f.item), most * inv.slot_count())
	_free(w)


func test_people_ask_remember_and_pass_on_news() -> void:
	var w := _world()
	var key := _asker(w, A)
	var f: Dictionary = w.v.favor_at(key)
	assert_true(w.v.line_for(A, key, "greet").contains(f.words), "they say what they need")
	var other: String = w.n.residents.keys().filter(func(k: String) -> bool: return k != key)[0]
	assert_eq(w.v.line_for(A, other, "greet"), "", "the others greet as ever")
	assert_eq(w.v.line_for(A, "watchtower:wren", "greet"), "", "not a villager")
	assert_true(w.v.heard_at(other).is_empty())
	var c: Vector2i = w.p.center
	w.mended = {"library/repair": {"kind": "library", "at": Vector3i(c.x + 300, 40, c.y), "mended": true},
		"far/deck": {"kind": "bridge_ruin_long", "at": Vector3i(c.x + 5000, 40, c.y), "mended": true},
		"near/lamp": {"kind": "lighthouse", "at": Vector3i(c.x, 40, c.y + 90), "mended": false}}
	w.v.tick()
	assert_eq(w.v.heard_at(other), [Favors.data().news.library.told], "what is near and mended, and only that")
	var said := {}
	for i in 200:
		said[w.v.line_for(A, other, "chat")] = true
	assert_true(said.has(Favors.data().news.library.lines[0]) and said.has(""), "now and then they speak of it")
	assert_true(said.keys().any(func(l: String) -> bool: return l.contains(w.people[f.who].display_name)), "and of who needs a hand")
	_do_favor(w, A)
	var greeted := {}
	for i in 60:
		for k: String in w.n.residents:
			if w.v.favor_at(k).is_empty():
				greeted[w.v.line_for(A, k, "greet")] = true
				assert_eq(w.v.line_for(B, k, "greet"), "", "Sam has not helped yet")
	assert_true(greeted.keys().any(func(l: String) -> bool: return l.contains("Ellie")), "a friend is known by name")
	_free(w)


func test_the_square_grows_prettier_and_players_blocks_are_left_alone() -> void:
	var w := _world()
	var o := Vector3i(w.p.center.x, w.p.floor, w.p.center.y)
	assert_eq(w.c.block_at(o + Favors.SIGN_AT), TerrainGenerator.AIR)
	w.c.world_edit(o + Vector3i(4, 1, -4), BlockLibrary.LANTERN)  # somebody's lamp where a flower would go
	_do_favor(w, A)
	assert_eq(w.signs.words[o + Favors.SIGN_AT], "Thank you, Ellie!")
	_do_favor(w, B)
	assert_eq(w.signs.words[o + Favors.SIGN_AT], "Thank you, Ellie and Sam!")
	w.signs.write(o + Favors.SIGN_AT, "Our words")
	for i in 8:
		_do_favor(w, B)
	assert_eq(w.signs.words[o + Favors.SIGN_AT], "Our words", "what a player wrote stays")
	assert_eq(w.v.towns[w.id].built, 4)
	assert_eq(w.c.block_at(o + Vector3i(4, 1, -4)), BlockLibrary.LANTERN)
	assert_eq([w.c.block_at(o + Vector3i(3, 0, -4)), w.c.block_at(o + Vector3i(3, 1, -4))], [TerrainGenerator.GRASS, TerrainGenerator.FLOWER])
	assert_eq(w.c.block_at(o + Vector3i(-5, 1, -3)), BlockLibrary.TABLE)
	assert_eq(w.c.block_at(o + Vector3i(6, 1, 6)), BlockLibrary.SKYSTONE_LAMP)
	w.c.world_edit(o + Vector3i(6, 1, 6), TerrainGenerator.AIR)
	w.v.tick()
	assert_eq(w.c.block_at(o + Vector3i(6, 1, 6)), TerrainGenerator.AIR, "taken away, it stays away")
	# Saved and opened again.
	var saved: Variant = JSON.parse_string(JSON.stringify(w.v.to_save()))
	_free(w)
	var again := _world(saved)
	assert_eq([again.v.towns[again.id].done, again.v.towns[again.id].built, again.v.towns[again.id].helpers], [10, 4, {"id2": "Ellie", "id3": "Sam"}])
	again.v.load_saved({"news": [], "towns": {"x": 3, "y": {"done": -5, "since": "soon", "helpers": [1], "built": 99}}})
	assert_eq(again.v.towns, {"y": {"done": 0, "since": 0.0, "helpers": {}, "built": 4, "sign": ""}.merged(VillageSync._growth_from({}))})
	var grown: Dictionary = again.v.growth(again.id)
	again.v.villages_now({"a": [1, "yes", grown], 4: [1, true, grown], "b": [2, true, grown]})
	assert_eq([again.v.asked.has("a"), again.v.asked.b], [false, [2, true, grown]])
	_free(again)


func test_what_is_added_keeps_out_of_everyones_way() -> void:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var parts := {}
	for i in (Favors.data().stages as Array).size():
		var more := Favors.decorations(i)
		assert_false(more.is_empty(), str(i))
		for at: Vector3i in more:
			assert_false(parts.has(at), "nothing twice at %s" % at)
			parts[at] = more[at]
	var mid := Vector3(Villages.MID, 0, Villages.MID)
	for v: Dictionary in Villages.near(SEED, Vector2.ZERO, 2600.0):
		var s: Structure = (v.structures[0] as StructurePlacer.Placement).structure
		for at: Vector3i in parts:
			if at.y > 0:
				assert_true(s.block_at(at + Vector3i(mid)) in [TerrainGenerator.AIR, TerrainGenerator.FLOWER], "room at %s in %s" % [at, v.biome])
		for m in s.markers_of("npc_spot"):
			for leg: Dictionary in NpcRoute.from_marker(m).legs:
				var path: Array[Vector3] = leg.path
				for i in range(1, path.size()):
					for k in ceili(path[i].distance_to(path[i - 1])) + 1:
						var cell := Vector3i((path[i - 1].move_toward(path[i], k) - mid).round())
						assert_false(cell.y > 0 and (parts.has(cell) or parts.has(cell + Vector3i.UP)), "%s in the way of %s" % [cell, m.id])
