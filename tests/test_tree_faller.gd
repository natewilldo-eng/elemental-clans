extends "res://tests/base_test.gd"
## S6-15: what hangs over a cut trunk does not stay up: that tree, all of it, and nothing else. S7-19: it tips over, and its logs
## lie on the ground.

const SEED := 12345


func _controller(items: Dictionary = {}) -> BuildingController:
	var reg := ItemRegistry.load_file()
	var inv := Inventory.new(reg)
	for item: String in items:
		inv.add(item, items[item])
	var c := BuildingController.new()
	c.setup(SEED, reg, inv)
	return c


func _faller(c: BuildingController) -> TreeFaller:
	var f := TreeFaller.new()
	f.setup(c)
	return f


## Wild trees near the start, at most `most`, of any kind (`kind`: only that one; "giant" for giants).
func _wild(kind: String, most: int, from := Vector2i.ZERO) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen := {}
	for r in range(0, 400, 3):
		for i in 24:
			var at := from + Vector2i(Vector2.from_angle(TAU * i / 24.0) * r)
			for t: Dictionary in TerrainGenerator.column_at(SEED, at.x, at.y).get("trees", []):
				var key := Vector3i(t.x, t.base, t.z)
				if seen.has(key):
					continue
				seen[key] = true
				if ("giant" if t.get("giant", false) else str(t.get("kind", "oak"))) == kind:
					out.append(t)
					if out.size() >= most:
						return out
	return out


func _own_cells(c: BuildingController, t: Dictionary) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var cells := SaplingGrower.tree_cells(t)
	for cell: Vector3i in cells:
		if c.block_at(cell) == int(cells[cell]):
			out.append(cell)
	return out


func _cut(c: BuildingController, t: Dictionary, from: int, to: int) -> void:
	var wide := 2 if t.get("giant", false) else 1
	for y in range(from, to):
		for dx in wide:
			for dz in wide:
				assert_true(c.world_edit(Vector3i(int(t.x) + dx, y, int(t.z) + dz), TerrainGenerator.AIR).ok)


## Lets `seconds` pass, a step at a time.
func _pass(f: TreeFaller, seconds: float) -> int:
	var gone := 0
	for i in ceili(seconds / 0.15):
		f.look(100)
		gone += f.advance(0.15)
		var going := f._going.size()
		f.fall(0.15)
		gone += going - f._going.size()
	return gone


func test_a_wild_tree_without_its_trunk_goes_and_others_stay() -> void:
	for kind: String in ["oak", "birch", "pine", "elder", "giant"]:
		var found := _wild(kind, 1)
		if kind in ["oak", "elder", "giant"]:
			assert_false(found.is_empty(), "there is one near: " + kind)
		for t in found:
			var c := _controller()
			var f := _faller(c)
			var others: Dictionary = {}
			var own := SaplingGrower.tree_cells(t)
			for cell: Vector3i in own:
				for o: Dictionary in f._wild_trees(cell.x, cell.z):
					if Vector3i(o.x, o.base, o.z) != Vector3i(t.x, t.base, t.z):
						for oc in _own_cells(c, o):
							others[oc] = c.block_at(oc)
			_cut(c, t, int(t.base), int(t.base) + int(t.height))
			assert_eq(_pass(f, TreeFaller.BARE_SECONDS - 0.5), 0, "not at once")
			_pass(f, 60.0)
			for cell in _own_cells(c, t):
				assert_true(others.has(cell), "%s: nothing left at %s" % [kind, cell])
			for cell: Vector3i in others:
				if not (own.has(cell) and TreeFaller.is_trunk(int(own[cell]))):
					assert_eq(c.block_at(cell), others[cell], "%s: the neighbour stands" % kind)
			assert_true(f.falling.is_empty())
			f.free()
			c.free()


