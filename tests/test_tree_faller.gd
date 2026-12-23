extends "res://tests/base_test.gd"
## S6-15: what hangs over a cut trunk fades away: that tree, all of it, and nothing else.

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
	assert_eq(_pass(f, TreeFaller.HANGING_SECONDS - 1.0), 0, "time to fetch the logs that hang there")
	assert_true(_pass(f, 6.0) > 10, "and then all in one go, not a wait for each log")
	assert_eq(_own_cells(c, t), [base] as Array[Vector3i])
	f.free()
	c.free()
	# Mended in time: it stands.
	c = _controller()
	f = _faller(c)
	_cut(c, t, base.y + 1, base.y + 2)
	_pass(f, 5.0)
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
	while f._task >= 0 and Time.get_ticks_msec() < until:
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
