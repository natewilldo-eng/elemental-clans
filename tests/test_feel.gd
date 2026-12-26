extends "res://tests/base_test.gd"

## S2-1: sprint, soft landings (never damage), and break/place effects that every peer plays for
## live edits only.
const SEED := 12345
const PC := preload("res://scripts/player/player_controller.gd")


func _controller(items: Dictionary = {}) -> BuildingController:
	var registry := ItemRegistry.load_file()
	var inv := Inventory.new(registry)
	for item in items:
		inv.add(item, items[item])
	var c := BuildingController.new()
	c.setup(SEED, registry, inv)
	return c


func _surface(x: int, z: int) -> Vector3i:
	return Vector3i(x, TerrainGenerator.height_at(SEED, x, z), z)


func _record(c: BuildingController) -> Array:
	var seen: Array = []
	c.block_changed.connect(func(pos: Vector3i, old_id: int, new_id: int) -> void:
		seen.append([pos, old_id, new_id]))
	return seen


func _count(node: Node, type: String) -> int:
	var n := 0
	for child in node.get_children():
		if child.is_class(type):
			n += 1
	return n


# --- Movement ----------------------------------------------------------------------------------

func test_sprint_is_faster_and_stagger_slows_down() -> void:
	assert_true(PC.move_speed(true, false) > PC.move_speed(false, false))
	assert_true(PC.move_speed(false, true) < PC.move_speed(false, false))
	assert_true(PC.move_speed(true, true) < PC.move_speed(false, false), "a stagger slows even a sprint")


func test_only_big_falls_cause_a_soft_landing() -> void:
	assert_eq(PC.landing_strength(6.5), 0.0, "landing from a jump is ordinary")
	assert_eq(PC.landing_strength(PC.SOFT_LANDING_SPEED - 0.1), 0.0)
	var small: float = PC.landing_strength(PC.SOFT_LANDING_SPEED)
	var big: float = PC.landing_strength(PC.HARD_LANDING_SPEED)
	assert_true(small > 0.0 and small < big)
	assert_eq(big, 1.0)
	assert_eq(PC.landing_strength(200.0), 1.0, "even an enormous fall is just the strongest soft landing")


func test_soft_landing_staggers_with_dust_and_never_damages() -> void:
	var p: CharacterBody3D = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	host.add_child(p)
	assert_eq(p.on_landed(5.0), 0.0)
	assert_eq(p.stagger, 0.0)
	assert_eq(_count(p, "CPUParticles3D"), 0, "no dust for an ordinary landing")

	var strength: float = p.on_landed(30.0)
	assert_eq(strength, 1.0)
	assert_true(p.stagger > 0.0 and p.stagger < 1.0, "a short stagger, not a long stun")
	assert_eq(_count(p, "CPUParticles3D"), 1, "a puff of dust")
	assert_eq(_count(p, "AudioStreamPlayer3D"), 1, "and a thud")
	assert_false("health" in p, "players have no health to lose")
	p.free()


func test_respawn_is_not_a_landing() -> void:
	var p: CharacterBody3D = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	host.add_child(p)
	p.stagger = 0.5
	p.respawn()
	assert_eq(p.stagger, 0.0)
	p.free()


# --- Block change events ---------------------------------------------------------------------

func test_block_changed_reports_the_old_and_new_block() -> void:
	var c := _controller({"planks": 1})
	var seen := _record(c)
	var top := _surface(2, 2)
	assert_true(c.request_edit(top, TerrainGenerator.AIR).ok)
	assert_true(c.request_edit(top, BlockLibrary.PLANKS).ok)
	assert_eq(seen, [[top, TerrainGenerator.GRASS, TerrainGenerator.AIR], [top, TerrainGenerator.AIR, BlockLibrary.PLANKS]])
	c.free()


func test_clients_get_the_old_block_too() -> void:
	var host_c := _controller()
	var top := _surface(5, -3)
	var d: Dictionary = host_c.request_edit(top, TerrainGenerator.AIR).delta
	var client := _controller()
	var seen := _record(client)
	assert_true(client.receive_delta(d).ok)
	assert_eq(seen, [[top, TerrainGenerator.GRASS, TerrainGenerator.AIR]])
	client.receive_delta(d)
	assert_eq(seen.size(), 1, "a duplicate delta plays nothing")
	host_c.free()
	client.free()


func test_loading_a_world_plays_no_effects() -> void:
	var source := _controller()
	for i in range(20):
		source.request_edit(_surface(i, 0), TerrainGenerator.AIR)
	var c := _controller()
	var seen := _record(c)
	var copy := WorldEditLog.from_dict(source.edit_log.to_dict()).log as WorldEditLog
	c.load_log(copy)
	assert_eq(seen.size(), 0)
	source.free()
	c.free()


