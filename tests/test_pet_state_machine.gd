extends "res://tests/base_test.gd"

const Pet := preload("res://scripts/systems/pets/pet_state_machine.gd")


func _idle_until_following(pet, limit_seconds: float) -> float:
	var elapsed := 0.0
	while pet.state != Pet.State.FOLLOWING and elapsed <= limit_seconds:
		pet.tick(1.0)
		elapsed += 1.0
	return elapsed


func _pet_in_state(s: int):
	var pet = Pet.new()
	match s:
		Pet.State.INJURED:
			pet.apply_damage(1000.0)
		Pet.State.LOST:
			pet.mark_lost()
		Pet.State.RECOVERING:
			pet.apply_damage(1000.0)
			pet.heal(100.0 * 0.5) # lands in RECOVERING (not full)
			if pet.state != Pet.State.RECOVERING:
				pet.state = Pet.State.RECOVERING
	return pet


func test_no_dead_state_exists() -> void:
	for k in Pet.State.keys():
		var lower := String(k).to_lower()
		for bad in ["dead", "dies", "died", "death", "killed", "gone", "permanent"]:
			assert_false(lower.contains(bad), "forbidden state name: %s" % k)


func test_new_pet_is_following_at_full_health() -> void:
	var pet = Pet.new()
	assert_eq(pet.state, Pet.State.FOLLOWING)
	assert_near(pet.health, pet.max_health)
	assert_true(pet.is_valid())


func test_damage_is_floored_at_min_health() -> void:
	var pet = Pet.new()
	pet.apply_damage(1000000.0)
	assert_near(pet.health, Pet.MIN_HEALTH)
	assert_eq(pet.state, Pet.State.INJURED)
	pet.apply_damage(50.0)
	assert_near(pet.health, Pet.MIN_HEALTH, 0.0001, "repeat damage must not go lower")


func test_small_damage_does_not_injure() -> void:
	var pet = Pet.new()
	pet.apply_damage(5.0)
	assert_eq(pet.state, Pet.State.FOLLOWING)


func test_heal_path() -> void:
	var pet = Pet.new()
	pet.apply_damage(1000.0)
	pet.heal(2.0)
	assert_eq(pet.state, Pet.State.INJURED, "small heal keeps INJURED")
	pet.heal(10.0)
	assert_eq(pet.state, Pet.State.RECOVERING)
	_idle_until_following(pet, 100.0)
	assert_eq(pet.state, Pet.State.FOLLOWING)
	assert_near(pet.health, pet.max_health)


func test_retrieve_path() -> void:
	var pet = Pet.new()
	pet.mark_lost()
	assert_eq(pet.state, Pet.State.LOST)
	pet.retrieve()
	assert_eq(pet.state, Pet.State.RECOVERING)
	_idle_until_following(pet, 100.0)
	assert_eq(pet.state, Pet.State.FOLLOWING)


func test_retrieve_when_not_lost_is_noop() -> void:
	var pet = Pet.new()
	pet.retrieve()
	assert_eq(pet.state, Pet.State.FOLLOWING)


func test_lost_pet_ignores_damage_and_heal() -> void:
	var pet = Pet.new()
	pet.mark_lost()
	var before: float = pet.health
	pet.apply_damage(10.0)
	pet.heal(10.0)
	assert_eq(pet.state, Pet.State.LOST)
	assert_near(pet.health, before)


func test_spirit_return_from_injured() -> void:
	var pet = Pet.new()
	var fired := [false, false]
	pet.spirit_returned.connect(func(from_lost): fired[0] = true; fired[1] = from_lost)
	pet.apply_damage(1000.0)
	pet.advance(pet.spirit_return_seconds - 2.0)
	assert_eq(pet.state, Pet.State.INJURED, "not yet")
	pet.advance(3.0)
	assert_eq(pet.state, Pet.State.RECOVERING)
	assert_true(fired[0])
	assert_false(fired[1], "was injured, not lost")


func test_spirit_return_from_lost_while_hurt() -> void:
	var pet = Pet.new()
	var fired := [false, false]
	pet.spirit_returned.connect(func(from_lost): fired[0] = true; fired[1] = from_lost)
	pet.apply_damage(1000.0) # hurt, then wanders off
	pet.mark_lost()
	assert_eq(pet.state, Pet.State.LOST)
	pet.advance(pet.spirit_return_seconds + 1.0)
	assert_eq(pet.state, Pet.State.RECOVERING)
	assert_true(fired[0])
	assert_true(fired[1])
	assert_true(pet.health >= pet.max_health * Pet.HEAL_RECOVERY_THRESHOLD - 0.0001)


