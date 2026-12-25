extends "res://tests/base_test.gd"
## S7-5: cooking at a hearth and eating: what each dish does, what the host refuses, and that nobody ever has to.

const SEED := 12345


func _world(sent: Array) -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	c.inventories[7] = Inventory.new(reg)
	host.add_child(c)
	var h := HealthSync.new()
	h.transport = func(_p: int, _m: StringName, _a: Array) -> void: pass
	host.add_child(h)
	h.set_process(false)
	h.setup(1)
	h.join(1)
	h.join(7)
	var f := FoodSync.new()
	f.setup(c, h, 1)
	f.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	host.add_child(f)
	f.set_process(false)
	h.warm = f.is_warm
	return {"f": f, "h": h, "c": c}


func _free(w: Dictionary) -> void:
	for n: Node in w.values():
		n.free()


func test_every_dish_is_an_item_made_at_a_hearth_that_does_something() -> void:
	var reg := ItemRegistry.load_file()
	var crafter := Crafter.load_file(reg)
	assert_eq(Meals.ids().size(), 11)
	var pictures := {}
	for id: String in Meals.ids():
		assert_true(reg.has_item(id), id)
		assert_eq(reg.block_id(id), -1)
		assert_true(id == "honey" or crafter.recipes[id if id != "smoked_fish" else "smoked_trout"].station == "hearth", "%s: cooked, or from a village (S8-1)" % id)
		assert_true(Meals.hearts(id) > 0 or Meals.EFFECTS.any(func(e: String) -> bool: return Meals.seconds(id, e) > 0.0), "%s does something" % id)
		assert_true(Meals.line(id) != "" and not Meals.line(id).contains("{"), Meals.line(id))
		assert_true(not crafter.recipes.has(id) or InventoryScreen.row_text(crafter, {"id": id, "ready": true, "missing": {}, "error": ""}).contains(Meals.line(id)))
		pictures[ItemIcons.image_for(id, reg).get_data()] = true
	assert_eq(pictures.size(), 11, "each has its own picture")
	assert_false(Meals.is_food("berries") or Meals.is_food("") or Meals.is_food("pet_biscuit"))
	assert_true(Meals.speed({"quick": 1.0}) > 1.0 and Meals.speed({"quick": 1.0}) <= 1.2, "a little")
	assert_eq(Meals.speed({"warm": 5.0}), 1.0)


func test_the_hearth_is_a_place_to_cook_that_gives_light() -> void:
	var reg := ItemRegistry.load_file()
	var inv := Inventory.new(reg)
	inv.add("stone", 6)
	inv.add("log", 2)
	inv.add("clover", 2)
	var crafter := Crafter.load_file(reg)
	assert_true(crafter.craft(inv, "hearth", ["workbench"]).ok)
	assert_eq(crafter.can_craft(inv, "clover_tea", ["workbench", "kiln"]), "missing_station")
	assert_true(crafter.craft(inv, "clover_tea", ["hearth"]).ok)
	var c := BuildingController.new()
	c.setup(SEED, reg, inv)
	c.world_edit(Vector3i(5, 40, 5), BlockLibrary.HEARTH)
	assert_eq(CraftSync.stations_near(c, Vector3(6, 40, 5)), ["hearth"])
	c.free()
	assert_eq(reg.item_for_block(BlockLibrary.HEARTH), "hearth")
	assert_true(BlockLibrary.block_ids().has(BlockLibrary.HEARTH) and BlockLibrary.HEARTH <= BlockLibrary.LAST_ID)
	assert_true(BlockLightData.load_file(reg).gives_light(BlockLibrary.HEARTH))
	assert_eq(InventoryScreen.station_tag("hearth"), "  " + Strings.t("ui.craft.hearth_tag"))
	assert_eq(InventoryScreen.station_line(["hearth"]), Strings.t("ui.craft.at_hearth"))
	assert_true(InventoryScreen.station_line(["hearth", "workbench"]).begins_with(Strings.t("ui.craft.at_workbench")))


