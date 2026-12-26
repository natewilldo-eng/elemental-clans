extends "res://tests/base_test.gd"
## S4-6: being in water. Players wade (slower) and swim (Space rises, a gentle sink otherwise;
## S12-2: sprinting swims fast where you look, and a breath lasts only so long), climb out onto a bank, and see a blue-green tint under the surface. Pets swim for the
## shore nearest their person and, if in water too long, hop out like any stuck pet; wild creatures do
## not wander into water. Pets always get out (fuzzed).

const PC := preload("res://scripts/player/player_controller.gd")

var _made: Array[Node] = []


func _box(low: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	var s := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	s.shape = shape
	b.add_child(s)
	host.add_child(b)
	b.global_position = low + size / 2.0
	_made.append(b)


## A pool 6 wide (x -3..3) and 10 long (z -12..-2), three blocks of water (y -3..-1, its surface at
## y 0), in land whose top is at y 1: one block above the water, like a river bank. Its far bank
## (z < -12) is where a swimmer climbs out.
func _pool() -> Callable:
	_box(Vector3(-20, -4, -20), Vector3(40, 1, 40))  # the bottom
	_box(Vector3(-20, -3, -2), Vector3(40, 4, 18))  # land to the south (z >= -2)
	_box(Vector3(-20, -3, -20), Vector3(40, 4, 8))  # land to the north (z < -12)
	_box(Vector3(-20, -3, -12), Vector3(17, 4, 10))  # land to the west (x < -3)
	_box(Vector3(3, -3, -12), Vector3(17, 4, 10))  # land to the east (x >= 3)
	return func(cell: Vector3i) -> int:
		var pool := cell.x >= -3 and cell.x < 3 and cell.z >= -12 and cell.z < -2 and cell.y >= -3 and cell.y < 0
		var shallow := cell.x >= 6 and cell.x < 12 and cell.z >= -12 and cell.z < -2 and cell.y == 1  # wading water on the land
		return TerrainGenerator.WATER if pool or shallow else TerrainGenerator.AIR


func _player(at: Vector3, block_at: Callable) -> PlayerController:
	var p: PlayerController = load("res://scenes/player/player.tscn").instantiate()
	host.add_child(p)
	p.global_position = at
	p.waiting_for_ground = false
	p.block_at = block_at
	_made.append(p)
	return p


func _clean() -> void:
	for a in ["move_forward", "jump"]:
		Input.action_release(a)
	for n in _made:
		if is_instance_valid(n):
			n.free()
	_made.clear()


func _frames(n: int) -> void:
	for i in n:
		await host.get_tree().physics_frame


func test_falling_into_water_is_soft_and_the_view_turns_blue_green() -> void:
	var pool := _pool()
	await _frames(2)  # let the walls settle into place first
	var p := _player(Vector3(0.5, 6, -6.5), pool)
	await _frames(90)
	assert_eq(p.water, 2, "in deep water")
	assert_eq(p.stagger, 0.0, "no stagger from the fall")
	assert_true(p.global_position.y > -3.0, "not stuck on the bottom")
	await _frames(60)
	assert_true(p._tint != null and p._tint.visible, "the view is tinted under water")
	_clean()


func test_swimming_sinks_gently_and_space_rises() -> void:
	var pool := _pool()
	await _frames(2)  # let the walls settle into place first
	var p := _player(Vector3(0.5, -1.6, -6.5), pool)
	await _frames(20)
	assert_eq(p.water, 2)
	assert_near(p.velocity.y, -PC.SWIM_SINK_SPEED, 0.05, "a gentle sink")
	var before := p.global_position.y
	Input.action_press("jump")
	var fastest := 0.0
	for i in 30:
		await _frames(1)
		fastest = maxf(fastest, p.velocity.y)
	assert_true(fastest > 2.0 and p.global_position.y > before + 0.3, "Space rises (%s, %s)" % [fastest, p.global_position.y - before])
	await _frames(60)
	assert_true(p.global_position.y > -1.5, "near the surface: %s" % p.global_position.y)
	var low := INF
	for i in 60:  # treading water: stays at the surface
		await _frames(1)
		low = minf(low, p.global_position.y)
	assert_true(low > -1.6, "treads water at the surface (lowest %s)" % low)
	Input.action_release("jump")
	Input.action_press("move_forward")
	await _frames(10)
	var flat := Vector2(p.velocity.x, p.velocity.z).length()
	assert_near(flat, PC.SWIM_SPEED, 0.2, "swimming speed")
	_clean()


func test_a_swimmer_crosses_and_climbs_out_onto_the_bank() -> void:
	var pool := _pool()
	await _frames(2)  # let the walls settle into place first
	var p := _player(Vector3(0.5, -1.0, -6.5), pool)  # facing -z: the far bank is 5.5 ahead
	await _frames(10)
	Input.action_press("move_forward")
	Input.action_press("jump")
	await _frames(140)
	Input.action_release("jump")
	Input.action_release("move_forward")
	await _frames(30)
	assert_true(p.global_position.z < -12.0, "across (z %s)" % p.global_position.z)
	assert_near(p.global_position.y, 1.0, 0.1, "out on the bank")
	assert_eq(p.water, 0)
	await _frames(5)
	assert_false(p._tint != null and p._tint.visible, "no tint on land")
	_clean()


func test_wading_is_slower() -> void:
	var pool := _pool()
	await _frames(2)  # let the walls settle into place first
	var p := _player(Vector3(8.5, 1.0, -4.5), pool)
	await _frames(10)
	assert_eq(p.water, 1, "wading")
	Input.action_press("move_forward")
	await _frames(10)
	var flat := Vector2(p.velocity.x, p.velocity.z).length()
	assert_near(flat, PC.WALK_SPEED * PC.WADE_SPEED_SCALE, 0.2, "slower in shallow water")
	Input.action_release("move_forward")
	_clean()


# --- Pets ---------------------------------------------------------------------------------------

func _brain() -> PetBrain:
	var b := PetBrain.new()
	b.home = Vector3(0, 30, 0)
	return b


func test_a_pet_in_water_swims_for_the_shore() -> void:
	var b := _brain()
	b.in_water = true
	b.shore = Vector3(10, 22, 0)
	var out := b.decide(Vector3(5, 21, 0), [Vector3(20, 23, 0)], 0.1)
	assert_eq(out.target, Vector3(10, 22, 0), "to the shore")
	assert_eq(out.pose, "walk")
	b.sitting = true  # told to stay: it still gets out of the water first
	assert_eq(b.decide(Vector3(5, 21, 0), [Vector3(20, 23, 0)], 0.1).target, Vector3(10, 22, 0))
	b.sitting = false
	b.shore = null  # no shore found yet: towards its person
	assert_eq(b.decide(Vector3(5, 21, 0), [Vector3(20, 23, 0)], 0.1).target, Vector3(20, 23, 0))


func test_a_pet_long_in_water_hops_out_to_its_person_or_home() -> void:
	var b := _brain()
	b.in_water = true
	var person := Vector3(20, 23, 0)
	var hopped: Variant = null
	var t := 0.0
	while hopped == null and t < 20.0:
		hopped = b.decide(Vector3(5, 21, 0), [person], 0.5).teleport
		t += 0.5
	assert_true(hopped is Vector3, "it hopped out")
	assert_true(t <= PetBrain.WATER_HOP_AFTER + 0.01, "after %s s" % t)
	assert_true((hopped as Vector3).distance_to(person) < 2.5, "just behind its person")
	# Its person is in the water too: home instead.
	b.water_at = func(pos: Vector3) -> bool: return pos.distance_to(person) < 4.0
	hopped = null
	t = 0.0
	while hopped == null and t < 20.0:
		hopped = b.decide(Vector3(5, 21, 0), [person], 0.5).teleport
		t += 0.5
	assert_eq(hopped, b.home + Vector3(0, 0.5, 0), "home is always dry")


func test_paddling_back_and_forth_still_hops_out() -> void:
	var b := _brain()
	var hopped := false
	for i in 400:  # two seconds in, one second out, over and over
		b.in_water = i % 3 != 2
		if b.decide(Vector3(5, 21, 0), [Vector3(20, 23, 0)], 0.5).teleport != null:
			hopped = true
			break
	assert_true(hopped, "time out of the water counts down only slowly")


func test_an_injured_pet_in_water_still_gets_out() -> void:
	var b := _brain()
	b.on_landed(40.0)
	assert_eq(b.state_name(), "injured")
	b.in_water = true
	var hopped := false
	for i in 40:
		if b.decide(Vector3(5, 21, 0), [Vector3(20, 23, 0)], 0.5).teleport != null:
			hopped = true
			break
	assert_true(hopped)


func test_wild_creatures_do_not_wander_into_water() -> void:
	var b := _brain()
	b.wild_home = Vector3(0, 30, 0)
	b.water_at = func(_pos: Vector3) -> bool: return true  # water all around
	for i in 200:
		var out := b.decide(Vector3(0, 30, 0), [Vector3(10, 30, 0)], 0.25)
		assert_eq(out.target, null, "stays out of the water")
	b.water_at = func(_pos: Vector3) -> bool: return false
	var walked := false
	for i in 200:
		if b.decide(Vector3(0, 30, 0), [Vector3(10, 30, 0)], 0.25).target != null:
			walked = true
	assert_true(walked, "wanders on dry land")


func test_fuzz_pets_in_water_always_get_out_and_recover() -> void:
	# The hard rule with water: whatever happens, a pet left in water hops out within
	# WATER_HOP_AFTER, and always ends up following again.
	var rng := RandomNumberGenerator.new()
	rng.seed = 6066
	for run in 40:
		var b := _brain()
		for i in 40:
			b.in_water = rng.randf() < 0.6
			b.shore = Vector3(rng.randf_range(-9, 9), 22, 0) if rng.randf() < 0.5 else null
			match rng.randi_range(0, 4):
				0: b.on_landed(rng.randf_range(0, 40))
				1: b.interact()
				2: b.decide(Vector3.ZERO, [Vector3(rng.randf_range(-80, 80), 30, 0)], rng.randf_range(0.1, 8))
				3: b.machine.mark_lost()
				4: b.decide(Vector3.ZERO, [], rng.randf_range(0.1, 30))
		b.in_water = true
		var out_after := INF
		var t := 0.0
		while t < PetBrain.WATER_HOP_AFTER + 1.0:
			var o := b.decide(Vector3.ZERO, [Vector3(5, 23, 0)], 0.5)
			t += 0.5
			if o.teleport != null or b.state_name() == "lost":
				out_after = t
				break
		assert_true(out_after <= PetBrain.WATER_HOP_AFTER + 0.01, "run %d: out of the water" % run)
		b.in_water = false
		b.sitting = false
		var limit := b.machine.worst_case_recovery_seconds() + 5.0
		t = 0.0
		while b.state_name() != "following" and t < limit:
			b.decide(Vector3.ZERO, [], 1.0)
			t += 1.0
		assert_eq(b.state_name(), "following", "run %d" % run)
		assert_true(b.machine.is_valid())


# --- S12-2: swimming fast, diving, and breath ------------------------------------------------------

func test_sprinting_swims_where_you_look() -> void:
	var pool := _pool()
	await _frames(2)
	var p := _player(Vector3(0.5, -1.6, -3.0), pool)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(12)
	assert_eq(p.water, 2)
	assert_near(Vector2(p.velocity.x, p.velocity.z).length(), PC.SWIM_FAST, 0.3, "fast")
	assert_near(p.velocity.y, 0.0, 0.1, "level")
	p.global_position = Vector3(0.5, -1.0, -3.0)
	p.head.rotation.x = -1.0
	await _frames(12)
	assert_true(p.velocity.y < -2.0, "looking down dives (%s)" % p.velocity.y)
	Input.action_release("sprint")
	_clean()
	assert_eq(PC.swim_velocity(true, 0.4, false).y, 0.0, "at the surface nobody flies out")
	assert_true(PC.swim_velocity(true, 0.8, true).y > 3.0, "up from below")
	assert_true(PC.swim_velocity(true, -0.8, false).y < -3.0, "down from the surface")


func _watch(health: HealthSync, bodies: Dictionary, mode: int = 1) -> BreathWatch:
	var w := BreathWatch.new()
	w.setup(health, func(cell: Vector3i) -> int: return TerrainGenerator.WATER if cell.y < 0 else TerrainGenerator.WATERFALL if cell.y > 50 else TerrainGenerator.AIR, mode)
	w.bodies = func() -> Dictionary: return bodies
	host.add_child(w)
	w.set_process(false)
	_made.append(w)
	return w


func _health(level: String) -> HealthSync:
	var h := HealthSync.new()
	h.transport = func(_p: int, _m: StringName, _a: Array) -> void: pass
	h.level = level
	h.setup(1, level == Difficulty.PEACEFUL)
	host.add_child(h)
	h.set_process(false)
	h.join(1)
	h.join(2)
	_made.append(h)
	return h


func _body(at: Vector3) -> Node3D:
	var b := Node3D.new()
	host.add_child(b)
	b.global_position = at
	_made.append(b)
	return b


func test_a_breath_lasts_and_then_costs_hearts() -> void:
	var under := _body(Vector3(0, -5, 0))
	var wading := _body(Vector3(0, -1, 0))
	var h := _health(Difficulty.NORMAL)
	var w := _watch(h, {1: under, 2: wading})
	var told: Array = []
	w.told.connect(func(what: String) -> void: told.append(what))
	for i in 116:
		w.check(0.25)
	assert_eq(h.hearts[1], Hearts.MAX, "nothing while the breath lasts")
	assert_true(w.mine() > 0.0 and w.mine() < 0.1)
	assert_true("low" in told and told.count("low") == 1, str(told))
	for i in 28:
		w.check(0.25)
	assert_true(h.hearts[1] < Hearts.MAX and h.hearts[1] > 0, "then half a heart now and then: %d" % h.hearts[1])
	assert_eq([h.hearts[2], w.left[2]], [Hearts.MAX, 1.0], "a head out of the water breathes")
	var had: int = h.hearts[1]
	under.global_position = Vector3(0, 60, 0)
	for i in 24:
		w.check(0.25)
	assert_eq([h.hearts[1], w.mine()], [had, 1.0], "up again (also in a waterfall): a new breath")
	under.global_position = Vector3(0, -5, 0)
	for i in 400:
		w.check(0.25)
	assert_eq(h.hearts[1], 0, "out of hearts: the daze, as ever")
	assert_true(h.daze_left.has(1))
	for i in 40:
		w.check(0.25)
	assert_eq(w.mine(), 1.0, "and they breathe again")
	_clean()


func test_peaceful_worlds_and_guests() -> void:
	var under := _body(Vector3(0, -5, 0))
	var calm := _health(Difficulty.PEACEFUL)
	var w := _watch(calm, {1: under})
	for i in 400:
		w.check(0.25)
	assert_eq([w.mine(), calm.hearts[1]], [1.0, Hearts.MAX], "nobody drowns in a Peaceful world")
	var h := _health(Difficulty.NORMAL)
	var guest := _watch(h, {1: under, 2: under}, 0)
	for i in 400:
		guest.check(0.25)
	assert_eq([guest.mine(), h.hearts[1], guest.left.has(2)], [0.0, Hearts.MAX, false], "a guest only counts their own bubbles")
	assert_true(Difficulty.air_seconds("gentle") > Difficulty.air_seconds("normal") and Difficulty.air_seconds("normal") > Difficulty.air_seconds("bold"))
	for what in ["swim", "low", "hurts"]:
		assert_true(Strings.has("breath." + what), what)
	_clean()


# --- S12-3: diving off something high --------------------------------------------------------------

func test_diving_off_a_high_rock() -> void:
	var pool := _pool()
	assert_near(PC.drop_to_water(Vector3(0.5, 8, -6.5), pool), 8.0, 0.01)
	assert_eq(PC.drop_to_water(Vector3(0.5, 8, 30.5), pool), -1.0, "no water below")
	var roof := func(cell: Vector3i) -> int: return TerrainGenerator.STONE if cell.y == 5 else int(pool.call(cell))
	assert_eq(PC.drop_to_water(Vector3(0.5, 8, -6.5), roof), -1.0, "something in between")
	await _frames(2)
	var p := _player(Vector3(0.5, 9, -4.0), pool)
	await _frames(20)
	assert_false(p.diving, "just falling: feet first")
	p.global_position = Vector3(0.5, 9, -4.0)
	p.velocity = Vector3.ZERO
	Input.action_press("move_forward")
	await _frames(25)
	assert_true(p.diving, "going somewhere: a dive")
	assert_false(p.get_node("Sync").replication_config.get_properties().find(NodePath(".:diving")) < 0, "the others see it")
	Input.action_release("move_forward")
	var lowest := INF
	for i in 110:
		await _frames(1)
		lowest = minf(lowest, p.global_position.y)
	assert_eq([p.diving, p.stagger], [false, 0.0], "in the water, unhurt")
	assert_true(lowest < -2.5, "and well under: %s" % lowest)
	_clean()


func test_a_low_step_into_water_is_no_dive() -> void:
	var pool := _pool()
	await _frames(2)
	var p := _player(Vector3(0.5, 1.5, -4.0), pool)
	Input.action_press("move_forward")
	for i in 40:
		await _frames(1)
		assert_false(p.diving)
	_clean()


func test_how_a_diver_and_a_fast_swimmer_look() -> void:
	var pool := _pool()
	var p := _player(Vector3(0.5, 9, -4.0), pool)
	p.set_physics_process(false)
	var body: PlayerBody = p.get_node("Body")
	body.set_process(false)
	body.show()
	p.diving = true
	for i in 40:
		p.global_position.y -= 0.12
		body._process(1.0 / 60.0)
	assert_true(body._lean > 1.5 and body.figure.arms_up, "head first, arms out: %s" % body._lean)
	p.diving = false
	for i in 40:
		p.global_position = Vector3(0.5, -2.5, -4.0 - i * 0.1)
		body._process(1.0 / 60.0)
	assert_true(body._deep and body._lean > 1.2, "swimming fast lies flat: %s" % body._lean)
	for i in 120:
		p.global_position = Vector3(8.5, 1.0, -4.0 - i * 0.05)
		body._process(1.0 / 60.0)
	assert_true(body._lean < 0.05 and not body._deep, "wading stands up")
	assert_near(body.figure.position.z, 0.0, 0.05)
	_clean()
