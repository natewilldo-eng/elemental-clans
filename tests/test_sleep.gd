extends "res://tests/base_test.gd"

## S3-11: sleeping through the night. One player alone sleeps to morning; with two, the night passes
## only once both are in bed; getting up (or walking off) cancels it. The host checks every rule.

const SEED := 12345


func _world(peers: Array) -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	var dn := DayNight.new()
	dn.setup(DayClock.load_default(), null, null, true)
	host.add_child(dn)
	dn.set_process(false)  # the clock moves only when a test says so
	var bodies := {}
	for peer: int in peers:
		var b := Node3D.new()
		host.add_child(b)
		bodies[peer] = b
	var s := SleepSync.new()
	s.player_for = func(peer: int) -> Node3D: return bodies.get(peer)
	var list := {"peers": peers.duplicate()}  # (a lambda keeps a copy of plain locals)
	s.player_peers = func() -> Array: return list.peers
	var sent: Array = []
	s.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	host.add_child(s)
	s.setup(c, dn, 1)
	s.set_physics_process(false)
	s.rest_seconds = 0.0  # S3-11 tests: morning at once (the rest is tested on its own)
	var heard := {"sleepers": [], "mornings": 0}
	s.sleepers_changed.connect(func(p: Array, total: int, _rest: float) -> void: heard.sleepers.append([p.duplicate(), total]))
	s.woke_up.connect(func() -> void: heard.mornings += 1)
	return {"c": c, "dn": dn, "s": s, "bodies": bodies, "sent": sent, "heard": heard, "list": list}


func _free(w: Dictionary) -> void:
	w.s.free()
	for b: Node3D in w.bodies.values():
		b.free()
	w.dn.free()
	w.c.free()


## Places a bed with its foot at `cell` and its head one step along +x, and stands `peer` beside it.
func _bed(w: Dictionary, cell: Vector3i, peer: int) -> void:
	assert_true(w.c.world_bed(cell))
	(w.bodies[peer] as Node3D).global_position = SleepSync.bed_top(cell) + Vector3(0, 0, 1)


func test_the_bed_is_a_block_you_can_craft() -> void:
	var reg := ItemRegistry.load_file()
	assert_eq(reg.block_id("bed"), BlockLibrary.BED)
	assert_eq(reg.item_for_block(BlockLibrary.BED), "bed")
	assert_eq(Crafter.load_file(reg).recipes["bed"].station, "workbench")
	assert_true(BlockLibrary.block_ids().has(BlockLibrary.BED), "the mesher can draw it")
	assert_eq(BlockLibrary.tiles_for(BlockLibrary.BED)[VoxelBlockyModel.SIDE_POSITIVE_Y], BlockTextures.Tile.BED_TOP)


func test_one_player_alone_sleeps_to_morning() -> void:
	var w := _world([1])
	var s: SleepSync = w.s
	var clock: DayClock = w.dn.clock
	var cell := Vector3i(3, 40, 3)
	_bed(w, cell, 1)
	clock.hour = 12.0
	assert_eq(s.handle_sleep(1, cell).error, "not_night", "not in the daytime")
	clock.hour = 21.0
	var day: int = clock.day
	assert_eq(s.handle_sleep(1, Vector3i(9, 40, 9)).error, "not_a_bed")
	assert_eq(s.handle_sleep(1, "x").error, "malformed")
	assert_eq(s.handle_sleep(7, cell).error, "no_player")
	var r: Dictionary = s.handle_sleep(1, cell)
	assert_eq(r.error, "")
	assert_true(r.morning, "alone: straight to morning")
	assert_near(clock.hour, clock.wake_hour, 0.001)
	assert_eq(clock.day, day + 1, "the next morning")
	assert_eq(w.heard.mornings, 1)
	assert_true(s.in_bed.is_empty(), "everyone is up")
	_free(w)


func test_two_players_the_night_passes_only_when_both_are_in_bed() -> void:
	var w := _world([1, 2])
	var s: SleepSync = w.s
	var clock: DayClock = w.dn.clock
	var a := Vector3i(3, 40, 3)
	var b := Vector3i(6, 40, 3)
	_bed(w, a, 1)
	_bed(w, b, 2)
	clock.hour = 2.0
	assert_false(s.handle_sleep(1, a).morning)
	assert_eq(w.heard.sleepers[-1], [[1], 2], "one of two in bed")
	assert_eq(w.sent[-1], [2, &"sleepers", [[1], 2, 0.0]], "and the other player hears it")
	assert_eq(s.handle_sleep(2, a).error, "taken", "one player per bed")
	# The host gets up again: that cancels it.
	s.handle_wake(1)
	assert_eq(w.heard.sleepers[-1], [[], 2])
	assert_false(s.handle_sleep(2, b).morning)
	assert_near(clock.hour, 2.0, 0.001, "still night")
	assert_true(s.handle_sleep(1, a).morning, "both in bed: morning")
	assert_near(clock.hour, clock.wake_hour, 0.001)
	assert_eq(w.sent[-1], [2, &"morning", []])
	_free(w)


