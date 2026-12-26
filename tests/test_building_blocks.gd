extends "res://tests/base_test.gd"
## S4-2: stairs, slabs, ladders, torches, fences, gates and doors: their ids and shapes, placing them
## facing the right way, breaking them back into one item, doors and gates opening for everyone, and
## climbing ladders and stairs.

const SEED := 12345
const PC := preload("res://scripts/player/player_controller.gd")
const NEW_ITEMS := ["plank_slab", "stone_slab", "plank_stairs", "stone_stairs", "ladder", "torch", "fence",
	"gate", "door"]

var _made: Array[Node] = []


func _controller(items: Dictionary = {}) -> BuildingController:
	var reg := ItemRegistry.load_file()
	var inv := Inventory.new(reg)
	for item in items:
		inv.add(item, items[item])
	var c := BuildingController.new()
	c.setup(SEED, reg, inv)
	return c


## The air cell just above the ground at (x, z).
func _above(x: int, z: int) -> Vector3i:
	return Vector3i(x, TerrainGenerator.height_at(SEED, x, z) + 1, z)


## An eye position looking at `cell` along `dir` from two blocks back.
func _eye(cell: Vector3i, dir: Vector3i) -> Vector3:
	return Vector3(cell) + Vector3(0.5, 1.2, 0.5) - Vector3(dir) * 2.0


func test_every_new_block_has_an_id_a_shape_and_a_model() -> void:
	var ids := BlockLibrary.block_ids()
	for id in range(BlockLibrary.PLANK_SLAB, BlockLibrary.DOOR_MIRRORED_OPEN_TOP + 4):
		assert_true(ids.has(id), "block %d can be placed" % id)
		var parts := BlockLibrary.boxes(id)
		assert_false(parts.is_empty(), "block %d has a shape" % id)
		for box in parts:
			assert_true(box.position.x >= 0.0 and box.position.y >= 0.0 and box.position.z >= 0.0
				and box.end.x <= 1.0 and box.end.y <= 1.0 and box.end.z <= 1.0, "block %d stays in its cell" % id)
	var library := BlockLibrary.build()
	assert_eq(library.get_models().size(), BlockLibrary.LAST_ID + 1, "one model per id, in order")


func test_runs_break_back_into_one_item_and_open_and_shut() -> void:
	for i in 4:
		assert_eq(BlockLibrary.item_block(BlockLibrary.PLANK_STAIRS + i), BlockLibrary.PLANK_STAIRS)
		assert_eq(BlockLibrary.item_block(BlockLibrary.DOOR + i), BlockLibrary.DOOR)
		assert_eq(BlockLibrary.item_block(BlockLibrary.DOOR_OPEN + i), BlockLibrary.DOOR, "an open door is a door")
		assert_eq(BlockLibrary.item_block(BlockLibrary.DOOR_TOP + i), -1, "the upper half gives nothing")
		assert_eq(BlockLibrary.toggled(BlockLibrary.toggled(BlockLibrary.DOOR + i)), BlockLibrary.DOOR + i)
		assert_true(BlockLibrary.is_open(BlockLibrary.toggled(BlockLibrary.DOOR + i)))
	assert_eq(BlockLibrary.item_block(BlockLibrary.GATE_OPEN + 1), BlockLibrary.GATE)
	assert_eq(BlockLibrary.toggled(BlockLibrary.GATE_OPEN + 1), BlockLibrary.GATE + 1, "one left open in an older world shuts")
	for i in 8:
		assert_eq([BlockLibrary.toggled(BlockLibrary.GATE_SWUNG + i), BlockLibrary.item_block(BlockLibrary.GATE_SWUNG + i)], [BlockLibrary.GATE + (0 if i < 4 else 1), BlockLibrary.GATE])
	assert_eq(BlockLibrary.toggled(BlockLibrary.PLANKS), -1, "planks do not open")
	assert_eq(BlockLibrary.item_block(BlockLibrary.PLANKS), BlockLibrary.PLANKS)


