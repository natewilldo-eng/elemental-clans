extends "res://tests/base_test.gd"
## S8-13: the flowers of the sky islands: where and when they grow, that nobody can use them up, multiply them or get
## them another way, and what their charm does. S8-14: the sound of rowing.

const SEED := 12345
const T := preload("res://scripts/systems/building/terrain_generator.gd")

var _day := 5.5


func _controller() -> BuildingController:
	T.use_version(T.VERSION)
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	return c


func _bells(c: BuildingController, saved: Variant = null) -> Cloudbells:
	var b := Cloudbells.new()
	b.set_process(false)
	b.now = func() -> float: return _day
	b.setup(c, saved)
	host.add_child(b)
	return b


func _pick(c: BuildingController, at: Vector3i, by: int) -> void:
	var r := c.edit_log.request_edit(by, at, T.AIR, null)
	assert_true(r.ok)
	c.apply_delta(r.delta)


func test_one_grows_when_somebody_comes_near_and_again_after_it_is_picked() -> void:
	var c := _controller()
	var one := SkyIslands.first(SEED)
	var mid := Vector3(one.center.x, one.top, one.center.y)
	var where: Array = [Vector3.ZERO]
	var b := _bells(c)
	b.players = func() -> Array: return where
	assert_eq(b.check(), 0, "nobody is near an island")
	where[0] = mid + Vector3(30, -10, 0)
	var at: Vector3i = b.spot(one)
	assert_eq([c.block_at(at), c.block_at(at + Vector3i.DOWN)], [T.AIR, T.GRASS])
	assert_eq([b.check(), b.check()], [1, 0], "one, and only one")
	assert_eq(c.block_at(at), T.CLOUDBELL)
	var got: Array = []
	b.picked.connect(func(peer: int, id: String) -> void: got.append([peer, id]))
	_pick(c, at, 7)
	assert_eq(got, [[7, SkyIslands.FIRST]])
	_day += Cloudbells.DAYS - 0.1
	assert_eq(b.check(), 0, "not yet")
	# What is waiting outlasts closing the world.
	var again := _bells(c, JSON.parse_string(JSON.stringify(b.to_save())))
	b.free()
	again.players = func() -> Array: return where
	assert_eq(again.check(), 0)
	_day += 0.2
	assert_eq([again.check(), c.block_at(at)], [1, T.CLOUDBELL])
	again.free()
	c.free()


func test_planting_more_there_does_not_multiply_them() -> void:
	var c := _controller()
	var one := SkyIslands.first(SEED)
	var b := _bells(c)
	assert_true(b.tend(one))
	var second: Vector3i = b.spot(one)
	assert_true(c.world_edit(second, T.CLOUDBELL).ok)
	_pick(c, second, 1)
	_day += Cloudbells.DAYS + 0.1
	assert_false(b.tend(one), "the first still stands there")
	assert_eq(b.due[one.id], Cloudbells.GROWN)
	# One planted at home, or on the ground below, is no business of the island's.
	for home: Vector3i in [Vector3i(3, 60, 3), Vector3i(one.center.x, int(one.top) - 14, one.center.y)]:
		c.world_edit(home, T.CLOUDBELL)
		_pick(c, home, 1)
		assert_eq(b.due[one.id], Cloudbells.GROWN)
	b.free()
	c.free()


func test_it_grows_round_what_people_built() -> void:
	var c := _controller()
	var one := SkyIslands.first(SEED)
	var b := _bells(c)
	var usual: Vector3i = b.spot(one)
	c.world_edit(usual, BlockLibrary.PLANKS)
	var other: Vector3i = b.spot(one)
	assert_true(other != usual)
	c.world_edit(other + Vector3i.DOWN, T.AIR)
	assert_true(b.spot(one) != other, "nor over a hole")
	assert_true(b.tend(one))
	assert_eq(c.block_at(usual), BlockLibrary.PLANKS)
	# Paved from rim to rim: none grows, and none is lost: it comes when there is grass again.
	var x := func(id: int) -> void:
		for dz in range(-SkyIslands.REACH, SkyIslands.REACH + 1):
			for dx in range(-SkyIslands.REACH, SkyIslands.REACH + 1):
				var y := SkyIslands._surface(SEED, one, one.center.x + dx, one.center.y + dz)
				if y >= 0:
					c.world_edit(Vector3i(one.center.x + dx, y + 1, one.center.y + dz), id)
	x.call(BlockLibrary.PLANKS)
	b.due.clear()
	assert_false(b.tend(one))
	x.call(T.AIR)
	_day += 1.0
	assert_true(b.tend(one))
	b.free()
	c.free()


