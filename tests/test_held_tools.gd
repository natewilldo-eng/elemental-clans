extends "res://tests/base_test.gd"
## S6-18: tools in the hand (HeldTool, HandView), for the player and for everyone else.


func test_every_tool_has_a_shape_and_the_rest_a_picture() -> void:
	var reg := ItemRegistry.load_file()
	var t := HeldTool.new()
	for id: String in reg.item_ids():
		t.show_word(id)
		assert_eq(t.item, id)
		assert_eq(t.get_child_count(), 1, id)
		if reg.dig_kind(id) == "can":  # (hangs from the hand)
			assert_true((t.get_child(0) as MeshInstance3D).mesh.get_aabb().position.y < -0.3)
		elif reg.dig_kind(id) != "":
			var m := (t.get_child(0) as MeshInstance3D).mesh
			assert_true(m.get_aabb().size.y > 0.6, "%s is as long as a tool" % id)
			assert_true(m.get_aabb().position.y < 0.0 and m.get_aabb().end.y > 0.5, "%s is held near its end" % id)
	t.free()


func test_words_from_others_are_checked() -> void:
	var t := HeldTool.new()
	for bad: String in ["", "*", "nonsense", "stone_axe**", "../x"]:
		t.show_word(bad)
		assert_eq(t.item, "", bad)
		assert_eq(t.get_child_count(), 0)
	t.show_word(HeldTool.word("stone_axe", true))
	assert_eq(t.item, "stone_axe")
	assert_true((t.get_child(0) as MeshInstance3D).material_overlay != null, "an enchanted tool shines")
	t.show_word(HeldTool.word("stone_axe", false))
	assert_true((t.get_child(0) as MeshInstance3D).material_overlay == null)
	t.free()


func test_a_swing_lands_at_its_end() -> void:
	assert_near(HeldTool.swing(0.0), -1.0, 0.001)
	assert_near(HeldTool.swing(0.55), 1.0, 0.001)
	assert_near(HeldTool.swing(1.0), -1.0, 0.001)
	assert_eq(BlockInteractor.swings_for(0.3), 1)
	assert_eq(BlockInteractor.swings_for(2.4), 7, "whole swings, so that the last breaks the block")


func test_others_see_it_in_the_hand() -> void:
	var f := PersonFigure.new()
	host.add_child(f)
	f.build(PlayerLook.colors(PlayerLook.for_id("1")))
	for i in 60:
		f._process(0.02)
	var hanging: float = f._arms[1].rotation.x
	f.hold("stone_pickaxe")
	assert_eq(f._held.item, "stone_pickaxe")
	for i in 60:
		f._process(0.02)
	assert_true(f._arms[1].rotation.x > hanging + 0.3, "held out in front")
	f.build(PlayerLook.colors(PlayerLook.for_id("2")))
	assert_eq(f._held.item, "stone_pickaxe", "still there in other clothes")
	f.swinging = true
	var low := INF
	var high := -INF
	for i in 60:
		f._process(0.02)
		low = minf(low, f._arms[1].rotation.x)
		high = maxf(high, f._arms[1].rotation.x)
	assert_true(high - low > 0.8, "it swings")
	f.hold("")
	assert_eq(f._held.item, "")
	f.free()


func test_it_is_sent_to_everyone() -> void:
	var p: PlayerController = load("res://scenes/player/player.tscn").instantiate()
	var config: SceneReplicationConfig = (p.get_node("Sync") as MultiplayerSynchronizer).replication_config
	for what: String in [".:held", ".:digging"]:
		assert_true(config.has_property(NodePath(what)), what)
		assert_eq(config.property_get_replication_mode(NodePath(what)), SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE, "only when it changes")
	p.free()


func test_chips_fly_where_the_block_is_hit() -> void:
	# (Particles start the moment they are added: a burst placed only afterwards flew at the middle of the world.)
	var at := Vector3(300, 40, -200)
	var added := []
	var seen := func(n: Node) -> void: added.append((n as Node3D).position)
	host.child_entered_tree.connect(seen)
	var p := BlockEffects.burst(host, at, Color.WHITE, 12, 2.0, 0.05)
	host.child_entered_tree.disconnect(seen)
	assert_eq(added, [at])
	assert_eq(p.global_position, at)
	p.free()