func test_placed_blocks_face_the_way_the_player_looks() -> void:
	var north := Vector3i(0, 0, -1)
	var east := Vector3i(1, 0, 0)
	assert_eq(BlockLibrary.placed(BlockLibrary.PLANK_STAIRS, north), BlockLibrary.PLANK_STAIRS + 3)
	assert_eq(BlockLibrary.placed(BlockLibrary.DOOR, east), BlockLibrary.DOOR)
	assert_eq(BlockLibrary.placed(BlockLibrary.FENCE, north), BlockLibrary.FENCE, "looking along z: rails along x")
	assert_eq(BlockLibrary.placed(BlockLibrary.FENCE, east), BlockLibrary.FENCE + 1)
	assert_eq(BlockLibrary.placed(BlockLibrary.TORCH, east), BlockLibrary.TORCH, "a torch faces no way")
	# Stairs rise away from the player: the high half is on the far side.
	var high: AABB = BlockLibrary.boxes(BlockLibrary.PLANK_STAIRS + 3)[1]
	assert_eq(high.position, Vector3(0, 0.5, 0), "facing -z: the high half is at the low z side")
	# An open door stands on its hinge side.
	var shut: AABB = BlockLibrary.boxes(BlockLibrary.DOOR)[0]
	var open: AABB = BlockLibrary.boxes(BlockLibrary.DOOR_OPEN)[0]
	assert_true(shut.size.x < 0.5 and open.size.z < 0.5, "the panel turns a quarter")


func test_every_item_has_a_recipe_and_a_picture() -> void:
	var reg := ItemRegistry.load_file()
	var crafter := Crafter.load_file(reg)
	assert_eq(crafter.validate(), [] as Array[String], "recipes are valid")
	var makes := {}
	for id in crafter.recipe_ids():
		for out in crafter.recipes[id].outputs:
			makes[out] = true
	for item in NEW_ITEMS + ["charcoal"]:
		assert_true(reg.has_item(item), item)
		assert_true(makes.has(item), "%s can be crafted" % item)
		var img := ItemIcons.image_for(item, reg)
		assert_true(img != null, "%s has a picture" % item)
	for item in NEW_ITEMS:
		assert_eq(BlockLibrary.item_block(reg.block_id(item)), reg.block_id(item), "%s places the first of its run" % item)
	var inv := Inventory.new(reg)
	inv.add("log", 1)
	inv.add("stick", 1)
	assert_eq(crafter.can_craft(inv, "charcoal", ["workbench"]), "missing_station", "charcoal needs a kiln (S4-5)")
	assert_true(crafter.craft(inv, "charcoal", ["kiln"]).ok)
	assert_true(crafter.craft(inv, "torch", []).ok, "torches by hand")
	assert_eq(inv.count("torch"), 4)


func test_stairs_and_fences_are_placed_turned_and_break_into_their_item() -> void:
	var c := _controller({"plank_stairs": 1, "fence": 1})
	var cell := _above(4, 4)
	var north := Vector3i(0, 0, -1)
	var r := c.host_edit(1, cell, BlockLibrary.PLANK_STAIRS, _eye(cell, north), c.inventory)
	assert_true(r.ok, str(r))
	assert_eq(c.block_at(cell), BlockLibrary.PLANK_STAIRS + 3, "rising away from the player")
	assert_eq(c.inventory.count("plank_stairs"), 0)
	var fence_cell := cell + Vector3i(2, 0, 0)
	assert_true(c.host_edit(1, fence_cell, BlockLibrary.FENCE, _eye(fence_cell, Vector3i(1, 0, 0)), c.inventory).ok)
	assert_eq(c.block_at(fence_cell), BlockLibrary.FENCE + 1, "looking along x: rails along z")
	assert_true(c.host_edit(1, cell, TerrainGenerator.AIR, null, c.inventory).ok)
	assert_eq(c.inventory.count("plank_stairs"), 1, "back as one stair")
	# A turned id sent straight from a client is refused: only the item's own block can be placed.
	assert_eq(c.host_edit(1, cell, BlockLibrary.PLANK_STAIRS + 2, null, c.inventory).error, "no_item")
	c.free()