func test_the_top_goes_and_the_stump_stays() -> void:
	var c := _controller({"dirt": 5})
	var f := _faller(c)
	var t := _wild("oak", 1)[0]
	var base := Vector3i(t.x, t.base, t.z)
	_cut(c, t, base.y + 1, base.y + 2)
	assert_true(_pass(f, 1.0) > 10, "it goes over at once")
	assert_eq(_own_cells(c, t), [base] as Array[Vector3i])
	_pass(f, 3.0)
	assert_eq(_lying(c, t).size(), int(t.height) - 2, "every log over the cut lies there")
	f.free()
	c.free()
	# Mended in time: it stands.
	c = _controller()
	f = _faller(c)
	_cut(c, t, base.y + 1, base.y + 2)
	f.look(100)
	c.world_edit(base + Vector3i.UP, BlockLibrary.PLANKS)
	assert_eq(_pass(f, 60.0), 0, "a post holds it up")
	assert_true(f.falling.is_empty())
	# Leaves alone do not matter.
	var before := _own_cells(c, t).size()
	c.world_edit(_own_cells(c, t)[-1], TerrainGenerator.AIR)
	_pass(f, 60.0)
	assert_eq(_own_cells(c, t).size(), before - 1)
	f.free()
	c.free()


func test_what_players_made_stays() -> void:
	var t := _wild("oak", 1)[0]
	var top := Vector3i(t.x, int(t.base) + int(t.height), t.z)  # the leaf over the trunk
	# A tree house.
	var c := _controller()
	var f := _faller(c)
	c.world_edit(top + Vector3i.UP, BlockLibrary.PLANKS)
	var before := _own_cells(c, t).size()
	_cut(c, t, int(t.base), int(t.base) + int(t.height))
	assert_eq(_pass(f, 60.0), 0, "somebody built on it")
	assert_eq(_own_cells(c, t).size(), before - int(t.height))
	f.free()
	c.free()
	# Leaves somebody put up, and earth heaped up to climb.
	c = _controller()
	f = _faller(c)
	c.world_edit(top + Vector3i.UP, TerrainGenerator.BIRCH_LEAVES)
	c.world_edit(Vector3i(int(t.x) + 1, t.base, t.z), TerrainGenerator.DIRT)
	_cut(c, t, int(t.base), int(t.base) + int(t.height))
	assert_true(_pass(f, 60.0) > 10)
	assert_eq(c.block_at(top + Vector3i.UP), TerrainGenerator.BIRCH_LEAVES)
	# A log and leaves of a player's own are no tree.
	var at := top + Vector3i(0, 6, 0)
	c.world_edit(at, TerrainGenerator.LOG)
	for x in range(-1, 2):
		c.world_edit(at + Vector3i(x, 1, 0), TerrainGenerator.LEAVES)
	c.world_edit(at, TerrainGenerator.AIR)
	assert_eq(_pass(f, 60.0), 0)
	f.free()
	c.free()


func test_grown_trees_go_too_also_from_a_saved_world() -> void:
	var c := _controller()
	var grower := SaplingGrower.new()
	grower.setup(c)
	var spot := 0
	for sapling: int in BlockLibrary.SAPLING_KINDS:
		if sapling == BlockLibrary.PALM_SAPLING:
			continue  # (palms go at once, their own way: test_sandhallow_home.gd)
		if str(BlockLibrary.SAPLING_KINDS[sapling]).begins_with("shroom"):
			continue  # (giant mushrooms stay, at home as in Underhaven, like anything one digs: test_underhaven_home.gd)
		var pos := Vector3i(spot * 12, 0, 0)
		pos.y = TerrainGenerator.height_at(SEED, pos.x, pos.z) + 1
		spot += 1
		assert_true(c.world_edit(pos, sapling).ok)
		assert_true(grower.grow(pos))
		var t := SaplingGrower.tree_for(pos, sapling)
		var name_of := str(BlockLibrary.SAPLING_KINDS[sapling])
		# Cut in a world without the faller, as before S6-15, and found when it is opened.
		_cut(c, t, pos.y, pos.y + int(t.height))
		assert_true(_own_cells(c, t).size() > 6, name_of)
		var f := _faller(c)
		assert_true(_pass(f, 60.0) > 6, name_of)
		assert_eq(_own_cells(c, t).size(), 0, name_of + ": all gone")
		# Planted again on the same place: a tree of its own.
		assert_true(c.world_edit(pos, sapling).ok)
		assert_true(grower.grow(pos))
		var all := _own_cells(c, t).size()
		assert_eq(_pass(f, 60.0), 0, name_of + ": a new one stands")
		_cut(c, t, pos.y, pos.y + 1)
		_pass(f, 90.0)
		assert_eq(_own_cells(c, t).size(), 0, "%s: all %d gone" % [name_of, all])
		f.free()
	grower.free()
	c.free()


