extends "res://tests/base_test.gd"
## S4-6: being in water. Players wade (slower) and swim (Space rises, a gentle sink otherwise; no
## drowning), climb out onto a bank, and see a blue-green tint under the surface. Pets swim for the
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