func test_a_door_is_two_blocks_and_breaks_back_into_one_door() -> void:
	var c := _controller({"door": 2})
	var cell := _above(6, 2)
	var east := Vector3i(1, 0, 0)
	var r := c.host_edit(1, cell, BlockLibrary.DOOR, _eye(cell, east), c.inventory)
	assert_true(r.ok, str(r))
	assert_eq(c.block_at(cell), BlockLibrary.DOOR)
	assert_eq(c.block_at(cell + Vector3i.UP), BlockLibrary.DOOR_TOP)
	assert_eq(c.inventory.count("door"), 1)
	# Break the upper half: both go, and one door comes back.
	assert_true(c.host_edit(1, cell + Vector3i.UP, TerrainGenerator.AIR, null, c.inventory).ok)
	assert_eq(c.block_at(cell), TerrainGenerator.AIR)
	assert_eq(c.inventory.count("door"), 2)
	# No room above: refused, nothing spent.
	c.world_edit(cell + Vector3i.UP, BlockLibrary.PLANKS)
	assert_eq(c.host_edit(1, cell, BlockLibrary.DOOR, _eye(cell, east), c.inventory).error, "no_room")
	assert_eq(c.inventory.count("door"), 2)
	c.free()


func test_doors_and_gates_open_and_shut_both_halves() -> void:
	var c := _controller({"door": 1, "gate": 1})
	var cell := _above(8, 8)
	var north := Vector3i(0, 0, -1)
	assert_true(c.host_edit(1, cell, BlockLibrary.DOOR, _eye(cell, north), c.inventory).ok)
	var deltas: Array = []
	c.edit_applied.connect(func(d: Dictionary) -> void: deltas.append(d))
	var r := c.host_toggle(1, cell + Vector3i.UP, _eye(cell, north))
	assert_true(r.ok, str(r))
	assert_eq(c.block_at(cell), BlockLibrary.DOOR_OPEN + 3, "the lower half opened")
	assert_eq(c.block_at(cell + Vector3i.UP), BlockLibrary.DOOR_OPEN_TOP + 3, "and the upper half with it")
	assert_eq(deltas.size(), 2, "both halves go to everyone")
	assert_true(c.host_toggle(1, cell, null).ok)
	assert_eq(c.block_at(cell), BlockLibrary.DOOR + 3, "shut again")
	assert_eq(c.inventory.count("door"), 0, "opening costs nothing and gives nothing")
	var gate := cell + Vector3i(3, 0, 0)
	assert_true(c.host_edit(1, gate, BlockLibrary.GATE, _eye(gate, north), c.inventory).ok)
	assert_true(c.host_toggle(1, gate, null).ok)
	assert_true(BlockLibrary.is_gate(c.block_at(gate)) and BlockLibrary.is_open(c.block_at(gate)))
	var opened := c.block_at(gate)
	assert_eq(c.host_toggle(1, gate + Vector3i(0, 5, 0), null).error, "not_a_door")
	assert_eq(c.host_toggle(1, gate, Vector3(gate) + Vector3(40, 0, 0)).error, "out_of_reach")
	# A client only asks.
	var sent: Array = []
	c.send_toggle = func(at: Vector3i) -> void: sent.append(at)
	assert_true(c.request_toggle(gate).get("pending", false))
	assert_eq(sent, [gate])
	assert_eq(c.block_at(gate), opened, "unchanged until the host answers")
	c.free()


