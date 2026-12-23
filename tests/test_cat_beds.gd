extends "res://tests/base_test.gd"
## S3-14: a cat with nothing to do curls up in a free cat bed near by; it gets up when its person
## walks off, calls it, or the bed is broken; two cats never share a bed.

const SEED := 12345
const ID_A := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const HOME := Vector3(0.5, 29, 0.5)
const A := 2
const AT := Vector3(40.5, 0, 40.5)


func _world() -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	var person := Node3D.new()
	host.add_child(person)
	person.global_position = _ground(0, 0) + Vector3(0, 0.1, 0)
	c.inventories[A] = Inventory.new(reg)
	var s := PetSync.new()
	s.player_for = func(id: int) -> Node3D: return person if id == A else null
	s.player_positions = func() -> Array: return [person.global_position]
	s.transport = func(_peer: int, _method: StringName, _args: Array) -> void: pass
	host.add_child(s)
	var mm := host.get_node("/root/MultiplayerManager")
	mm.players[A] = {"name": "Ana", "id": ID_A}
	s.setup(c, HOME, null, 1)
	s.set_physics_process(false)  # the tests step it themselves
	return {"c": c, "s": s, "person": person, "mm": mm}


func _free(w: Dictionary) -> void:
	w.mm.players.erase(A)
	w.s.free()
	w.person.free()
	w.c.free()


## The top of the ground `dx`, `dz` blocks from AT.
func _ground(dx: int, dz: int) -> Vector3:
	var x := int(AT.x) + dx
	var z := int(AT.z) + dz
	return Vector3(x + 0.5, TerrainGenerator.height_at(SEED, x, z) + 1, z + 0.5)


func _bed(w: Dictionary, dx: int, dz: int) -> Vector3i:
	var cell := Vector3i(_ground(dx, dz).floor())
	assert_true(w.c.world_edit(cell, BlockLibrary.CAT_BED).ok)
	return cell


func _cat(w: Dictionary, dx: float = 1.5) -> PetSync.Pet:
	w.c.inventories[A].add("catnip", 1)
	var p: PetSync.Pet = w.s._add_wild({"key": "w%d_0_0" % (100 + int(dx * 10)), "pos": w.person.global_position + Vector3(dx, 0.5, 0), "species": "cat", "coat_roll": 1})
	assert_eq(w.s.handle_interact(A, "catnip", p.id), "claimed")
	return p


func _steps(w: Dictionary, p: PetSync.Pet, n: int, dt: float = 1.0) -> void:
	for i in n:
		w.s._bed_step(p, w.person, dt)


func test_only_cats_sleep_in_beds() -> void:
	assert_true(PetSync.species_for("cat").sleeps_in_beds)
	for id in ["hopper", "mosspuff", "wild_dog"]:
		assert_false(PetSync.species_for(id).sleeps_in_beds, id)


func test_an_idle_cat_picks_a_free_bed_and_two_cats_never_share_one() -> void:
	var w := _world()
	var one := _cat(w, 1.5)
	var two := _cat(w, -1.5)
	var bed := _bed(w, 3, 0)
	_steps(w, one, 2)
	assert_eq(one.bed, null, "its person has not been still for long yet")
	_steps(w, one, 2)
	assert_eq(one.bed, bed, "its person stood still: it picks the bed")
	assert_eq(w.s.bed_claims, {bed: one.id})
	_steps(w, two, 5)
	assert_eq(two.bed, null, "that bed is taken")
	var other := _bed(w, -3, 1)
	_steps(w, two, 2)
	assert_eq(two.bed, other, "the free one")
	assert_eq(w.s.bed_claims.size(), 2)
	# It walks over, then hops in and curls up.
	var spot := PetSync.bed_spot(bed)
	var far := spot + Vector3(-4, 0, 0)
	var order := one.brain.decide(far, [w.person.global_position], 0.1, w.person.global_position)
	assert_eq(order.pose, "walk")
	assert_eq(order.target, spot)
	order = one.brain.decide(spot + Vector3(-1.0, 0.2, 0), [w.person.global_position], 0.1, w.person.global_position)
	assert_eq(order.pose, "curl", "close: it hops in")
	assert_eq(order.place, spot)
	order = one.brain.decide(spot, [w.person.global_position], 0.1, w.person.global_position)
	assert_eq(order.pose, "curl")
	assert_false(order.has("place"), "already in it")
	_free(w)


func test_a_cat_gets_up_when_its_person_walks_off_calls_it_or_the_bed_breaks() -> void:
	var w := _world()
	var p := _cat(w)
	var bed := _bed(w, 3, 0)
	_steps(w, p, 4)
	assert_eq(p.bed, bed)
	# Walks off.
	w.person.global_position += Vector3(12, 0, 0)
	_steps(w, p, 1)
	assert_eq(p.bed, null, "its person walked off: it follows")
	assert_eq(p.brain.bed_spot, null)
	assert_true(w.s.bed_claims.is_empty())
	assert_eq(w.s.free_bed_near(PetSync.bed_spot(bed), w.person.global_position), null, "a bed far from its person is not chosen")
	# Back and still: in again. Then called.
	w.person.global_position -= Vector3(12, 0, 0)
	_steps(w, p, 4)
	assert_eq(p.bed, bed)
	assert_eq(w.s.handle_command(A, p.id, "follow"), "follow")
	assert_eq(p.bed, null, "called: it gets up")
	_steps(w, p, 10)
	assert_eq(p.bed, null, "and does not go straight back")
	_steps(w, p, 15)
	assert_eq(p.bed, bed, "a while later it does")
	# The bed is broken.
	assert_true(w.c.world_edit(bed, TerrainGenerator.AIR).ok)
	_steps(w, p, 1)
	assert_eq(p.bed, null, "no bed")
	assert_true(w.s.bed_claims.is_empty())
	_free(w)


func test_a_cat_told_to_stay_keeps_its_bed_and_a_busy_person_gets_no_nap() -> void:
	var w := _world()
	var p := _cat(w)
	var bed := _bed(w, 3, 0)
	for i in 6:
		w.person.global_position += Vector3(0, 0, 1.0)  # walking about
		_steps(w, p, 1)
	assert_eq(p.bed, null, "its person keeps moving")
	w.person.global_position = _ground(0, 0) + Vector3(0, 0.1, 0)
	assert_eq(w.s.handle_command(A, p.id, "stay"), "stay")
	_steps(w, p, 1)
	assert_eq(p.bed, bed, "told to stay: it curls up at once")
	w.person.global_position += Vector3(30, 0, 0)
	_steps(w, p, 3)
	assert_eq(p.bed, bed, "staying means staying, even with its person gone")
	assert_eq(p.brain.decide(PetSync.bed_spot(bed), [], 0.1).pose, "curl", "curled up, not sitting")
	p.brain.machine.apply_damage(100.0)
	_steps(w, p, 1)
	assert_eq(p.bed, null, "hurt: it lies where it is (and the bed is free)")
	_free(w)
