extends "res://tests/base_test.gd"
## S7-20: hunger: how it runs down, what an empty stomach costs (never more than three hearts, never the last), eating, saving.

const A := "0123456789abcdef0123456789abcdef"
const B := "fedcba9876543210fedcba9876543210"


func _world(sent: Array) -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(12345, reg, Inventory.new(reg))
	c.inventories[7] = Inventory.new(reg)
	host.add_child(c)
	var h := HealthSync.new()
	h.transport = func(_p: int, _m: StringName, _a: Array) -> void: pass
	h.players_info = func() -> Dictionary: return {1: {"id": A}, 7: {"id": B}}
	host.add_child(h)
	h.set_process(false)
	h.setup(1)
	h.set_level(Difficulty.NORMAL)
	h.join(1)
	h.join(7)
	var u := HungerSync.new()
	u.setup(h, 1)
	u.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	host.add_child(u)
	u.set_process(false)
	h.fed = u.refill_of
	var f := FoodSync.new()
	f.setup(c, h, 1)
	f.transport = func(_p: int, _m: StringName, _a: Array) -> void: pass
	f.hunger = u
	host.add_child(f)
	f.set_process(false)
	return {"u": u, "f": f, "h": h, "c": c}


func _free(w: Dictionary) -> void:
	for n: Node in w.values():
		n.free()


func test_the_rules() -> void:
	var s := Hunger.fresh()
	var whole := Hunger.lasts(Difficulty.NORMAL)
	assert_true(Hunger.lasts("gentle") > whole and whole > Hunger.lasts("bold") and Hunger.lasts("bold") > 0.0)
	assert_eq(Hunger.lasts(Difficulty.PEACEFUL), 0.0)
	assert_eq(Hunger.after(s, 99999.0, Difficulty.PEACEFUL), s)
	assert_near(Hunger.after(s, whole * 0.5, Difficulty.NORMAL).food, 50.0, 0.01)
	var empty := Hunger.after(s, whole + 30.0, Difficulty.NORMAL)
	assert_eq(empty.food, 0.0)
	assert_near(empty.empty, 30.0, 0.01, "what was over counts as empty")
	assert_eq(Hunger.due(empty), 0, "first it only slows you")
	assert_true(Hunger.speed(0) < 1.0 and Hunger.speed(1) == 1.0)
	assert_eq(Hunger.due(Hunger.after(empty, 95.0, Difficulty.NORMAL)), 1)
	assert_eq(Hunger.due(Hunger.after(empty, 99999.0, Difficulty.NORMAL)), 6, "three hearts and no more")
	assert_eq([Hunger.halves(100.0), Hunger.halves(0.1), Hunger.halves(0.0)], [10, 1, 0])
	assert_eq(Hunger.fed(empty, 8.0), {"food": 8.0, "empty": 0.0, "taken": 0})
	assert_true(Hunger.has_room({"food": 80.0}, 40.0))
	assert_false(Hunger.has_room({"food": 90.0}, 40.0) or Hunger.has_room({"food": 0.0}, 0.0))
	assert_eq([Hunger.refill({"food": 0.0}), Hunger.refill({"food": 50.0})], [0.0, 1.0])
	assert_true(Hunger.refill({"food": 90.0}) > 1.0)


func test_an_empty_stomach_costs_three_hearts_and_eating_ends_it() -> void:
	var sent: Array = []
	var w := _world(sent)
	w.u.tick(1.0)
	assert_true(sent.has([7, &"hunger_now", [10]]))
	w.u.tick(Hunger.lasts(Difficulty.NORMAL))
	assert_eq(sent.back(), [7, &"hunger_now", [0]])
	assert_eq(w.h.hearts[7], Hearts.MAX, "nothing yet but slow")
	for i in 60:
		w.u.tick(10.0)
		w.h.tick(10.0)
	assert_eq(w.h.hearts[7], Hearts.MAX - 6, "three hearts, not refilled, and no more")
	for i in 60:
		w.u.tick(10.0)
	assert_eq(w.h.hearts[7], Hearts.MAX - 6)
	var inv: Inventory = w.c.inventories[7]
	inv.add("berries", 2)
	assert_eq(w.f.handle_eat(7, 0, "berries", 1000), "")
	assert_eq(inv.count("berries"), 1)
	assert_eq(sent.back(), [7, &"hunger_now", [1]])
	w.h.tick(30.0)
	assert_true(w.h.hearts[7] > Hearts.MAX - 6, "hearts come back again")
	assert_eq(w.h.hearts[1], Hearts.MAX - 6, "the other one still has not eaten")
	_free(w)