func test_lost_at_full_health_returns_straight_to_following() -> void:
	var pet = Pet.new()
	pet.mark_lost()
	pet.advance(pet.spirit_return_seconds + 2.0)
	assert_eq(pet.state, Pet.State.FOLLOWING)


func test_recovered_signal_fires_once() -> void:
	var pet = Pet.new()
	var count := [0]
	pet.recovered.connect(func(): count[0] += 1)
	pet.apply_damage(1000.0)
	pet.heal(100.0)
	pet.advance(200.0)
	assert_eq(pet.state, Pet.State.FOLLOWING)
	assert_eq(count[0], 1)


func test_unattended_pet_always_recovers_from_every_state() -> void:
	for s in [Pet.State.FOLLOWING, Pet.State.INJURED, Pet.State.LOST, Pet.State.RECOVERING]:
		var pet = _pet_in_state(s)
		var bound: float = pet.worst_case_recovery_seconds()
		_idle_until_following(pet, bound)
		assert_eq(pet.state, Pet.State.FOLLOWING, "state %s did not self-recover within %ss" % [Pet.state_name(s), bound])
		assert_true(pet.is_valid())


func test_fuzz_never_dead_and_always_recoverable() -> void:
	var rng := RandomNumberGenerator.new()
	var bad := ""
	for seed_value in range(300):
		rng.seed = seed_value
		var pet = Pet.new(rng.randf_range(2.0, 100.0))
		pet.spirit_return_seconds = rng.randf_range(5.0, 400.0)
		pet.regen_per_second = rng.randf_range(0.1, 5.0)
		for step in range(200):
			match rng.randi_range(0, 4):
				0: pet.apply_damage(rng.randf_range(0.0, 60.0))
				1: pet.heal(rng.randf_range(0.0, 30.0))
				2: pet.mark_lost()
				3: pet.retrieve()
				4: pet.tick(rng.randf_range(0.0, 120.0))
			if not pet.is_valid():
				bad = "invariant broken: seed %d step %d health %s state %s" % [seed_value, step, str(pet.health), Pet.state_name(pet.state)]
				break
		if bad != "":
			break
		# Whatever happened, with no further help it must come back.
		_idle_until_following(pet, pet.worst_case_recovery_seconds())
		if pet.state != Pet.State.FOLLOWING:
			bad = "seed %d stuck in %s" % [seed_value, Pet.state_name(pet.state)]
			break
	assert_eq(bad, "", bad)


func test_serialization_round_trip() -> void:
	var pet = Pet.new(30.0)
	pet.apply_damage(1000.0)
	pet.tick(12.5)
	var text := JSON.stringify(pet.to_dict())
	var parsed: Dictionary = JSON.parse_string(text)
	var copy = Pet.from_dict(parsed)
	assert_eq(copy.state, pet.state)
	assert_near(copy.health, pet.health)
	assert_near(copy.max_health, pet.max_health)
	assert_near(copy.time_in_state, pet.time_in_state)


func test_corrupt_saves_yield_valid_recoverable_pets() -> void:
	var cases: Array[Dictionary] = [
		{},
		{"health": 0, "state": "dead"},
		{"health": -50, "state": "following", "max_health": 0},
		{"health": NAN, "state": "injured", "max_health": INF},
		{"state": 123, "health": "lots"},
		{"format_version": 99, "health": 5, "state": "lost"},
		{"format_version": "banana", "health": 1e30, "state": "recovering", "time_in_state": -9},
	]
	for c in cases:
		var pet = Pet.from_dict(c)
		assert_true(pet.is_valid(), "invalid pet from %s" % str(c))
		assert_true(pet.health >= Pet.MIN_HEALTH, "health below floor from %s" % str(c))
		_idle_until_following(pet, pet.worst_case_recovery_seconds())
		assert_eq(pet.state, Pet.State.FOLLOWING, "not recoverable from %s" % str(c))


func test_unknown_state_name_loads_as_recovering() -> void:
	var pet = Pet.from_dict({"state": "banana", "health": 10.0, "max_health": 20.0})
	assert_eq(pet.state, Pet.State.RECOVERING)
