extends "res://tests/base_test.gd"
## S8-1: swapping with the people of a village: fair offers that change by the day, all or nothing, shared by everyone.

const SEED := 12345
const A := 2


func _village() -> Dictionary:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	return Villages.near(SEED, Vector2.ZERO, 2600.0)[0]


func _world(saved: Variant = null) -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	c.inventories[A] = Inventory.new(reg)
	var p := _village()
	var people := VillagePeople.people(SEED, p)
	var n := NpcSync.new()
	host.add_child(n)
	n.setup(SEED, null, null, 1, {"nobody": {}})
	n._hour_override = 12.9
	n.add_village(p.structures[0], people)
	var w := {"c": c, "n": n, "p": p, "sent": [], "day": 10.0, "body": Node3D.new()}
	host.add_child(w.body)
	var v := VillageSync.new()
	v.transport = func(_peer: int, _m: StringName, _a: Array) -> void: pass
	v.now = func() -> float: return w.day
	host.add_child(v)
	v.set_process(false)
	v.setup(SEED, c, n, 1)
	v.wake(p, people)
	var t := TradeSync.new()
	t.transport = func(peer: int, m: StringName, a: Array) -> void: w.sent.append([peer, m, a.duplicate(true)])
	t.player_for = func(id: int) -> Node3D: return w.body if id == A else null
	host.add_child(t)
	t.set_process(false)
	t.setup(SEED, c, v, 1, saved)
	w["v"] = v
	w["t"] = t
	w["key"] = "%s:person0" % (p.structures[0] as StructurePlacer.Placement).id
	w.body.global_position = n.where(w.key).pos
	return w


func _free(w: Dictionary) -> void:
	for node: String in ["t", "v", "n", "c", "body"]:
		w[node].free()


func test_every_offer_is_fair_and_known() -> void:
	var reg := ItemRegistry.load_file()
	var d := Trades.data()
	var works := {"square": true}
	for style: Dictionary in Villages.STYLES.values():
		for plot: String in style.plots:
			works[plot] = true
	for at: String in works:
		assert_true((d.offers[at] as Array).size() > int(d.shown) + 1, at)
		for o: Array in d.offers[at]:
			for k: int in [0, 2]:
				assert_true(reg.has_item(o[k]) and int(o[k + 1]) in range(1, reg.max_stack(o[k]) + 1), str(o))
				assert_true(d.worth.has(o[k]), "%s has a worth" % o[k])
			var gets := float(d.worth[o[2]]) * int(o[3])
			var gives := float(d.worth[o[0]]) * int(o[1])
			assert_true(gets <= gives, "nobody gets rich by going round: %s" % [o])
			assert_true(gets >= gives * 0.65, "nor is it a bad deal: %s" % [o])


func test_offers_change_by_the_day() -> void:
	var p := _village()
	var seen := {}
	for day in 20:
		var now := Trades.offers(SEED, p, 1, day, false)
		assert_eq(now.size(), 3)
		assert_eq(str(now), str(Trades.offers(SEED, p, 1, day, false)), "the same on every PC")
		assert_eq(str(now), str(Trades.offers(SEED, p, 1, day, true).slice(0, 3)), "a stall adds one and changes none")
		var wants := {}
		for o in now:
			wants[str(o)] = true
			seen[str(o)] = true
		assert_eq(wants.size(), 3, "three different ones")
	assert_eq(seen.size(), (Trades.data().offers[Villages.work_of(p.biome, 1)] as Array).size(), "all of them come round")


