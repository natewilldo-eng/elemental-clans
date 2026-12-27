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


func test_pets_step_out_of_people() -> void:
	# S15-7: alone with its person near, told to stay, waiting for an owner who is away, and wild.
	for how: String in ["with", "stays", "away", "wild"]:
		var b := PetBrain.new()
		b.side = 1.0
		b.sitting = how == "stays"
		if how == "wild":
			b.wild_home = Vector3(5, 0, 0)
		var at := Vector3(5, 0, 0)
		b.people = [Vector3(5, 0, 0)]
		var players: Array = [] if how == "away" else [Vector3(6.5, 0, 0)] if how != "wild" else [Vector3(60, 0, 0)]
		for k in 60:
			var o := b.decide(at, players, STEP, null)
			if o.target is Vector3:
				at = at.move_toward(o.target, float(o.speed) * STEP)
		assert_true(at.distance_to(Vector3(5, 0, 0)) >= PetBrain.PEOPLE_ROOM - 0.01, "%s: %.2f" % [how, at.distance_to(Vector3(5, 0, 0))])
		assert_true(at.distance_to(Vector3(5, 0, 0)) < 1.6, "%s: no further than it must" % how)
		b.people = [at + Vector3(0, 3, 0)]
		assert_eq(b.decide(at, players, STEP, null).target if how != "with" else null, null, "somebody upstairs is not in the way")


func test_people_make_room_for_one_another() -> void:
	var n := NpcSync.new()
	host.add_child(n)
	n.set_process(false)
	n._hour_override = 12.0
	var spot := Vector3(10.5, 5, 10.5)
	for i in 3:
		n._add_body("p%d" % i, {"id": "p%d" % i, "display_name": "P", "look": {}, "role": ""}, null)
		n._called["p%d" % i] = {"pos": spot + Vector3(0.1 * i, 0, 0), "facing": Vector3.BACK, "walking": false, "way": [], "face": spot + Vector3.BACK, "home": false}
	n._called["p2"].pos = spot + Vector3(0, 4, 0)
	var by := n.make_room()
	assert_false(by.has("p2"), "upstairs")
	var a: Vector3 = n._called.p0.pos + by.p0
	var b: Vector3 = n._called.p1.pos + by.p1
	assert_near(a.distance_to(b), NpcSync.ROOM, 0.01)
	assert_eq(n.make_room(), by, "the same every time")
	# Two on the same way together, and two who meet: each keeps to a side.
	for turned: float in [1.0, -1.0]:
		n._called.p1.pos = n._called.p0.pos
		n._called.p0.merge({"walking": true, "facing": Vector3.BACK}, true)
		n._called.p1.merge({"walking": true, "facing": Vector3.BACK * turned}, true)
		by = n.make_room()
		assert_near((by.p0 as Vector3).distance_to(by.p1), NpcSync.ROOM, 0.01)
		assert_near((by.p0 as Vector3).z, 0.0, 0.001, "aside, not back")
	# A wall on one side: they try the other ways, and stay where they are if there is none.
	n._called.p0.walking = false
	n._called.p1.walking = false
	n.stands_at = func(at: Vector3) -> bool: return at.x > spot.x - 0.1
	for key: String in n.make_room():
		assert_true((n.make_room()[key] as Vector3).x > -0.1)
	n.stands_at = func(_at: Vector3) -> bool: return false
	assert_true(n.make_room().is_empty())
	# It is what is drawn, a little at a time.
	n.stands_at = Callable()
	for i in 60:
		n._place_all(0.05)
	assert_near((n.residents.p0.body as Node3D).position.distance_to((n.residents.p1.body as Node3D).position), NpcSync.ROOM, 0.05)
	n.free()