func test_gates_swing_away_from_you_on_the_end_that_holds_them() -> void:
	var c := _controller({})
	var cell := Vector3i(40, TerrainGenerator.height_at(SEED, 40, 40) + 12, 40)  # in the air: nothing near
	for axis in 2:
		var along := Vector3i(1, 0, 0) if axis == 0 else Vector3i(0, 0, 1)
		var over := Vector3i(0, 0, 1) if axis == 0 else Vector3i(1, 0, 0)
		for side: int in [-1, 1]:
			for from: int in [-1, 1]:
				var eye := Vector3(cell) + Vector3(0.5, 1.2, 0.5) + Vector3(over) * from * 2.0
				for d in BlockLibrary.DIRS:
					c.world_edit(cell + d, TerrainGenerator.AIR)
				c.world_edit(cell, BlockLibrary.GATE + axis)
				c.world_edit(cell + along * side, BlockLibrary.STONE_BRICKS)
				c.world_edit(cell - along * side, BlockLibrary.FENCE + axis)
				assert_true(c.host_toggle(1, cell, eye).ok)
				var way := BlockLibrary.way_of(c.block_at(cell))
				assert_eq(BlockLibrary.gate_swing_dir(way), over * -from, "away from whoever opens it")
				for box in BlockLibrary.swung_gate(way):
					assert_true((box.get_center() - Vector3(0.5, 0.5, 0.5)).dot(Vector3(along)) * side > 0.4, "it hangs on the wall, not the fence")
				for box in BlockLibrary.boxes(c.block_at(cell)):
					assert_true(AABB(Vector3.ZERO, Vector3.ONE).grow(0.001).encloses(box) and box.has_volume())
				assert_true(c.host_toggle(1, cell, eye).ok)
				assert_eq(c.block_at(cell), BlockLibrary.GATE + axis, "shut again")
				# A pair of gates opens from the middle, and one that cannot swing away comes towards you.
				c.world_edit(cell + along * side, BlockLibrary.GATE + axis)
				c.world_edit(cell - over * from, BlockLibrary.STONE_BRICKS)
				assert_true(c.host_toggle(1, cell, eye).ok)
				way = BlockLibrary.way_of(c.block_at(cell))
				assert_eq(BlockLibrary.gate_swing_dir(way), over * from)
				assert_true((BlockLibrary.swung_gate(way)[0].get_center() - Vector3(0.5, 0.5, 0.5)).dot(Vector3(along)) * side < -0.4, "on the fence, not the other gate")
				c.world_edit(cell - over * from, TerrainGenerator.AIR)
	c.free()


func test_double_doors_open_outward_and_a_lone_door_hinges_by_its_wall() -> void:
	var c := _controller({"door": 6})
	var north := Vector3i(0, 0, -1)
	var h := BlockLibrary.hinge_side(north)  # the usual hinge side for a door placed looking north
	var a := Vector3i(40, 120, 40)  # up in the open air: no ground or walls about
	assert_true(c.host_edit(1, a, BlockLibrary.DOOR, _eye(a, north), c.inventory).ok)
	assert_eq(BlockLibrary.door_hinge(c.block_at(a)), h, "a lone door with nothing beside it: the usual side")
	# A second door on its hinge side: the pair must hinge on their outer sides.
	var b := a + h
	assert_true(c.host_edit(1, b, BlockLibrary.DOOR, _eye(b, north), c.inventory).ok)
	assert_eq(BlockLibrary.door_hinge(c.block_at(b)), h, "the new door hinges away from the first")
	assert_eq(BlockLibrary.door_hinge(c.block_at(a)), -h, "and the first now hinges away from it")
	assert_eq(BlockLibrary.door_hinge(c.block_at(a + Vector3i.UP)), -h, "both halves of it")
	assert_true(BlockLibrary.is_mirrored_door(c.block_at(a)))
	# Opened, each swings onto its outer side, so the middle is clear.
	assert_true(c.host_toggle(1, a, null).ok)
	assert_true(c.host_toggle(1, b, null).ok)
	assert_eq(c.block_at(a), BlockLibrary.mirrored(BlockLibrary.DOOR_OPEN + 3))
	assert_eq(c.block_at(b + Vector3i.UP), BlockLibrary.DOOR_OPEN_TOP + 3)
	var box_a: AABB = BlockLibrary.boxes(c.block_at(a))[0]
	var box_b: AABB = BlockLibrary.boxes(c.block_at(b))[0]
	assert_true(box_a.size.z == 1.0 and box_b.size.z == 1.0, "open: along the way through")
	assert_true((box_a.position.x == 0.0) != (box_b.position.x == 0.0), "on opposite outer edges")
	# The other way round: the second door goes on the far side of the first.
	var d := Vector3i(60, 120, 40)
	assert_true(c.host_edit(1, d, BlockLibrary.DOOR, _eye(d, north), c.inventory).ok)
	assert_true(c.host_edit(1, d - h, BlockLibrary.DOOR, _eye(d - h, north), c.inventory).ok)
	assert_eq(BlockLibrary.door_hinge(c.block_at(d)), h, "the first keeps its outer side")
	assert_eq(BlockLibrary.door_hinge(c.block_at(d - h)), -h, "the second takes its own outer side")
	# A lone door beside a wall on the far side hinges on the wall.
	var w := Vector3i(80, 120, 40)
	c.world_edit(w - h, BlockLibrary.PLANKS)
	assert_true(c.host_edit(1, w, BlockLibrary.DOOR, _eye(w, north), c.inventory).ok)
	assert_eq(BlockLibrary.door_hinge(c.block_at(w)), -h, "hinged on the wall side")
	# Mirrored doors still break back into one door.
	var before := c.inventory.count("door")
	assert_true(c.host_edit(1, w + Vector3i.UP, TerrainGenerator.AIR, null, c.inventory).ok)
	assert_eq(c.block_at(w), TerrainGenerator.AIR)
	assert_eq(c.inventory.count("door"), before + 1)
	for i in 16:
		assert_eq(BlockLibrary.mirrored(BlockLibrary.mirrored(BlockLibrary.DOOR + i)), BlockLibrary.DOOR + i)
	assert_eq(BlockLibrary.mirrored(BlockLibrary.PLANKS), BlockLibrary.PLANKS)
	c.free()


