extends "res://tests/base_test.gd"
## Pets of one person: never in one another's space, each with its own habit, and still good followers.

const STEP := 1.0 / 20.0


func _brains(n: int, temperaments: Array) -> Array:
	var out: Array = []
	for i in n:
		var b := PetBrain.new()
		b._rng.seed = 100 + i
		b.side = TAU * i / n + 0.6
		b.temperament = temperaments[i % temperaments.size()]
		out.append(b)
	return out


## Moves every pet as decide() says for `seconds`; calls `each`(time) after every step.
func _live(brains: Array, at: Array, person: Callable, seconds: float, each: Callable = Callable()) -> void:
	for k in int(seconds / STEP):
		var t := k * STEP
		var p: Vector3 = person.call(t)
		for i in brains.size():
			var b: PetBrain = brains[i]
			b.company = []
			for j in brains.size():
				if j != i:
					b.company.append({"pos": at[j], "habit": brains[j].habit})
			var o := b.decide(at[i], [p], STEP, p)
			if o.teleport is Vector3:
				at[i] = o.teleport
			elif o.target is Vector3:
				var to: Vector3 = o.target
				to.y = at[i].y
				at[i] = (at[i] as Vector3).move_toward(to, float(o.speed) * STEP)
			b.set_meta("pose", o.pose)
		if each.is_valid():
			each.call(t)


func test_two_pets_on_one_spot_step_apart_and_stay_apart() -> void:
	var brains := _brains(2, ["curious"])
	var at := [Vector3(6, 0, 0), Vector3(6, 0, 0)]
	var close := [0]
	_live(brains, at, func(_t: float) -> Vector3: return Vector3.ZERO, 120.0, func(t: float) -> void:
		if t > 3.0 and (at[0] as Vector3).distance_to(at[1]) < 0.5:
			close[0] += 1)
	assert_eq(close[0], 0, "never inside each other")
	for a: Vector3 in at:
		assert_true(a.length() < PetBrain.SETTLE_LEAVE + 0.5, "and both by their person")


func test_they_do_different_things() -> void:
	var brains := _brains(3, ["calm", "playful", "shy"])
	var at := [Vector3(3, 0, 0), Vector3(0, 0, 3), Vector3(-3, 0, 0)]
	var same := [0]
	var seen: Dictionary = {}
	_live(brains, at, func(_t: float) -> Vector3: return Vector3.ZERO, 200.0, func(_t: float) -> void:
		for i in 3:
			seen["%d %s" % [i, brains[i].habit]] = true
			for j in i:
				if brains[i].habit == brains[j].habit:
					same[0] += 1)
	assert_eq(same[0], 0, "no two at the same thing")
	assert_true(seen.size() >= 9, "and each does several things in turn: %s" % [seen.keys()])


func test_they_still_follow_and_apart_while_walking() -> void:
	var brains := _brains(2, ["calm"])
	var at := [Vector3(2, 0, 0), Vector3(2, 0, 0.2)]
	var close := [0]
	_live(brains, at, func(t: float) -> Vector3: return Vector3(t * 4.5, 0, 0), 40.0, func(t: float) -> void:
		if t > 3.0 and (at[0] as Vector3).distance_to(at[1]) < 0.4:
			close[0] += 1)
	for a: Vector3 in at:
		assert_true(a.distance_to(Vector3(180, 0, 0)) < 9.0, "kept up: %s" % a)
	assert_true(close[0] < 40, "side by side, not in one place (%d of 740)" % close[0])


func test_told_to_stay_on_one_spot_they_shuffle_apart_and_sit() -> void:
	var brains := _brains(2, ["calm"])
	var at := [Vector3(2, 0, 0), Vector3(2, 0, 0)]
	for b: PetBrain in brains:
		b.sitting = true
	_live(brains, at, func(_t: float) -> Vector3: return Vector3.ZERO, 6.0)
	assert_true((at[0] as Vector3).distance_to(at[1]) >= PetBrain.ELBOW_ROOM - 0.1)
	assert_true((at[0] as Vector3).distance_to(Vector3(2, 0, 0)) < 1.5, "hardly moved")
	for b: PetBrain in brains:
		assert_eq(b.get_meta("pose"), "sit")


func test_boxed_in_they_make_do() -> void:
	var brains := _brains(2, ["calm"])
	for b: PetBrain in brains:
		b.stands_at = func(_p: Vector3) -> bool: return false
	var at := [Vector3(1, 0, 0), Vector3(1, 0, 0)]
	_live(brains, at, func(_t: float) -> Vector3: return Vector3.ZERO, 30.0)
	assert_eq(at, [Vector3(1, 0, 0), Vector3(1, 0, 0)], "never off a ledge or into a wall")


func test_a_pet_on_its_own_is_as_before() -> void:
	var b := PetBrain.new()
	var o := b.decide(Vector3(2, 0, 0), [Vector3.ZERO], 0.1, Vector3.ZERO)
	assert_eq([o.pose, o.target, b.habit], ["idle", null, ""])
