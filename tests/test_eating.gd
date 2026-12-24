extends "res://tests/base_test.gd"
## S7-22: eating takes a moment of holding right click: bites, giving up, eating on, and what others see of it.


func _eater(items: Dictionary) -> Dictionary:
	var inv := Inventory.new(ItemRegistry.load_file())
	for item: String in items:
		inv.add(item, items[item])
	var b := BlockInteractor.new()
	b.inventory = inv
	var log: Array = []
	b.bitten.connect(func(_i: String) -> void: log.append("bite"))
	b.not_hungry.connect(func() -> void: log.append("full"))
	b.food_used.connect(func(slot: int, item: String) -> void:
		log.append("ate")
		inv.take_from(slot, 1)
		assert_true(Meals.can_eat(item)))
	return {"b": b, "inv": inv, "log": log}


func _hold(b: BlockInteractor, seconds: float, held: bool = true) -> void:
	for i in roundi(seconds * 60.0):
		b.eat_step(1.0 / 60.0, held)


func test_it_takes_a_moment_and_goes_on_while_held() -> void:
	var w := _eater({"berries": 2})
	_hold(w.b, 1.0)
	assert_eq(w.log, [], "nothing without a click")
	w.b.start_eating()
	_hold(w.b, 0.8)
	assert_eq(w.log, ["bite", "bite"])
	assert_eq(w.inv.count("berries"), 2, "not gone yet")
	_hold(w.b, 0.3)
	assert_eq(w.inv.count("berries"), 1)
	_hold(w.b, 1.1)
	assert_eq(w.inv.count("berries"), 0, "the next one follows")
	_hold(w.b, 1.0)
	assert_eq(w.b.eating, -1.0, "and then there is no more")
	assert_eq(w.log.count("ate"), 2)
	w.b.free()


func test_letting_go_or_changing_hands_gives_it_up() -> void:
	var w := _eater({"winter_stew": 1, "berries": 1})
	w.b.start_eating()
	_hold(w.b, 1.0)
	_hold(w.b, 0.1, false)
	assert_eq(w.b.eating, -1.0)
	_hold(w.b, 3.0)
	assert_eq(w.inv.count("winter_stew"), 1, "nothing eaten, and it does not start by itself")
	w.b.start_eating()
	_hold(w.b, 1.0)
	w.b.select(1)
	_hold(w.b, 3.0)
	assert_eq([w.inv.count("winter_stew"), w.inv.count("berries")], [1, 1])
	assert_true(Meals.eat_seconds("winter_stew") > Meals.eat_seconds("berries"))
	w.b.free()


func test_nobody_eats_what_would_do_nothing() -> void:
	var w := _eater({"berries": 5})
	var hungry := [false]
	w.b.may_eat = func(_i: String) -> bool: return hungry[0]
	w.b.start_eating()
	assert_eq([w.log, w.b.eating], [["full"], -1.0])
	hungry[0] = true
	w.b.start_eating()
	_hold(w.b, 0.5)
	hungry[0] = false
	_hold(w.b, 2.0)
	assert_eq(w.inv.count("berries"), 5)
	w.b.free()
	var h := HealthSync.new()
	var u := HungerSync.new()
	u.health = h
	var f := FoodSync.new()
	f.health = h
	f.hunger = u
	assert_false(f.may_eat("berries") or f.may_eat("reed_bread"), "all full")
	assert_true(f.may_eat("pine_tea"), "but tea still warms")
	u.halves = 5
	assert_true(f.may_eat("berries"))
	h.peaceful = true
	assert_false(f.may_eat("berries"), "nobody is hungry in a Peaceful world")
	for n: Node in [f, u, h]:
		n.free()


func test_the_sounds_and_what_is_drunk() -> void:
	assert_true(Meals.is_drink("pine_tea") and not Meals.is_drink("berries") and not Meals.is_drink("dirt"))
	for drink: bool in [true, false]:
		var s := BlockSfx.bite(drink)
		assert_true(s.data.size() > 4000 and s == BlockSfx.bite(drink))
		var loud := 0
		for i in range(0, s.data.size(), 2):
			loud = maxi(loud, absi(s.data.decode_s16(i)))
		assert_true(loud > 6000 and loud < 32767, "heard, and not cut off: %d" % loud)
		assert_true(absi(s.data.decode_s16(s.data.size() - 2)) < 600, "no click at the end")


func test_others_see_the_arm_go_up() -> void:
	var f := PersonFigure.new()
	host.add_child(f)
	f.build(PlayerLook.colors(PlayerLook.for_id("x")))
	f.hold("berries")
	f.set_process(false)
	for i in 60:
		f._process(1.0 / 60.0)
	var before: float = f._arms[1].rotation.x
	f.eating = true
	for i in 60:
		f._process(1.0 / 60.0)
	assert_true(f._arms[1].rotation.x > before + 0.8)
	f.eating = false
	for i in 90:
		f._process(1.0 / 60.0)
	assert_near(f._arms[1].rotation.x, before, 0.05)
	f.free()
	var scene := (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	assert_true((scene.get_node("Sync") as MultiplayerSynchronizer).replication_config.has_property(^".:eating"))
	scene.free()