func test_the_tree_just_cut_goes_first() -> void:
	var c := _controller()
	var f := _faller(c)
	var two := _wild("oak", 2)
	for t in two:
		_cut(c, t, int(t.base), int(t.base) + int(t.height))
		f.look(100)
	var before := _own_cells(c, two[0]).size()
	var newer := _own_cells(c, two[1]).size()
	for i in ceili((TreeFaller.BARE_SECONDS + 1.0) / 0.15):
		f.advance(0.15)
	assert_eq(_own_cells(c, two[0]).size(), before, "the older one waits")
	assert_true(_own_cells(c, two[1]).size() < newer - 12, "the one just cut goes")
	f.free()
	c.free()


func test_a_saved_world_is_looked_through_aside() -> void:
	var c := _controller()
	var t := _wild("oak", 1)[0]
	_cut(c, t, int(t.base), int(t.base) + int(t.height))
	var f := TreeFaller.new()
	f.setup(c, true)
	assert_true(f.to_look.is_empty(), "nothing on the main thread")
	host.add_child(f)
	var until := Time.get_ticks_msec() + 20000
	while (f._task >= 0 or not f.to_look.is_empty() or not f._sorting.is_empty()) and Time.get_ticks_msec() < until:
		OS.delay_msec(5)
		f._process(0.0)
	_pass(f, 60.0)
	assert_eq(_own_cells(c, t).size(), 0)
	f.free()
	# Left before it is done: it ends all the same.
	for i in 6:
		f = TreeFaller.new()
		f.setup(c, true)
		host.add_child(f)
		OS.delay_msec(i)
		f.free()
	c.free()


func test_a_giant_is_worked_out_a_little_each_frame() -> void:
	var c := _controller()
	var f := _faller(c)
	var t := _wild("giant", 1)[0]
	_cut(c, t, int(t.base), int(t.base) + 1)
	var from := Time.get_ticks_usec()
	f.look(1)
	var all := Time.get_ticks_usec() - from
	assert_eq(f.falling.size(), 1)
	f.falling.clear()
	# In a world: a little each frame.
	c.world_edit(Vector3i(int(t.x), int(t.base) + 1, int(t.z)), TerrainGenerator.AIR)
	var frames := 0
	var longest := 0
	while f.falling.is_empty() and frames < 1000:
		from = Time.get_ticks_usec()
		f.look(TreeFaller.LOOKS_PER_FRAME, TreeFaller.FRAME_USEC)
		longest = maxi(longest, Time.get_ticks_usec() - from)
		frames += 1
	print("giant: %d us at once; %d frames, the longest %d us" % [all, frames, longest])
	assert_true(frames > 1 and frames < 1000, "%d frames" % frames)
	f.free()
	c.free()


func test_a_cut_tree_waits_until_somebody_is_near() -> void:
	var c := _controller()
	var t := _wild("oak", 1)[0]
	var f := _faller(c)
	var at := [Vector3(float(t.x) + TreeFaller.NEAR + 20.0, 30, float(t.z))]
	f.players = func() -> Array: return at
	_cut(c, t, int(t.base), int(t.base) + 2)
	_pass(f, 60.0)
	assert_false(_own_cells(c, t).is_empty(), "nobody is there: it hangs on")
	at[0] = Vector3(float(t.x) + 5.0, 30, float(t.z))
	f.come_near()
	_pass(f, 60.0)
	assert_eq(_own_cells(c, t), [] as Array[Vector3i], "gone once they come")
	f.free()
	c.free()


# --- S7-19: tipping over -----------------------------------------------------------------------------