func test_a_swap_is_all_or_nothing_and_runs_out() -> void:
	var w := _world()
	var t: TradeSync = w.t
	var inv: Inventory = w.c.inventories[A]
	assert_eq(t.day, 10)
	var o := t.offers_of(w.key)[0]
	assert_eq(o.left, 3)
	assert_eq(t.handle_swap(A, w.key, 0, 10), "not_enough")
	for bad: Array in [[7, 0, 10], [w.key, "0", 10], [w.key, 0, null]]:
		assert_eq(t.handle_swap(A, bad[0], bad[1], bad[2]), "malformed")
	for bad: Array in [[w.key, 9, 10], [w.key, -1, 10], [w.key, 0, 9], ["watchtower:wren", 0, 10]]:
		assert_eq(t.handle_swap(A, bad[0], bad[1], bad[2]), "gone", str(bad))
	inv.add(o.want, o.want_count * 4)
	w.body.global_position += Vector3(20, 0, 0)
	assert_eq(t.handle_swap(A, w.key, 0, 10), "too_far")
	assert_eq(inv.count(o.want), o.want_count * 4, "still theirs")
	w.body.global_position -= Vector3(20, 0, 0)
	for i in 3:
		assert_eq(t.handle_swap(A, w.key, 0, 10), "")
	assert_eq([inv.count(o.want), inv.count(o.give)], [o.want_count, o.give_count * 3])
	assert_eq(t.handle_swap(A, w.key, 0, 10), "gone", "none left today")
	assert_eq(w.sent.back(), [A, &"swap_done", ["gone"]])
	assert_true(w.sent.has([A, &"trades_now", [10, {"%s/0/0" % w.p.id: 3}, []]]), "everyone knows")
	# Saved and opened again on the same day; then a new one.
	var saved: Variant = JSON.parse_string(JSON.stringify(t.to_save()))
	_free(w)
	var again := _world(saved)
	assert_eq(again.t.offers_of(again.key)[0].left, 0)
	again.day = 11.2
	again.t.tick()
	assert_eq(again.t.offers_of(again.key)[0].left, 3)
	assert_eq(again.t.offers_of("watchtower:wren"), [] as Array[Dictionary])
	again.t.load_saved({"day": "x", "done": {"a": -2, "b": 99, "c": "x"}})
	assert_eq([again.t.day, again.t.done], [0, {"b": 3}])
	again.t.load_saved(7)
	_free(again)


func test_the_shop_of_a_town_is_shut_at_night() -> void:
	var w := _world()
	var t: TradeSync = w.t
	t.towns = TownSync.new()
	t.towns.towns["h1_1"] = {"middle": Vector3i.ZERO, "folk": [[0, "shop", [], []], [1, "garden", [], []]]}
	for h: float in [12.0, 23.0]:
		t.villages.npcs._hour_override = h
		assert_eq([t.closed("town_h1_1:person0"), t.closed("town_h1_1:person1"), t.closed(w.key)], [h > 20.0, false, false])
	assert_eq(t.handle_swap(1, "town_h1_1:person0", 0, t.day), "closed")
	t.villages.npcs._hour_override = -1.0
	t.towns.free()
	_free(w)


func test_a_full_pack_keeps_what_it_has() -> void:
	var w := _world()
	var inv: Inventory = w.c.inventories[A]
	var o: Dictionary = w.t.offers_of(w.key)[0]
	inv.add(o.want, 64 * inv.slot_count())
	assert_eq(w.t.handle_swap(A, w.key, 0, 10), "no_space")
	assert_eq(inv.count(o.want), 64 * inv.slot_count())
	_free(w)


func test_a_stall_brings_one_more_offer() -> void:
	var w := _world()
	assert_eq(w.t.offers_of(w.key).size(), 3)
	w.v._town(w.p.id).built = 3
	w.t.tick()
	assert_eq(w.t.stalls, [w.p.id])
	assert_eq(w.t.offers_of(w.key).size(), 4)
	w.t.trades_now("x", [], 3)
	assert_eq(w.t.day, 10, "nonsense is ignored")
	w.t.trades_now(12, {"a": 1, 5: 2}, ["v", 4])
	assert_eq([w.t.day, w.t.done, w.t.stalls], [12, {"a": 1}, ["v"]])
	_free(w)


func test_the_window_shows_the_offers_and_makes_the_swap() -> void:
	var w := _world()
	var mine: Inventory = w.c.inventories[BuildingController.LOCAL_PLAYER_ID]
	w.t.player_for = func(_id: int) -> Node3D: return w.body
	var panel := TradePanel.new()
	panel.setup(w.t, ItemRegistry.load_file(), mine)
	host.add_child(panel)
	panel.open_for("watchtower:wren")
	assert_false(panel.is_open(), "only village people swap")
	panel.open_for(w.key)
	assert_true(panel.is_open())
	assert_eq(panel._list.get_child_count(), 3)
	var o: Dictionary = w.t.offers_of(w.key)[0]
	var button := func() -> Button: return panel._list.get_child(0).get_children().filter(func(n: Node) -> bool: return n is Button)[0]
	assert_true(button.call().disabled)
	mine.add(o.want, o.want_count)
	assert_false(button.call().disabled)
	(button.call() as Button).pressed.emit()
	assert_eq(mine.count(o.give), o.give_count)
	assert_eq(panel._told.text, Strings.t("trade.done"))
	panel.set_open(false)
	panel.free()
	_free(w)
