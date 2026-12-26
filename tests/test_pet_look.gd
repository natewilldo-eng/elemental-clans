extends "res://tests/base_test.gd"
## S5-7: how creatures look and move: PetShape builds each one's parts from its species, PetAnimator moves
## them. What they do is PetBrain's, tested elsewhere.

const SPECIES := ["cat", "hopper", "mosspuff", "wild_dog", "cragling", "tidewhisk", "skerrel", "duskwing"]


func _look(id: String, coat := 0) -> PetAnimator:
	var a := PetAnimator.new()
	a.setup(PetSpecies.load_id(id), coat)
	host.add_child(a)
	return a


func _run(a: PetAnimator, seconds: float, pose: String, speed := 0.0, wet := false, watched: Variant = null) -> void:
	for i in int(seconds / 0.05):
		a.animate(0.05, pose, speed, wet, watched)


func test_every_species_has_its_own_face_and_feet_and_builds() -> void:
	var snouts := {}
	for id: String in SPECIES:
		var s := PetSpecies.load_id(id)
		assert_eq(s.problems, [], id)
		snouts[s.snout] = true
		for coat in s.coats.size():
			var l := PetShape.look(s, coat)
			assert_eq([l.ears.size(), l.thighs.size(), l.shins.size()], [2, 2, 2], id)
			assert_eq(l.tail.size(), int(PetShape.TAILS[s.tail].count), id)
			for m: ArrayMesh in [l.body, l.head, l.eyes] + l.ears + l.thighs + l.shins + l.tail:
				var size := m.get_aabb().size
				assert_true(size.x > 0.005 and size.y > 0.005 and size.z > 0.005 and size.length() < 1.2, "%s has sensible parts" % id)
	assert_eq(snouts.size(), SPECIES.size(), "each its own face")
	var bad := PetSpecies.from_dict({"look": {"snout": "trunk", "feet": "wheels"}})
	assert_eq([bad.snout, bad.feet], ["short", "paws"], "unknown shapes fall back")
	assert_true(str(bad.problems).contains("snout") and str(bad.problems).contains("feet"))


func test_eyes_lie_on_the_head_and_ears_join_it() -> void:
	for id: String in SPECIES:
		var a := _look(id)
		var b := PetShape.build_of(a.species)
		var skull := PetShape._skull(b)
		var box := a.eyes.mesh.get_aabb()
		var front := a.eyes.position.z + box.position.z
		assert_true(front < -SoftShape.front(skull, PetShape.SKULL, b.head.x * 0.27, b.head.y * 0.15) and front > -skull.z / 2.0 - 0.03, "%s: eyes neither sunk in nor sticking out (%.3f)" % [id, front])
		for ear in a.ears:
			assert_true(absf(ear.position.y) <= skull.y / 2.0 and absf(ear.position.x) <= skull.x / 2.0, "%s: ears on the head" % id)
		a.free()


func test_boxes_are_bevelled_and_face_outward() -> void:
	var m := PetShape.mesh([PetShape.box(Vector3(1, 2, 3), Vector3(5, 0, 0), Color.RED)])
	assert_true(m.get_aabb().is_equal_approx(AABB(Vector3(4.5, -1, -1.5), Vector3(1, 2, 3))))
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var order: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	assert_eq(order.size(), (6 * 2 + 12 * 2 + 8) * 3)
	for i in range(0, order.size(), 3):
		var p := v[order[i]]
		var out := (v[order[i + 2]] - p).cross(v[order[i + 1]] - p)
		assert_true(out.dot(n[order[i]]) > 0.0 and n[order[i]].dot(p - Vector3(5, 0, 0)) > 0.0, "triangle %d faces out" % i)


func test_the_same_look_is_shared_and_let_go() -> void:
	var a := _look("cat", 1)
	var b := _look("cat", 1)
	var c := _look("cat", 2)
	assert_true(a.body.mesh == b.body.mesh, "same coat, same mesh")
	assert_true(a.body.mesh != c.body.mesh, "another coat, another")
	var kept: WeakRef = weakref(a.body.mesh)
	a.free()
	assert_true(kept.get_ref() != null, "still worn")
	b.free()
	c.free()
	assert_true(kept.get_ref() == null, "nobody wears it: gone")


func test_what_each_pose_does() -> void:
	var cat := PetSpecies.load_id("cat")
	assert_eq(PetAnimator.choose("idle", 0.0, cat, false).move, "still")
	assert_eq(PetAnimator.choose("walk", 0.1, cat, false).move, "still", "stuck: no walking on the spot")
	assert_eq(PetAnimator.choose("walk", cat.walk_speed, cat, false).move, "walk")
	assert_eq(PetAnimator.choose("walk", cat.run_speed, cat, false).move, "run")
	assert_eq(PetAnimator.choose("walk", 3.0, PetSpecies.load_id("cragling"), false).move, "hop")
	assert_eq(PetAnimator.choose("walk", 3.0, PetSpecies.load_id("mosspuff"), false).move, "waddle")
	assert_eq(PetAnimator.choose("idle", 0.0, cat, true).move, "paddle", "treading water")
	for e: Array in [["idle", "stand", "open"], ["sit", "sit", "open"], ["lie", "lie", "drowsy"], ["curl", "curl", "shut"]]:
		var c := PetAnimator.choose(e[0], 0.0, cat, false)
		assert_eq([c.stance, c.eyes], [e[1], e[2]], e[0])
	assert_false(PetAnimator.choose("curl", 0.0, cat, false).looks, "asleep")