func test_walking_off_or_leaving_takes_you_out_of_bed() -> void:
	var w := _world([1, 2, 3])
	var s: SleepSync = w.s
	var clock: DayClock = w.dn.clock
	clock.hour = 20.0
	var cells := [Vector3i(3, 40, 3), Vector3i(6, 40, 3), Vector3i(9, 40, 3)]
	for i in 3:
		_bed(w, cells[i], i + 1)
	s.handle_sleep(1, cells[0])
	s.handle_sleep(2, cells[1])
	(w.bodies[1] as Node3D).global_position += Vector3(20, 0, 0)  # walked off
	s.tick()
	assert_false(s.in_bed.has(1))
	assert_true(s.in_bed.has(2))
	assert_eq(s.handle_sleep(9, cells[0]).error, "no_player")
	# Player 1 leaves the game while 2 and 3 are in bed: everyone left is asleep, so it is morning.
	s.handle_sleep(3, cells[2])
	assert_near(clock.hour, 20.0, 0.001, "player 1 is still up")
	w.list.peers.erase(1)
	s.tick()
	assert_near(clock.hour, clock.wake_hour, 0.001, "the two left both slept")
	# A bed broken under a sleeper wakes them.
	clock.hour = 22.0
	s.handle_sleep(2, cells[1])
	assert_true(s.in_bed.has(2))
	assert_true(w.c.world_edit(cells[1], TerrainGenerator.AIR).ok)
	s.tick()
	assert_false(s.in_bed.has(2))
	_free(w)


func test_the_player_lies_still_and_gets_up_by_moving() -> void:
	for i in 2:  # (a key that an earlier test pressed counts as just pressed until a moment has passed)
		await host.get_tree().physics_frame
		await host.get_tree().process_frame
	var p: PlayerController = load("res://scenes/player/player.tscn").instantiate()
	host.add_child(p)
	p.waiting_for_ground = false
	var got_up: Array = []
	p.wants_to_get_up.connect(func() -> void: got_up.append(true))
	p.lie_down(Vector3(3.5, 40.5, 3.5))
	assert_true(p.sleeping)
	assert_eq(p.global_position, Vector3(3.5, 40.5, 3.5))
	p._physics_process(0.1)
	assert_eq(p.global_position, Vector3(3.5, 40.5, 3.5), "no falling or drifting in bed")
	assert_true(got_up.is_empty())
	Input.action_press("move_forward")
	p._physics_process(0.1)
	Input.action_release("move_forward")
	assert_false(p.sleeping)
	assert_eq(got_up, [true], "moving gets you up")
	p.free()


func test_the_prompt_offers_sleep_only_at_night() -> void:
	assert_eq(InteractPrompt.prompt_text({"type": "bed", "key": "bed", "night": true}, false), Strings.t("ui.interact.bed"))
	assert_eq(InteractPrompt.prompt_text({"type": "bed", "key": "bed", "night": false}, false), Strings.t("ui.interact.bed_day"))


func test_sleepers_get_up_at_dawn_if_others_stayed_up() -> void:
	var w := _world([1, 2])
	var s: SleepSync = w.s
	var clock: DayClock = w.dn.clock
	_bed(w, Vector3i(3, 40, 3), 1)
	clock.hour = 5.0
	s.handle_sleep(1, Vector3i(3, 40, 3))
	s.tick()
	assert_true(s.in_bed.has(1))
	clock.hour = clock.dawn_hour + 0.01
	s.tick()
	assert_true(s.in_bed.is_empty())
	assert_eq(w.heard.mornings, 1)
	assert_near(clock.hour, clock.dawn_hour + 0.01, 0.001, "no time skipped")
	_free(w)