func test_a_guest_opens_a_door_through_the_host() -> void:
	var c := _controller({"door": 1})
	host.add_child(c)
	var cell := _above(10, 3)
	assert_true(c.host_edit(1, cell, BlockLibrary.DOOR, _eye(cell, Vector3i(1, 0, 0)), c.inventory).ok)
	var body := Node3D.new()
	host.add_child(body)
	body.global_position = Vector3(cell) + Vector3(-1.5, 0, 0.5)
	var s := EditSync.new()
	s.player_for = func(id: int) -> Node3D: return body if id == 2 else null
	host.add_child(s)
	s.building = c
	var mm := host.get_node("/root/MultiplayerManager")
	mm.players[2] = {"name": "Guest"}
	assert_eq(s.handle_toggle(99, cell.x, cell.y, cell.z).error, "not_joined")
	assert_eq(s.handle_toggle(2, "x", cell.y, cell.z).error, "malformed")
	assert_true(s.handle_toggle(2, cell.x, cell.y, cell.z).ok)
	assert_eq(c.block_at(cell), BlockLibrary.DOOR_OPEN)
	body.global_position += Vector3(40, 0, 0)
	assert_eq(s.handle_toggle(2, cell.x, cell.y, cell.z).error, "out_of_reach", "the host checks reach")
	mm.players.erase(2)
	s.free()
	body.free()
	c.free()


func test_torches_need_ground_and_ladders_need_a_wall() -> void:
	var c := _controller({"torch": 2, "ladder": 2})
	var cell := _above(12, 12)
	var east := Vector3i(1, 0, 0)
	assert_eq(c.host_edit(1, cell + Vector3i(0, 3, 0), BlockLibrary.TORCH, null, c.inventory).error, "needs_ground")
	assert_true(c.host_edit(1, cell, BlockLibrary.TORCH, null, c.inventory).ok)
	# The ground under it goes: the torch drops back into the pack.
	assert_true(c.host_edit(1, cell + Vector3i.DOWN, TerrainGenerator.AIR, null, c.inventory).ok)
	assert_eq(c.block_at(cell), TerrainGenerator.AIR)
	assert_eq(c.inventory.count("torch"), 2)
	var spot := cell + Vector3i(0, 2, 4)
	assert_eq(c.host_edit(1, spot, BlockLibrary.LADDER, _eye(spot, east), c.inventory).error, "needs_wall")
	c.world_edit(spot + east, BlockLibrary.STONE_BRICKS)
	assert_true(c.host_edit(1, spot, BlockLibrary.LADDER, _eye(spot, east), c.inventory).ok)
	assert_eq(c.block_at(spot), BlockLibrary.LADDER, "on the wall it was looked at")
	c.free()