func test_hunger_never_takes_the_last_half_heart() -> void:
	var w := _world([])
	w.u.load_saved({B: [0, 0, 0]})
	w.h.hurt(7, 8, "fall")
	for i in 200:
		w.u.tick(10.0)
	assert_eq(w.h.hearts[7], 1)
	assert_false(w.h.daze_left.has(7))
	_free(w)


func test_nobody_gets_hungry_in_peace_on_a_break_or_standing_about() -> void:
	var w := _world([])
	w.h.set_level(Difficulty.PEACEFUL)
	w.u.tick(5000.0)
	assert_eq(w.u.state_of(7).food, 100.0)
	w.c.inventories[7].add("berries", 1)
	assert_eq(w.f.handle_eat(7, 0, "berries", 1000), "full", "not wasted in a Peaceful world")
	w.h.set_level(Difficulty.NORMAL)
	w.h.resting = func(peer: int) -> bool: return peer == 7
	w.u.tick(100.0)
	assert_eq(w.u.state_of(7).food, 100.0)
	assert_true(w.u.state_of(1).food < 100.0)
	w.h.resting = Callable()
	var body := Node3D.new()
	host.add_child(body)
	w.u.player_for = func(peer: int) -> Node3D: return body if peer == 7 else null
	w.u.tick(1.0)
	for i in 40:
		w.u.tick(10.0)
	var stood: float = w.u.state_of(7).food
	w.u.tick(100.0)
	assert_eq(w.u.state_of(7).food, stood, "whoever left the game standing")
	body.position.x = 3.0
	w.u.tick(10.0)
	assert_true(w.u.state_of(7).food < stood)
	body.free()
	_free(w)


func test_leaving_saving_and_older_worlds() -> void:
	var w := _world([])
	w.u.tick(900.0)
	w.u.forget(7)
	assert_near(w.u.state_of(7).food, 50.0, 0.1, "leaving is no meal")
	var saved: Variant = JSON.parse_string(JSON.stringify(w.u.to_save()))
	w.u.load_saved(saved)
	assert_near(w.u.state_of(7).food, 50.0, 0.1)
	w.u.load_saved({A: "x", B: [0, 500, 99], "nobody": [1, 2, 3]})
	assert_eq(w.u.kept.size(), 2)
	assert_eq(w.u.state_of(1), Hunger.fresh())
	assert_eq(w.u.state_of(7).taken, 6)
	w.u.load_saved(null)
	assert_eq(w.u.kept, {})
	var r := WorldSave.migrate({"format_version": 34, "world": {}})
	assert_true(r.ok)
	assert_eq([r.envelope.format_version, r.envelope.hunger], [WorldSave.FORMAT_VERSION, {}])
	_free(w)


func test_a_guest_is_told_once_and_believes_no_nonsense() -> void:
	var w := _world([])
	var g := HungerSync.new()
	g.setup(w.h, 0)
	g.transport = func(_p: int, _m: StringName, _a: Array) -> void: pass
	host.add_child(g)
	var told: Array = []
	g.told.connect(func(what: String) -> void: told.append(what))
	for n: Variant in [9, 3, 2, 1, 0, 0, 11, -1, "x", null]:
		g.receive_hunger(n)
	assert_eq(told, ["low", "empty"])
	assert_eq(g.halves, 0)
	assert_true(g.speed() < 1.0)
	w.h.set_level(Difficulty.PEACEFUL)
	w.h.receive_health(10, "level", true)
	assert_eq(g.speed(), 1.0)
	g.free()
	_free(w)


func test_what_can_be_eaten_fills() -> void:
	for id: String in Meals.ids() + ["berries"]:
		assert_true(Meals.can_eat(id) and Meals.fill(id) > 0.0, id)
		assert_false(Meals.line(id).contains("{") or Meals.line(id) == "", id)
	assert_false(Meals.can_eat("dirt") or Meals.can_eat("pet_biscuit"))
	assert_true(Meals.fill("winter_stew") > Meals.fill("berries") * 5.0)


func test_the_loaves_stand_over_the_hearts() -> void:
	var size := Vector2(1280, 720)
	for i in 5:
		var heart := HeartsBar.heart_center(i, size)
		var loaf := HungerBar.loaf_center(i, size)
		assert_eq(loaf.x, heart.x)
		assert_true(heart.y - loaf.y > HeartsBar.HEART)
	for part: float in [0.5, 1.0]:
		assert_false(Geometry2D.triangulate_polygon(HungerBar._shape(Vector2.ZERO, 11.0, part)).is_empty(), "it can be drawn")