# --- Effects ---------------------------------------------------------------------------------

func test_effects_play_near_and_skip_far() -> void:
	var fx := BlockEffects.new()
	var ear := Node3D.new()
	host.add_child(ear)
	host.add_child(fx)
	fx.listener = ear
	assert_true(fx.play(Vector3i(3, 0, 0), TerrainGenerator.STONE, TerrainGenerator.AIR))
	assert_eq(_count(fx, "CPUParticles3D"), 1)
	assert_eq(_count(fx, "AudioStreamPlayer3D"), 1)
	assert_false(fx.play(Vector3i(500, 0, 0), TerrainGenerator.AIR, BlockLibrary.PLANKS), "too far away to see or hear")
	fx.free()
	ear.free()


func test_a_burst_of_edits_is_capped_per_frame() -> void:
	var fx := BlockEffects.new()
	var ear := Node3D.new()
	host.add_child(ear)
	host.add_child(fx)
	fx.listener = ear
	var played := 0
	for i in range(50):
		if fx.play(Vector3i(i % 5, 0, 0), TerrainGenerator.DIRT, TerrainGenerator.AIR):
			played += 1
	assert_eq(played, BlockEffects.MAX_PER_FRAME)
	fx.free()
	ear.free()


func test_sounds_are_made_in_code_and_differ_by_material() -> void:
	var stone := BlockSfx.stream("break", TerrainGenerator.STONE)
	var glass := BlockSfx.stream("break", BlockLibrary.GLASS)
	assert_true(stone.data.size() > 1000)
	assert_true(BlockSfx.stream("place", BlockLibrary.PLANKS).data.size() > 1000)
	assert_true(BlockSfx.stream("land").data.size() > 1000)
	assert_true(stone.data != glass.data)
	assert_eq(BlockSfx.stream("break", TerrainGenerator.STONE), stone, "generated once, then cached")
	assert_eq(BlockSfx.stream("break", TerrainGenerator.GRASS).data, BlockSfx.stream("break", TerrainGenerator.DIRT).data, "grass and dirt share the soft-earth sound")
	# S11-3: what sounds alike, no two the same, and nothing that clips, clicks or shrieks.
	for pair: Array in [[TerrainGenerator.STONE, "stone"], [BlockLibrary.PLANKS, "wood"], [BlockLibrary.GLASS, "glass"], [TerrainGenerator.SNOW, "snow"],
			[TerrainGenerator.SAND, "sand"], [TerrainGenerator.LEAVES, "leaf"], [TerrainGenerator.DIRT, "earth"], [BlockLibrary.BED_HEAD, "wood"], [BlockLibrary.TOP_PLANK_SLAB, "wood"]]:
		assert_eq(BlockSfx.material_of(pair[0]), pair[1])
	for block: int in [TerrainGenerator.STONE, BlockLibrary.PLANKS, BlockLibrary.GLASS, TerrainGenerator.SNOW, TerrainGenerator.SAND, TerrainGenerator.LEAVES, TerrainGenerator.DIRT]:
		for kind: String in ["break", "place"]:
			assert_true(BlockSfx.stream(kind, block, 0).data != BlockSfx.stream(kind, block, 1).data, "not the same again")
			var before := BlockSfx.pick(kind, block)
			assert_true(BlockSfx.pick(kind, block) != before, "never twice running")
			var d := BlockSfx.stream(kind, block, 2).data
			assert_true(absi(d.decode_s16(0)) < 400 and absi(d.decode_s16(d.size() - 2)) < 400, "no click")
			var most := 0
			for i in range(0, d.size(), 2):
				most = maxi(most, absi(d.decode_s16(i)))
			assert_true(most > 3000 and most < 20000, "%s of %d: %d" % [kind, block, most])


func test_double_tapping_w_sprints_until_it_is_let_go() -> void:
	var p := PC.new()
	p.forward_pressed(10000)
	assert_false(p.tap_sprint, "one press walks")
	p.forward_pressed(10000 + PC.DOUBLE_TAP_MSEC - 50)
	assert_true(p.tap_sprint, "a quick second tap sprints")
	p.forward_released()
	assert_false(p.tap_sprint, "letting go of W ends it")
	p.forward_pressed(20000)
	p.forward_pressed(20000 + PC.DOUBLE_TAP_MSEC + 100)
	assert_false(p.tap_sprint, "a slow second tap does not")
	p.forward_pressed(20000 + PC.DOUBLE_TAP_MSEC + 300)
	assert_true(p.tap_sprint, "but a quick third one does")
	assert_eq(PC.move_speed(true, false), PC.SPRINT_SPEED, "the same sprint as the sprint key")
	p.free()