func test_a_slab_goes_in_the_half_you_aim_at() -> void:
	var at := Vector3i(5, 10, 5)
	var beside := at + Vector3i(-1, 0, 0)
	var eye := Vector3(2.5, 10.6, 5.5)
	var aim := func(y: float) -> Vector3: return (Vector3(5.0, y, 5.5) - eye).normalized()
	assert_true(BlockInteractor.aims_high(BlockLibrary.PLANKS, at, beside, eye, aim.call(10.8)), "the upper half of its side")
	assert_false(BlockInteractor.aims_high(BlockLibrary.PLANKS, at, beside, eye, aim.call(10.2)), "the lower half")
	assert_true(BlockInteractor.aims_high(BlockLibrary.PLANKS, at, at + Vector3i.DOWN, eye, aim.call(10.0)), "under a block: against it")
	assert_false(BlockInteractor.aims_high(BlockLibrary.PLANKS, at, at + Vector3i.UP, eye, aim.call(11.0)), "on a block: against it")
	# Beside another slab, looking at its flat top or its underside: level with it, so a floor goes on easily.
	var over := Vector3(2.5, 11.6, 5.5)
	assert_false(BlockInteractor.aims_high(BlockLibrary.PLANK_SLAB, at, beside, over, (Vector3(5.4, 10.5, 5.5) - over).normalized()))
	var under := Vector3(2.5, 9.6, 5.5)
	assert_true(BlockInteractor.aims_high(BlockLibrary.TOP_PLANK_SLAB, at, beside, under, (Vector3(5.4, 10.5, 5.5) - under).normalized()))


func test_top_slabs_cost_and_give_back_the_same_slab() -> void:
	var library := BlockLibrary.build()
	var reg := ItemRegistry.load_file()
	for slab: int in BlockLibrary.TOP_SLABS:
		var top: int = BlockLibrary.TOP_SLABS[slab]
		assert_eq(BlockLibrary.boxes(top), [AABB(Vector3(0, 0.5, 0), Vector3(1, 0.5, 1))] as Array[AABB])
		assert_eq([BlockLibrary.item_block(top), BlockLibrary.tiles_for(top), BlockLibrary.COLORS[top]], [slab, BlockLibrary.tiles_for(slab), BlockLibrary.COLORS[slab]])
		assert_true(BuildingController.is_solid(top) and library.get_model(top) != null)
		var c := _controller({reg.item_for_block(slab): 1})
		var cell := _above(4, 4)
		var r := c.host_edit(1, cell, top, _eye(cell, Vector3i(1, 0, 0)), c.inventory)
		assert_true(r.ok, str(r))
		assert_eq([c.block_at(cell), c.inventory.count(reg.item_for_block(slab))], [top, 0], "one slab spent")
		assert_eq(c.host_edit(1, cell + Vector3i.UP, top, null, c.inventory).error, "no_item", "none left")
		assert_true(c.host_edit(1, cell, TerrainGenerator.AIR, null, c.inventory).ok)
		assert_eq(c.inventory.count(reg.item_for_block(slab)), 1, "and it comes back")
		c.free()
	assert_eq(SnowCover.kind_of(BlockLibrary.TOP_PLANK_SLAB), SnowCover.ROOF, "snow lies on its top, not halfway down")


func test_two_slabs_of_a_kind_make_a_full_block() -> void:
	var reg := ItemRegistry.load_file()
	var at := Vector3i(5, 10, 5)
	for slab: int in BlockLibrary.SLABS:
		var top: int = BlockLibrary.TOP_SLABS[slab]
		var full: int = BlockLibrary.SLABS[slab]
		assert_eq([BlockInteractor.other_half(slab, slab, at, at + Vector3i.UP), BlockInteractor.other_half(top, slab, at, at + Vector3i.DOWN)], [top, slab])
		assert_eq([BlockInteractor.other_half(slab, slab, at, at + Vector3i.LEFT), BlockInteractor.other_half(full, slab, at, at + Vector3i.UP)], [-1, -1], "beside it: a slab of its own")
		for order: Array in [[slab, top], [top, slab]]:
			var c := _controller({reg.item_for_block(slab): 2})
			var cell := _above(4, 4)
			assert_true(c.host_edit(1, cell, order[0], _eye(cell, Vector3i(1, 0, 0)), c.inventory).ok)
			assert_true(c.host_edit(1, cell, order[1], _eye(cell, Vector3i(1, 0, 0)), c.inventory).ok)
			assert_eq([c.block_at(cell), c.inventory.count(reg.item_for_block(slab))], [full, 0], "both are spent")
			assert_true(c.host_edit(1, cell, TerrainGenerator.AIR, null, c.inventory).ok)
			assert_eq([c.inventory.count(reg.item_for_block(slab)), c.inventory.count(reg.drop_of(reg.item_for_block(full)))], [0, 1], "one block, no more than they were made from")
			c.free()
	assert_eq(BlockLibrary.joined(BlockLibrary.PLANK_SLAB, BlockLibrary.TOP_SLABS[BlockLibrary.STONE_SLAB]), -1, "not two kinds")