func test_the_night_does_not_wait_for_a_player_on_a_break() -> void:
	var w := _world([1, 2])
	var s: SleepSync = w.s
	var a := Vector3i(3, 40, 3)
	_bed(w, a, 1)
	w.dn.clock.hour = 2.0
	var on := {"break": false}
	s.resting = func(peer: int) -> bool: return peer == 2 and on.break
	assert_false(s.handle_sleep(1, a).morning)
	s.tick(0.1)
	assert_near(w.dn.clock.hour, 2.0, 0.001, "the other one is up")
	on.break = true
	s.tick(0.1)
	assert_near(w.dn.clock.hour, w.dn.clock.wake_hour, 0.001, "their break began: morning")
	_free(w)


func test_a_bed_is_two_blocks_placed_and_broken_together() -> void:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	var bag := Inventory.new(reg)
	c.setup(SEED, reg, bag)
	host.add_child(c)
	bag.add("bed", 2)
	var x := 40
	var z := 40
	var foot := Vector3i(x, TerrainGenerator.height_at(SEED, x, z) + 1, z)
	# Standing to the west of the spot, looking east: the head goes east.
	var eye := Vector3(foot) + Vector3(-1.5, 1.6, 0.5)
	assert_eq(BuildingController.bed_direction(eye, foot), Vector3i(1, 0, 0))
	assert_eq(BuildingController.bed_direction(Vector3(foot) + Vector3(0.5, 1.6, 3.0), foot), Vector3i(0, 0, -1), "looking north")
	assert_true(c.host_edit(1, foot, BlockLibrary.BED, eye, bag).ok)
	assert_eq(c.block_at(foot), BlockLibrary.BED)
	assert_eq(c.block_at(foot + Vector3i(1, 0, 0)), BlockLibrary.BED_HEAD, "the head with its pillow")
	assert_eq(bag.count("bed"), 1, "one bed item for both halves")
	assert_eq(c.bed_partner(foot), foot + Vector3i(1, 0, 0))
	assert_eq(c.bed_partner(foot + Vector3i(1, 0, 0)), foot)
	# No room for the head: nothing is placed and nothing is paid.
	var blocked := foot + Vector3i(0, 0, 3)
	blocked.y = TerrainGenerator.height_at(SEED, blocked.x, blocked.z) + 1
	assert_true(c.world_edit(blocked + Vector3i(1, 0, 0), BlockLibrary.PLANKS).ok)
	var r := c.host_edit(1, blocked, BlockLibrary.BED, Vector3(blocked) + Vector3(-1.5, 1.6, 0.5), bag)
	assert_eq(r.error, "no_room")
	assert_eq(c.block_at(blocked), TerrainGenerator.AIR)
	assert_eq(bag.count("bed"), 1)
	assert_eq(reg.item_for_block(BlockLibrary.BED_HEAD), "", "the head alone is never an item")
	assert_false(c.host_edit(1, blocked, BlockLibrary.BED_HEAD, null, bag).ok, "and cannot be placed alone")
	# Breaking the head takes the whole bed and gives the bed back.
	assert_true(c.host_edit(1, foot + Vector3i(1, 0, 0), TerrainGenerator.AIR, eye, bag).ok)
	assert_eq(c.block_at(foot), TerrainGenerator.AIR)
	assert_eq(c.block_at(foot + Vector3i(1, 0, 0)), TerrainGenerator.AIR)
	assert_eq(bag.count("bed"), 2)
	# Two beds side by side, and one head to head: each half still finds its own partner.
	var a := Vector3i(60, 40, 60)
	assert_true(c.world_bed(a))
	assert_true(c.world_bed(a + Vector3i(0, 0, 1)))
	assert_true(c.world_bed(a + Vector3i(3, 0, 0), Vector3i(-1, 0, 0)))  # its head at a + (2, 0, 0)
	assert_eq(c.bed_partner(a), a + Vector3i(1, 0, 0))
	assert_eq(c.bed_partner(a + Vector3i(0, 0, 1)), a + Vector3i(1, 0, 1))
	assert_eq(c.bed_partner(a + Vector3i(2, 0, 0)), a + Vector3i(3, 0, 0))
	c.free()