func test_a_guest_eats_what_is_in_their_hand() -> void:
	var sent: Array = []
	var w := _world(sent)
	var f: FoodSync = w.f
	var inv: Inventory = w.c.inventories[7]
	inv.add("dirt", 1)
	inv.add("winter_stew", 2)
	w.h.hurt(7, 6, "fall")
	assert_eq(f.handle_eat(7, 1, "winter_stew", 1000), "")
	assert_eq(inv.count("winter_stew"), 1)
	assert_eq(w.h.hearts[7], 8, "two hearts back")
	assert_true(f.is_warm(7) and not f.is_warm(1))
	assert_eq(sent.back()[0], 7)
	assert_eq(sent.back()[1], &"meal_now")
	var g := FoodSync.new()
	g.setup(w.c, null, 0)
	host.add_child(g)
	g.set_process(false)
	var ate: Array = []
	g.ate.connect(func(item: String) -> void: ate.append(item))
	g.receive_meal(sent.back()[2][0], sent.back()[2][1])
	assert_eq(ate, ["winter_stew"])
	assert_true(Meals.speed(g.mine) > 1.0)
	# It wears off, on both.
	var over := [0]
	g.changed.connect(func() -> void: over[0] += 1)
	f.tick(419.0)
	g.tick(419.0)
	assert_true(f.is_warm(7) and MealBar.text_for(g.mine).contains("0:01"), MealBar.text_for(g.mine))
	f.tick(2.0)
	g.tick(2.0)
	assert_false(f.is_warm(7))
	assert_eq(g.mine, {})
	assert_eq(over[0], 1, "the player is told once, to walk as always")
	# Nonsense from a host changes nothing.
	for odd: Array in [["x", "winter_stew"], [{}, 5], [{"quick": 9}, "dirt"], [{"quick": INF, "warm": "y"}, "berry_tart"]]:
		g.receive_meal(odd[0], odd[1])
	assert_eq(g.mine, {})
	g.free()
	_free(w)


func test_what_the_host_refuses() -> void:
	var sent: Array = []
	var w := _world(sent)
	var f: FoodSync = w.f
	var inv: Inventory = w.c.inventories[7]
	inv.add("reed_bread", 2)
	inv.add("berry_tart", 3)
	inv.add("dirt", 1)
	for odd: Array in [["0", "reed_bread"], [0, null], [0, "dirt"], [2, "dirt"], [0, "nothing"]]:
		assert_eq(f.handle_eat(7, odd[0], odd[1], 0), "malformed")
	assert_eq(f.handle_eat(9, 0, "reed_bread", 0), "no_player")
	assert_eq(f.handle_eat(7, 1, "reed_bread", 1000), "no_item", "it is in another slot")
	assert_eq(f.handle_eat(7, -1, "reed_bread", 2000), "no_item")
	assert_eq(f.handle_eat(7, 500, "reed_bread", 3000), "no_item")
	assert_eq(f.handle_eat(7, 0, "reed_bread", 4000), "full", "all hearts there: it is not wasted")
	w.h.hurt(7, 1, "fall")
	assert_eq(f.handle_eat(7, 0, "reed_bread", 5000), "")
	assert_eq(w.h.hearts[7], Hearts.MAX, "never more than all")
	assert_eq(f.handle_eat(7, 1, "berry_tart", 6000), "")
	assert_eq(f.handle_eat(7, 1, "berry_tart", 6100), "too_fast")
	assert_eq(f.handle_eat(7, 1, "berry_tart", 7000), "full", "one at a time")
	f.tick(100.0)
	assert_eq(f.handle_eat(7, 1, "berry_tart", 8000), "")
	assert_eq(f.left[7], {"quick": 240.0}, "the longer of the two, never the sum")
	assert_eq(inv.count("berry_tart"), 1)
	w.h.hurt(7, 10, "fall")
	assert_eq(f.handle_eat(7, 0, "reed_bread", 9000), "no_player", "not while they are dazed")
	f.forget(7)
	assert_eq(f.left, {})
	# In a Peaceful world there are no hearts to give back.
	w.h.daze_left.clear()
	w.h.set_level(Difficulty.PEACEFUL)
	assert_eq(f.handle_eat(7, 0, "reed_bread", 10000), "full")
	_free(w)


func test_warm_players_mend_faster() -> void:
	var w := _world([])
	(w.c.inventories[7] as Inventory).add("pine_tea", 1)
	assert_eq(w.f.handle_eat(7, 0, "pine_tea", 1000), "")
	for peer: int in [1, 7]:
		w.h.hurt(peer, 8, "fall")
	w.h.tick(Hearts.REFILL_DELAY + Hearts.REFILL_SECONDS * 2.0)
	assert_eq(w.h.hearts[1], 4)
	assert_eq(w.h.hearts[7], 6, "twice as fast")
	_free(w)


func test_eating_takes_from_the_hand() -> void:
	var inv := Inventory.new(ItemRegistry.load_file())
	inv.add("dirt", 70)
	assert_eq([inv.slot(0).count, inv.slot(1).count], [64, 6])
	assert_true(inv.take_from(0, 1))
	assert_eq([inv.slot(0).count, inv.slot(1).count], [63, 6])
	assert_false(inv.take_from(1, 7))
	assert_true(inv.take_from(1, 6))
	assert_eq(inv.slot(1), {})
	assert_false(inv.take_from(1, 1) or inv.take_from(-1, 1) or inv.take_from(0, 0))