func test_pets_walk_under_a_top_slab() -> void:
	var top := BlockLibrary.TOP_PLANK_SLAB
	assert_eq(PetBody.small_top(top, Vector3(0.5, 0.0, 0.5), 0.4), 0.0, "a cat fits under it")
	assert_eq(PetBody.small_top(top, Vector3(0.5, 0.0, 0.5), 0.9), 1.0, "a big one does not")
	assert_eq(PetBody.small_top(top, Vector3(0.5, 0.7, 0.5), 0.4), 1.0, "inside it: up onto it")
	assert_eq(PetBody.small_top(BlockLibrary.PLANK_STAIRS + 3, Vector3(0.5, 0.1, 0.2), 0.4), 1.0, "stairs as ever")


func test_pets_stand_on_slabs_rather_than_being_pushed_out() -> void:
	assert_eq(PetBody.small_top(BlockLibrary.PLANK_SLAB, Vector3(0.5, 0.2, 0.5)), 0.5, "inside the slab: up onto it")
	assert_eq(PetBody.small_top(BlockLibrary.PLANK_SLAB, Vector3(0.5, 0.7, 0.5)), 0.0, "above it: nothing to do")
	assert_eq(PetBody.small_top(BlockLibrary.PLANK_STAIRS + 3, Vector3(0.5, 0.7, 0.2)), 1.0, "in the high half")


# --- With physics -------------------------------------------------------------------------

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


func _player(at: Vector3) -> PlayerController:
	var p: PlayerController = load("res://scenes/player/player.tscn").instantiate()
	host.add_child(p)
	p.global_position = at
	p.waiting_for_ground = false
	_made.append(p)
	return p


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


func test_a_player_walks_up_stairs_without_jumping() -> void:
	_box(Vector3(-20, -1, -20), Vector3(40, 1, 40))
	# A row of stairs rising towards -z in the cells z = -2, then solid ground one block up.
	for x in range(-2, 2):
		for part in BlockLibrary.boxes(BlockLibrary.PLANK_STAIRS + 3):
			_box(Vector3(x, 0, -2) + part.position, part.size)
	_box(Vector3(-2, 0, -9), Vector3(4, 1, 7))
	var p := _player(Vector3(0, 0, 0.5))
	await _frames(5)
	Input.action_press("move_forward")
	var fastest_up := 0.0
	for i in 70:
		await _frames(1)
		fastest_up = maxf(fastest_up, p.velocity.y)
	Input.action_release("move_forward")
	assert_near(p.global_position.y, 1.0, 0.05, "up the stairs and onto the block")
	assert_true(fastest_up < 1.0, "without a jump")
	_clean()


func test_a_player_climbs_a_ladder_and_slides_down_slowly() -> void:
	_box(Vector3(-20, -1, -20), Vector3(40, 1, 40))
	_box(Vector3(-2, 0, -3), Vector3(4, 8, 3))  # a wall; its face is at z = 0
	var p := _player(Vector3(0.5, 0, 0.5))
	# Ladders on that wall (facing -z) in the column x = 0, z = 0, six blocks high.
	p.block_at = func(cell: Vector3i) -> int:
		return BlockLibrary.LADDER + 3 if cell.x == 0 and cell.z == 0 and cell.y >= 0 and cell.y < 6 else TerrainGenerator.AIR
	await _frames(5)
	Input.action_press("move_forward")
	await _frames(40)
	assert_true(p.climbing, "on the ladder")
	assert_true(p.global_position.y > 1.5, "climbed, y %s" % p.global_position.y)
	Input.action_release("move_forward")
	var high := p.global_position.y
	var fastest_down := 0.0
	for i in 30:
		await _frames(1)
		fastest_down = minf(fastest_down, p.velocity.y)
	assert_true(p.global_position.y < high, "slides down when let go")
	assert_true(fastest_down >= -PC.LADDER_SLIDE_SPEED - 0.01, "slowly (%s)" % fastest_down)
	_clean()
