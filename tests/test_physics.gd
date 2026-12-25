extends "res://tests/base_test.gd"
## S4-1: stepping up onto low things, the jump grace after an edge, small landings, sliding along
## walls, and pets stepping up. Real physics against plain boxes (no terrain needed).

const PC := preload("res://scripts/player/player_controller.gd")

var _made: Array[Node] = []


## A box from `low` (its lowest corner) of `size`.
func _box(low: Vector3, size: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	var s := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	s.shape = shape
	b.add_child(s)
	host.add_child(b)
	b.global_position = low + size / 2.0
	_made.append(b)
	return b


func _floor() -> void:
	_box(Vector3(-20, -1, -20), Vector3(40, 1, 40))


func _player(at: Vector3) -> PlayerController:
	var p: PlayerController = load("res://scenes/player/player.tscn").instantiate()
	host.add_child(p)
	p.global_position = at
	p.waiting_for_ground = false
	_made.append(p)
	return p


func _capsule(at: Vector3) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	var s := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = 1.75
	s.shape = shape
	s.position.y = 0.875
	body.add_child(s)
	host.add_child(body)
	body.global_position = at
	_made.append(body)
	return body


func test_only_land_counts_as_ground_when_waking() -> void:
	# A pet that caught up, another player, or land under blocks that have not loaded: none of them is ground.
	var p := _player(Vector3(0.5, 12, 0.5))
	p.block_at = func(c: Vector3i) -> int: return TerrainGenerator.STONE if c.y < 10 else TerrainGenerator.AIR
	p.respawn(Vector3(0.5, 12, 0.5))
	_capsule(Vector3(0.5, 9, 0.5))
	var pet := _capsule(Vector3(0.5, 6, 0.5))
	pet.collision_layer = PetBody.PET_LAYER
	for i in 5:
		await host.get_tree().physics_frame
	assert_true(p.waiting_for_ground, "creatures and players are not ground")
	_floor()  # (at y 0, far below the land that has not loaded)
	for i in 5:
		await host.get_tree().physics_frame
	assert_true(p.waiting_for_ground, "nor is land deep below")
	assert_near(p.global_position.y, 12.0, 0.01)
	_box(Vector3(-20, 9, -20), Vector3(40, 1, 40))
	for i in 5:
		await host.get_tree().physics_frame
	assert_false(p.waiting_for_ground, "the land itself is")
	_clean()


func test_nobody_stays_inside_the_earth() -> void:
	var p := _player(Vector3(0.5, -40, 0.5))
	p.block_at = func(c: Vector3i) -> int: return TerrainGenerator.STONE if c.y < 10 else TerrainGenerator.AIR
	for i in 40:
		await host.get_tree().physics_frame
	assert_near(p.global_position.y, 10.05, 0.02, "lifted to the first gap above")
	assert_true(p.waiting_for_ground)
	_clean()


func _clean() -> void:
	Input.action_release("move_forward")
	Input.action_release("jump")
	for n in _made:
		if is_instance_valid(n):
			n.free()
	_made.clear()


func _frames(n: int) -> void:
	for i in n:
		await host.get_tree().physics_frame


func test_the_step_check_climbs_low_things_only() -> void:
	_floor()
	_box(Vector3(-2, 0, -1.0), Vector3(4, 0.5, 1))  # a bed-height step ahead (towards -z)
	_box(Vector3(4, 0, -1.0), Vector3(4, 1.0, 1))  # a full block ahead of a second spot
	var body := _capsule(Vector3(0, 0, 0.36))  # its front touching the step
	var body2 := _capsule(Vector3(6, 0, 0.36))
	await _frames(2)
	var rise := StepUp.try(body, Vector3(0, 0, -0.08), PC.STEP_HEIGHT, PC.STEP_FORWARD)
	assert_near(rise, 0.5, 0.02, "up onto the half-block step")
	assert_near(body.global_position.y, 0.5, 0.02)
	assert_eq(StepUp.try(body2, Vector3(0, 0, -0.08), PC.STEP_HEIGHT, PC.STEP_FORWARD), 0.0, "never a full block")
	assert_near(body2.global_position.y, 0.0, 0.001, "and it did not move")
	assert_eq(StepUp.try(body2, Vector3.ZERO, PC.STEP_HEIGHT, PC.STEP_FORWARD), 0.0, "not walking: no step")
	_clean()


func test_no_step_under_a_low_ceiling_or_off_a_drop() -> void:
	_floor()
	_box(Vector3(-2, 0, -1.0), Vector3(4, 0.5, 1))
	_box(Vector3(-2, 2.0, -3.0), Vector3(4, 1, 4))  # a ceiling just above the head
	var body := _capsule(Vector3(0, 0, 0.36))
	await _frames(2)
	assert_eq(StepUp.try(body, Vector3(0, 0, -0.08), PC.STEP_HEIGHT, PC.STEP_FORWARD), 0.0, "no room to rise")
	_clean()
	var edge := _box(Vector3(-2, -1, 0), Vector3(4, 1, 4))  # ground only behind; ahead is a drop
	var body2 := _capsule(Vector3(0, 0, 0.3))
	await _frames(2)
	assert_eq(StepUp.try(body2, Vector3(0, 0, -0.08), PC.STEP_HEIGHT, PC.STEP_FORWARD), 0.0, "a drop is not a step")
	assert_true(is_instance_valid(edge))
	_clean()


func test_a_player_walks_onto_a_bed_without_jumping_but_not_up_a_block() -> void:
	_floor()
	_box(Vector3(-2, 0, -8.0), Vector3(4, 0.5, 7))  # bed height from 1 m ahead, 7 m long
	var p := _player(Vector3(0, 0, 0))
	await _frames(5)
	Input.action_press("move_forward")
	var highest_speed_up := 0.0
	for i in 60:
		await _frames(1)
		highest_speed_up = maxf(highest_speed_up, p.velocity.y)
	Input.action_release("move_forward")
	assert_near(p.global_position.y, 0.5, 0.05, "on top of the low block")
	assert_true(p.global_position.z < -1.2, "and walked on over it, z %s" % p.global_position.z)
	assert_true(highest_speed_up < 1.0, "without a jump")
	_clean()
	_floor()
	_box(Vector3(-2, 0, -3.0), Vector3(4, 1.0, 2))  # a full block
	var q := _player(Vector3(0, 0, 0))
	await _frames(5)
	Input.action_press("move_forward")
	await _frames(60)
	Input.action_release("move_forward")
	assert_near(q.global_position.y, 0.0, 0.05, "a full block still needs a jump")
	_clean()


func test_walking_down_a_low_step_keeps_the_feet_on_it() -> void:
	_floor()
	_box(Vector3(-2, 0, -2.0), Vector3(4, 0.5, 4))  # standing on bed height; it ends at z = -2
	var p := _player(Vector3(0, 0.5, 0))
	await _frames(5)
	Input.action_press("move_forward")
	var airborne := 0
	for i in 40:
		await _frames(1)
		if not p.is_on_floor():
			airborne += 1
	Input.action_release("move_forward")
	assert_near(p.global_position.y, 0.0, 0.05, "down on the floor")
	assert_true(airborne <= 6, "no slow little fall on the way down (%s frames in the air)" % airborne)
	_clean()


func test_a_jump_still_counts_just_after_walking_off_an_edge() -> void:
	assert_true(PC.can_jump(true, 0.0, false), "on the floor")
	assert_true(PC.can_jump(false, PC.COYOTE_SECONDS * 0.5, false), "just walked off: still counts")
	assert_false(PC.can_jump(false, PC.COYOTE_SECONDS + 0.05, false), "too late")
	assert_false(PC.can_jump(false, 0.02, true), "already jumped: no second jump")
	# For real: walk off a high ledge and press jump a moment later.
	_floor()
	_box(Vector3(-2, 0, -0.5), Vector3(4, 3, 4))  # a ledge 3 m up; its edge is at z = -0.5
	var p := _player(Vector3(0, 3, 1.0))
	await _frames(5)
	Input.action_press("move_forward")
	for i in 120:
		await _frames(1)
		if not p.is_on_floor():
			break
	assert_false(p.is_on_floor(), "walked off the edge")
	await _frames(3)  # 0.05 s later
	Input.action_press("jump")
	await _frames(2)
	Input.action_release("jump")
	Input.action_release("move_forward")
	assert_true(p.velocity.y > 4.0, "the late jump counted (%s)" % p.velocity.y)
	_clean()


func test_small_drops_give_a_little_and_comfort_view_none() -> void:
	assert_eq(PC.small_dip(PC.JUMP_VELOCITY), 0.0, "an ordinary jump landing: nothing")
	assert_eq(PC.small_dip(4.4), 0.0, "a one-block drop: nothing")
	var d := PC.small_dip(8.0)
	assert_true(d > 0.0 and d <= PC.SMALL_DIP, "a three-block drop gives a little (%s)" % d)
	assert_eq(PC.small_dip(PC.SOFT_LANDING_SPEED + 1.0), 0.0, "big falls are the soft landing instead")
	var p := _player(Vector3(0, 50, 0))
	p.set_physics_process(false)
	p.comfort = false
	assert_eq(p.on_landed(8.0), 0.0, "not a soft landing")
	assert_true(p._dip > 0.0 and p.stagger == 0.0, "a little dip, no stagger")
	p._dip = 0.0
	p.comfort = true
	p.on_landed(8.0)
	assert_eq(p._dip, 0.0, "comfort view: no dip")
	_clean()


func test_pushing_into_a_wall_at_an_angle_slides_along_it() -> void:
	_floor()
	_box(Vector3(-20, 0, -2.0), Vector3(40, 3, 1))  # a long wall across the way at z = -1
	var p := _player(Vector3(0, 0, 0))
	p.rotation.y = deg_to_rad(30)  # walking forward at 30 degrees into the wall
	await _frames(5)
	Input.action_press("move_forward")
	await _frames(90)
	Input.action_release("move_forward")
	assert_true(p.global_position.z > -1.0, "did not pass the wall")
	assert_true(p.global_position.x < -1.5, "slid along it, x %s" % p.global_position.x)
	_clean()


func test_a_pet_steps_onto_a_low_block_and_hops_a_full_one() -> void:
	_floor()
	_box(Vector3(-2, 0, -3.0), Vector3(4, 0.3, 2))  # cat-bed height
	var cat := PetBody.new()
	cat.setup(false, null, PetSpecies.load_id("cat"), 1)
	host.add_child(cat)
	_made.append(cat)
	cat.global_position = Vector3(0, 0, 0)
	await _frames(3)
	var order := {"pose": "walk", "teleport": null, "target": Vector3(0, 0, -2.5), "speed": 3.0}
	var highest_speed_up := 0.0
	for i in 60:
		cat.move_step(order, 1.0 / 60.0)
		highest_speed_up = maxf(highest_speed_up, cat.velocity.y)
		await _frames(1)
	assert_near(cat.global_position.y, 0.3, 0.05, "on the low block")
	assert_true(highest_speed_up < 1.0, "stepped, did not hop")
	_clean()


func test_ground_is_found_when_standing_a_hair_under_its_surface() -> void:
	_floor()
	var p := _player(Vector3(0, -0.00001, 0))
	await host.get_tree().physics_frame
	assert_true(p._ground_below(), "back where they left off, they do not hang there waiting")
	p.global_position = Vector3(0, 300, 0)
	assert_false(p._ground_below(), "nothing within reach below")
	_clean()


func test_players_on_one_spot_do_not_throw_each_other_up() -> void:
	# S8-16: three got out of the sleigh on the same spot. The other two are copies that follow a little late.
	_floor()
	var me := _player(Vector3(0, 0.05, 0))
	var others: Array[PlayerController] = []
	for i in 2:
		var o := _player(Vector3(3.0 + i * 3.0, 0.05, 0))
		o.set_physics_process(false)
		others.append(o)
	await _frames(3)
	me.global_position = Vector3(0, 0.05, 0)  # (new players are all at the world's middle for a moment)
	me.velocity = Vector3.ZERO
	var trail: Array[Vector3] = []
	var highest := 0.0
	for i in 60:
		trail.append(me.global_position)
		highest = maxf(highest, me.global_position.y)
		for o in others:
			o.global_position = trail[maxi(i - 3, 0)]
		await _frames(1)
	assert_true(highest < 0.2, "thrown up to %.2f" % highest)
	assert_eq(me.get_collision_exceptions().size(), 2)
	for o in others:
		o.global_position = Vector3(1.0, 0.0, 0)
	await _frames(2)
	assert_eq(me.get_collision_exceptions().size(), 0, "solid again once they are apart")
	# On somebody's head one stands, and is not carried off when they are suddenly elsewhere.
	others[0].global_position = Vector3(0, 0, 0)
	me.global_position = Vector3(0, 1.8, 0)
	await _frames(10)
	assert_true(me.global_position.y > 1.6)
	others[0].global_position = Vector3(0, 8, 0)
	await _frames(20)
	assert_true(me.global_position.y < 2.0 and Vector2(me.global_position.x, me.global_position.z).length() < 1.0, str(me.global_position))
	_clean()