func test_a_jump_clears_one_block_but_not_two() -> void:
	var g: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	var top := PC.JUMP_VELOCITY * PC.JUMP_VELOCITY / (2.0 * g)
	assert_true(top > 1.3, "over one block with room to spare (%.2f m)" % top)
	assert_true(top < 1.9, "never over a wall of two (%.2f m)" % top)


func test_comfort_view_keeps_the_camera_still_and_the_field_of_view_is_yours() -> void:
	var saved_path := GameSettings.path
	GameSettings.path = "user://test_comfort_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	assert_false(GameSettings.get_bool(GameSettings.COMFORT_VIEW), "off by default")
	assert_eq(GameSettings.get_float(GameSettings.FIELD_OF_VIEW, GameSettings.FOV_MIN, GameSettings.FOV_MAX), PC.CAMERA_FOV)
	# The sprint zoom.
	assert_eq(PC.target_fov(80.0, true, false, false), 80.0 + PC.SPRINT_FOV_EXTRA, "normally sprinting widens the view")
	assert_eq(PC.target_fov(80.0, true, false, true), 80.0, "comfort view: no zoom")
	assert_eq(PC.target_fov(95.0, false, false, false), 95.0, "the chosen field of view")
	# The settings reach the camera.
	GameSettings.set_value(GameSettings.COMFORT_VIEW, true)
	GameSettings.set_value(GameSettings.FIELD_OF_VIEW, 300.0)
	var p: PlayerController = load("res://scenes/player/player.tscn").instantiate()
	p.set_physics_process(false)
	host.add_child(p)
	p.apply_view_settings()
	assert_true(p.comfort)
	assert_eq(p.base_fov, GameSettings.FOV_MAX, "kept within limits")
	assert_eq((p.get_node("Head/Camera3D") as Camera3D).fov, GameSettings.FOV_MAX)
	# A big landing: the dust and thud, but no dip and no stagger.
	p.on_landed(PC.HARD_LANDING_SPEED)
	assert_eq(p.stagger, 0.0, "no stagger")
	assert_eq(p._dip, 0.0, "no dip")
	# Lying down: straight to the pillow view, no drifting.
	p.lie_down(Vector3(0, 30, 0), Vector3(0, 0, -1))
	p.set_physics_process(true)
	p.waiting_for_ground = false
	p._physics_process(0.016)
	assert_eq(p.head.position, PC.PILLOW_VIEW, "comfort view: a clean cut")
	p.free()
	# Off again: the landing dips as before.
	GameSettings.set_value(GameSettings.COMFORT_VIEW, false)
	var q: PlayerController = load("res://scenes/player/player.tscn").instantiate()
	q.set_physics_process(false)
	host.add_child(q)
	q.apply_view_settings()
	q.on_landed(PC.HARD_LANDING_SPEED)
	assert_true(q._dip > 0.0 and q.stagger > 0.0)
	q.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	GameSettings.path = saved_path


func test_a_fading_tree_makes_no_noise() -> void:
	var c := BuildingController.new()
	c.setup(12345, ItemRegistry.load_file(), Inventory.new(ItemRegistry.load_file()))
	var fx := BlockEffects.new()
	var ear := Node3D.new()
	host.add_child(ear)
	host.add_child(fx)
	fx.attach(c)
	var at := Vector3i(3, 60, 3)
	fx.listener = ear
	ear.global_position = Vector3(at)
	assert_true(c.world_edit(at, TerrainGenerator.LEAVES).ok)
	assert_eq(_count(fx, "AudioStreamPlayer3D"), 1, "a tree that grows is heard")
	var puffs := _count(fx, "CPUParticles3D")
	assert_true(c.world_edit(at, TerrainGenerator.AIR).ok)
	assert_eq(_count(fx, "AudioStreamPlayer3D"), 1, "one that fades is not")
	assert_eq(_count(fx, "CPUParticles3D"), puffs + 1, "but there is a puff")
	assert_true(c.world_edit(at, TerrainGenerator.LEAVES).ok)
	var delta := {"seq": c.edit_log.seq + 1, "x": at.x, "y": at.y, "z": at.z, "id": TerrainGenerator.AIR, "by": 7}
	assert_true(c.receive_delta(delta).ok)
	assert_eq(_count(fx, "AudioStreamPlayer3D"), 3, "a player breaking leaves is")
	fx.free()
	ear.free()
	c.free()