## The cells around `t` where logs lie.
func _lying(c: BuildingController, t: Dictionary, reach: int = 24) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for key in c.edit_log.chunk_keys():
		var edits: Dictionary = c.edit_log.chunk_edits(key)
		for pos: Vector3i in edits:
			if BlockLibrary.is_lying(int(edits[pos])) and absi(pos.x - int(t.x)) <= reach and absi(pos.z - int(t.z)) <= reach:
				out.append(pos)
	return out


## Cuts `t` through at its foot with a player standing at `from`, and lets it fall.
func _fell(c: BuildingController, f: TreeFaller, t: Dictionary, from: Vector3) -> void:
	f.players = func() -> Array: return [from]
	_cut(c, t, int(t.base), int(t.base) + 1)
	_pass(f, 6.0)


func test_every_kind_falls_and_leaves_every_log_on_the_ground() -> void:
	for kind: String in ["oak", "birch", "pine", "elder", "giant"]:
		for t in _wild(kind, 4):
			var c := _controller()
			var f := _faller(c)
			var logs := (int(t.height) - 1) * (4 if kind == "giant" else 1)
			_fell(c, f, t, Vector3(int(t.x) - 2.5, int(t.base), int(t.z) + 0.5))
			var lying := _lying(c, t, 60)
			assert_eq(lying.size(), logs, "%s: all of its logs" % kind)
			for at in lying:
				var under := c.block_at(at + Vector3i.DOWN)
				assert_true(BuildingController.is_solid(under) or BlockLibrary.is_water(under), "%s: it lies on something: %s" % [kind, at])
				assert_eq(BlockLibrary.item_block(c.block_at(at)), int(SaplingGrower.tree_cells(t)[Vector3i(t.x, t.base, t.z)]))
			assert_true(f.landing.is_empty() and f._going.is_empty())
			f.free()
			c.free()


func test_it_falls_away_from_whoever_cut_it_and_never_onto_anyone() -> void:
	var t := _open_oak()
	var foot := Vector3(int(t.x) + 0.5, int(t.base), int(t.z) + 0.5)
	for d in BlockLibrary.DIRS:
		var c := _controller()
		var f := _faller(c)
		_fell(c, f, t, foot - Vector3(d) * 2.0)
		var lying := _lying(c, t)
		var ahead := lying.filter(func(at: Vector3i) -> bool: return (Vector3(at) + Vector3(0.5, 0, 0.5) - foot).dot(Vector3(d)) > 0.6)
		assert_eq(ahead.size(), lying.size(), "away: %s" % d)
		assert_eq(BlockLibrary.way_of(c.block_at(lying[0])), 0 if d.x != 0 else 1)
		f.free()
		c.free()
	# Somebody stands where it would land: it goes another way.
	var c2 := _controller()
	var f2 := _faller(c2)
	var friend := foot + Vector3(3, 0, 0)
	friend.y = TerrainGenerator.height_at(SEED, floori(friend.x), floori(friend.z)) + 1.0
	f2.occupied = func() -> Array: return [friend]
	_fell(c2, f2, t, foot - Vector3(2, 0, 0))
	for at in _lying(c2, t):
		assert_true(Vector2(at.x + 0.5 - friend.x, at.z + 0.5 - friend.z).length() > 0.9, "%s is on them" % at)
	assert_eq(_lying(c2, t).size(), int(t.height) - 1)
	f2.free()
	c2.free()


## An oak with even, open ground around it.
func _open_oak() -> Dictionary:
	for t in _wild("oak", 60):
		var even := true
		for dx in range(-7, 8):
			for dz in range(-7, 8):
				if (absi(dx) < 2 or absi(dz) < 2) and Vector2i(dx, dz) != Vector2i.ZERO:
					var col: Dictionary = TerrainGenerator.column_at(SEED, int(t.x) + dx, int(t.z) + dz)
					even = even and absi(int(col.h) + 1 - int(t.base)) <= 1 and not col.get("water", false) and col.get("site") == null
					even = even and not TreeFaller.is_trunk(TerrainGenerator.block_at(SEED, int(t.x) + dx, int(col.h) + 1, int(t.z) + dz))
		if even:
			return t
	return {}