func test_nonsense_in_a_save_is_left_out() -> void:
	var c := _controller()
	var b := _bells(c, {"first": 8, "a": "x", "b": INF, "c": -50.0, 4: 2.0})
	assert_eq(b.due, {"first": 8.0, "c": -1.0})
	b.load_saved([1, 2])
	assert_eq(b.due, {})
	b.load_saved({"first": 9000.0})  # (the clock was put back)
	assert_false(b.tend(SkyIslands.first(SEED)))
	assert_near(float(b.due.first), _day + Cloudbells.DAYS, 0.001)
	b.free()
	c.free()
	var old := WorldSave.migrate({"format_version": 36, "world": {}, "pets": []})
	assert_eq([old.envelope.format_version, old.envelope.cloudbells], [WorldSave.FORMAT_VERSION, {}])


func test_nothing_else_gives_one() -> void:
	for path: String in ["res://data/prizes.json", "res://data/trades.json", "res://data/fishing.json", "res://data/favors.json",
			"res://data/pet_care.json", "res://data/christmas.json", "res://data/trails.json", "res://scripts/systems/building/caves.gd",
			"res://scripts/systems/building/mazes.gd", "res://scripts/systems/building/catacombs.gd", "res://scripts/world/weather_events_view.gd"]:
		var text := FileAccess.get_file_as_string(path)
		assert_true(text != "" and not text.contains("cloudbell"), path)
	var dirs: Array[String] = ["res://data/structures"]
	while not dirs.is_empty():
		var dir: String = dirs.pop_back()
		for d in DirAccess.get_directories_at(dir):
			dirs.append(dir + "/" + d)
		for f in DirAccess.get_files_at(dir):
			assert_false(FileAccess.get_file_as_string(dir + "/" + f).contains("cloudbell"), f)
	var made := 0
	for id: String in Crafter.load_file(ItemRegistry.load_file()).recipes:
		made += int((Crafter.load_file(ItemRegistry.load_file()).recipes[id].outputs as Dictionary).has("cloudbell"))
	assert_eq(made, 0)


func test_its_charm_takes_the_hurt_out_of_falls() -> void:
	var c := _controller()
	var reg := c.registry
	var inv: Inventory = c.inventories[1]
	inv.add("cloudbell", 3)
	inv.add("skystone", 1)
	inv.add("vines", 1)
	var charms := CharmSync.new()
	charms.set_process(false)
	host.add_child(charms)
	charms.setup(c, null, 1)
	var h := HealthSync.new()
	h.set_process(false)
	host.add_child(h)
	h.setup(1)
	h.soft = func(peer: int) -> bool: return charms.carries(peer, CharmSync.CLOUD)
	assert_true(h.handle_fall(1, 40.0) > 0, "the flowers alone do nothing")
	assert_true(Crafter.load_file(reg).craft(inv, "cloudbell_charm", ["workbench"]).ok)
	assert_eq([inv.count("cloudbell"), inv.count(CharmSync.CLOUD)], [0, 1])
	assert_eq(h.handle_fall(1, 79.0), 0)
	assert_true(h.hurt(1, 1, "mist") > 0, "other harm is still harm")
	for item: String in ["cloudbell", CharmSync.CLOUD]:
		assert_true(ItemIcons.image_for(item, reg) != null and Strings.has("item.tip." + item), item)
	for n: Node in [h, charms, c]:
		n.free()


## A stroke swells slowly and holds no sudden step; a breaking block is loudest at once.
func test_rowing_sounds_like_water() -> void:
	var loudest := func(w: AudioStreamWAV) -> float:  # seconds until the loudest hundredth
		var best := 0.0
		var at := 0
		var step := w.mix_rate / 100
		for i in w.data.size() / 2 / step:
			var sum := 0.0
			for k in step:
				sum += pow(w.data.decode_s16((i * step + k) * 2), 2.0)
			if sum > best:
				best = sum
				at = i
		return at / 100.0
	assert_eq(BoatBody.strokes().size(), BoatBody.VARIANTS)
	for w in BoatBody.strokes():
		assert_true(float(loudest.call(w)) > 0.25 and w.get_length() > 1.0, "slow to swell: %.2f" % loudest.call(w))
	assert_true(float(loudest.call(BlockSfx.stream("break", T.DIRT))) < 0.05)