func test_legs_step_quicker_and_wider_with_speed_and_rest_when_still() -> void:
	var a := _look("cat")
	var most := {}
	var turns := {}
	for speed: float in [1.0, 5.0]:
		_run(a, 1.0, "walk", speed)
		var was := 0.0
		for i in 100:
			a.animate(0.02, "walk", speed, false, null)
			var now := a.legs[0].rotation.x
			most[speed] = maxf(most.get(speed, 0.0), absf(now))
			turns[speed] = int(turns.get(speed, 0)) + (1 if now * was < 0.0 else 0)
			was = now
			assert_near(a.legs[0].rotation.x, a.legs[3].rotation.x, 0.001, "diagonal legs together")
	assert_true(most[5.0] > most[1.0] * 1.5 and turns[5.0] > turns[1.0], "%s %s" % [most, turns])
	_run(a, 1.0, "idle")
	for l in a.legs:
		assert_near(l.rotation.x, 0.0, 0.001, "standing")
	a.free()


func test_eyes_blink_awake_and_stay_shut_asleep_while_it_breathes() -> void:
	var a := _look("cat")
	var shut := 0
	var open := 0
	for i in 400:
		a.animate(0.05, "idle", 0.0, false, null)
		if a.eyes.scale.y < 0.5:
			shut += 1
		else:
			open += 1
	assert_true(shut > 0 and open > shut * 5, "blinks now and then (%d shut, %d open)" % [shut, open])
	_run(a, 1.0, "curl")
	var low := 9.0
	var high := 0.0
	for i in 120:
		a.animate(0.05, "curl", 0.0, false, Vector3(0, 0.5, -2))
		assert_true(a.eyes.scale.y < 0.2, "asleep")
		low = minf(low, a.body.scale.y)
		high = maxf(high, a.body.scale.y)
	assert_true(high - low > 0.05, "breathing")
	a.free()


func test_heads_turn_to_someone_near_but_not_behind_or_far() -> void:
	assert_true((PetAnimator.gaze_for(Vector3(-2, 1, -2)) as Vector2).x > 0.5, "to its left")
	assert_true((PetAnimator.gaze_for(Vector3(2, 1, -2)) as Vector2).x < -0.5, "to its right")
	assert_true((PetAnimator.gaze_for(Vector3(0, 1.5, -2)) as Vector2).y > 0.4, "up at a face")
	assert_eq(PetAnimator.gaze_for(Vector3(0, 0, 3)), null, "behind it")
	assert_eq(PetAnimator.gaze_for(Vector3(0, 0, -20)), null, "far off")
	for id: String in SPECIES:
		var a := _look(id)
		var left := 0.0
		for i in 400:
			a.animate(0.05, "sit", 0.0, false, Vector3(-2, 1, -1.5))
			left = maxf(left, a.head.rotation.y)
		assert_true(left > 0.7, "%s looks round at you" % id)
		a.free()


func test_a_happy_hop_and_shaking_dry() -> void:
	var a := _look("wild_dog")
	_run(a, 0.5, "idle")
	a.be_happy()
	var high := 0.0
	for i in 30:
		a.animate(0.05, "idle", 0.0, false, null)
		high = maxf(high, a.position.y)
	assert_true(high > 0.08, "hops")
	assert_false(a.is_happy(), "and settles")
	assert_near(a.position.y, 0.0, 0.001)
	_run(a, 1.0, "walk", 3.0, true)
	assert_false(a.is_shaking(), "still swimming")
	a.animate(0.05, "walk", 3.0, false, null)
	assert_true(a.is_shaking(), "out of the water")
	_run(a, 1.5, "idle")
	assert_false(a.is_shaking())
	assert_near(a.rotation.z, 0.0, 0.001)
	a.free()


func test_a_treat_makes_a_pet_happy_on_every_peer() -> void:
	for kind: String in PetSync.HAPPY_EVENTS:
		assert_true(PetSync.EVENT_KEYS.has(kind), kind)
	var sync := PetSync.new()
	var p := PetSync.Pet.new()
	p.species = PetSpecies.load_id("cat")
	p.body = PetBody.new()
	p.body.setup(false, null, p.species)
	host.add_child(p.body)
	sync._show_event(p, "stay", "Ada")
	assert_false(p.body._visual.is_happy())
	sync._show_event(p, "treat", "Ada")
	assert_true(p.body._visual.is_happy())
	p.body.free()
	sync.free()