func test_it_comes_down_on_nothing_somebody_made() -> void:
	var t := _open_oak()
	var base := Vector3i(t.x, t.base, t.z)
	var c := _controller()
	var f := _faller(c)
	var made := {}
	for i in range(-6, 7):  # a wall where it would fall, and a floor and a chest elsewhere
		for up in 5:
			made[base + Vector3i(4, up, i)] = BlockLibrary.PLANKS
	for x in range(-7, -3):
		for z in range(-1, 2):
			made[Vector3i(base.x + x, TerrainGenerator.height_at(SEED, base.x + x, base.z + z) + 1, base.z + z)] = BlockLibrary.STONE_SLAB
	for cell: Vector3i in made:
		c.world_edit(cell, made[cell])
	_fell(c, f, t, Vector3(base) + Vector3(-1.5, 0, 0.5))
	for cell: Vector3i in made:
		assert_eq(c.block_at(cell), made[cell], "%s still there" % cell)
		assert_false(BlockLibrary.is_lying(c.block_at(cell + Vector3i.UP)), "nothing on it")
	assert_eq(_lying(c, t).size(), int(t.height) - 1, "and no log lost")
	f.free()
	c.free()


func test_a_world_saved_while_it_falls_has_the_logs() -> void:
	var c := _controller()
	var f := _faller(c)
	var t := _open_oak()
	f.players = func() -> Array: return [Vector3(int(t.x) - 1.5, int(t.base), int(t.z) + 0.5)]
	_cut(c, t, int(t.base), int(t.base) + 1)
	_pass(f, 0.6)
	assert_eq(_lying(c, t).size(), 0, "on its way")
	assert_false(f.landing.is_empty())
	f.fall(0.0, true)
	assert_eq([_lying(c, t).size(), f.landing.size()], [int(t.height) - 1, 0])
	f.free()
	c.free()


func test_guests_are_told_and_a_bad_message_does_nothing() -> void:
	var c := _controller()
	var f := _faller(c)
	var t := _open_oak()
	var sent: Array = []
	f.transport = func(method: StringName, args: Array) -> void: sent.append([method, args])
	_fell(c, f, t, Vector3(int(t.x) - 1.5, int(t.base), int(t.z) + 0.5))
	assert_eq(sent.size(), 1)
	assert_eq(sent[0][0], &"tree_falls")
	assert_true((sent[0][1][4] as PackedInt32Array).size() > 4 * 20)
	f.receive_fall("x", Vector3i.RIGHT, 1, 0, PackedInt32Array())
	f.receive_fall(Vector3i.ZERO, Vector3i(3, 0, 0), 1, 0, PackedInt32Array())
	# What they see: the shape ends lying where the logs are.
	var view := TreeFallView.new()
	view.setup({Vector3i.ZERO: TerrainGenerator.LOG, Vector3i(0, 1, 0): TerrainGenerator.LOG, Vector3i(0, 2, 0): TerrainGenerator.LEAVES}, Vector3i(5, 10, 5), Vector3i(1, 0, 0), 1, 0.0)
	var over := Transform3D(Basis(TreeFallView.axis_of(view.way), PI / 2.0), view.position)
	assert_true((over * view._from_hinge(Vector3i(0, 1, 0))).distance_to(Vector3(7.5, 10.5, 5.5)) < 0.01, "%s" % (over * view._from_hinge(Vector3i(0, 1, 0))))
	view.free()
	f.free()
	c.free()


func test_a_lying_log_is_a_log() -> void:
	var c := _controller()
	for id: int in BlockLibrary.LYING:
		for way in 2:
			var lying: int = int(BlockLibrary.LYING[id]) + way
			assert_eq(BlockLibrary.item_block(lying), id)
			assert_true(BuildingController.is_solid(lying) and not TreeFaller.is_trunk(lying))
			assert_eq(c.registry.item_for_block(BlockLibrary.item_block(lying)), c.registry.item_for_block(id))
	c.free()