func test_you_can_lie_down_from_either_half_and_lie_along_the_bed() -> void:
	var w := _world([1, 2])
	var s: SleepSync = w.s
	w.dn.clock.hour = 22.0
	var foot := Vector3i(3, 40, 3)
	_bed(w, foot, 1)
	(w.bodies[2] as Node3D).global_position = SleepSync.bed_top(foot) + Vector3(1, 0, -1)
	assert_eq(s.lie_point(foot), SleepSync.bed_top(foot) + Vector3(0.5, 0, 0), "between the two halves")
	assert_eq(s.lie_point(foot + Vector3i(1, 0, 0)), s.lie_point(foot))
	assert_eq(s.handle_sleep(1, foot + Vector3i(1, 0, 0)).error, "", "from the pillow end")
	assert_eq(s.in_bed[1], foot, "kept by its foot")
	assert_eq(s.handle_sleep(2, foot).error, "taken", "the same bed from the other end")
	assert_true(w.c.world_edit(foot + Vector3i(1, 0, 0), TerrainGenerator.AIR).ok)  # only the head goes
	s.tick()
	assert_false(s.in_bed.has(1), "half a bed is no bed")
	assert_eq(s.handle_sleep(1, foot).error, "not_a_bed")
	_free(w)


func test_everyone_in_bed_rests_a_while_and_getting_up_cancels_it() -> void:
	var w := _world([1, 2])
	var s: SleepSync = w.s
	s.rest_seconds = SleepSync.REST_SECONDS
	var clock: DayClock = w.dn.clock
	var a := Vector3i(3, 40, 3)
	var b := Vector3i(6, 40, 3)
	_bed(w, a, 1)
	_bed(w, b, 2)
	clock.hour = 23.0
	assert_false(s.handle_sleep(1, a).morning)
	assert_false(s.handle_sleep(2, b).morning, "both in bed: not at once")
	assert_eq(w.sent[-1], [2, &"sleepers", [[1, 2], 2, SleepSync.REST_SECONDS]], "everyone hears the rest has begun")
	s.tick(4.0)
	assert_near(clock.hour, 23.0, 0.001, "still resting")
	s.handle_wake(2)
	assert_eq(s.resting_left, -1.0, "someone got up: the rest is off")
	assert_eq(w.sent[-1], [2, &"sleepers", [[1], 2, 0.0]])
	assert_false(s.handle_sleep(2, b).morning)
	assert_near(s.resting_left, SleepSync.REST_SECONDS, 0.001, "back in bed: a fresh rest")
	for i in 9:
		s.tick(1.0)
	assert_near(clock.hour, 23.0, 0.001, "9 seconds: still night")
	s.tick(1.5)
	assert_near(clock.hour, clock.wake_hour, 0.001, "then the morning")
	assert_eq(w.heard.mornings, 1)
	assert_true(s.in_bed.is_empty())
	_free(w)


func test_lying_down_faces_the_foot_with_the_view_on_the_pillow() -> void:
	var w := _world([1])
	var s: SleepSync = w.s
	var foot := Vector3i(3, 40, 3)
	_bed(w, foot, 1)  # head one step along +x
	assert_eq(s.toward_feet(foot), Vector3(-1, 0, 0), "from the pillow to the foot")
	assert_eq(s.toward_feet(foot + Vector3i(1, 0, 0)), Vector3(-1, 0, 0), "either half")
	assert_eq(s.toward_feet(Vector3i(50, 40, 50)), Vector3.ZERO, "no bed")
	var p: PlayerController = load("res://scenes/player/player.tscn").instantiate()
	p.set_physics_process(false)
	host.add_child(p)
	p.lie_down(s.lie_point(foot), s.toward_feet(foot))
	assert_true(p.sleeping)
	assert_near(p.rotation.y, PI / 2, 0.001, "facing -x, the foot of the bed")
	assert_true(Vector3(-1, 0, 0).distance_to(-p.global_basis.z) < 0.001, "looking along the bed to its foot")
	assert_near((p.get_node("Body") as Node3D).rotation.x, PI / 2, 0.001, "the body lies down (others see it)")
	assert_true(PlayerController.PILLOW_VIEW.z > 0.0, "the view sits behind, over the pillow")
	p.stand_up()
	assert_false(p.sleeping)
	assert_eq((p.get_node("Body") as Node3D).rotation, Vector3.ZERO, "standing again")
	assert_eq(p.head.position.z, 0.0)
	p.free()
	var cfg: SceneReplicationConfig = load("res://scenes/player/player.tscn").instantiate().get_node("Sync").replication_config
	assert_true(cfg.has_property(NodePath(".:sleeping")), "lying down is shown to everyone")
	_free(w)


func test_right_click_on_a_bed_lies_down_like_e() -> void:
	var b := BlockInteractor.new()
	assert_true(b.has_signal("bed_used"))
	b.free()
	var prompt_script := load("res://scripts/ui/interact_prompt.gd")
	assert_true(prompt_script.new().has_method("use_bed"), "the same action as E")
