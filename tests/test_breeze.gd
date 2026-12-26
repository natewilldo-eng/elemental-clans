extends "res://tests/base_test.gd"
## S12-1: the breeze that knows the way: when it blows, and where it goes.

const GOAL := Vector3(100, 10, 0)


## Runs `b` for `seconds` with the player walking at `speed` from `at`; returns [[when, why]].
func _run(b: Breeze, seconds: float, at: Vector3, speed: Vector3, goal: Variant = GOAL, idle: bool = true) -> Array:
	var out: Array = []
	for i in int(seconds * 10.0):
		var why := b.tick(0.1, at + speed * 0.1 * i, goal, idle)
		if why != "":
			out.append([i * 0.1, why])
	return out


## Flat ground up to y = 10, a wall two high and one ten high and 5 wide, and water.
func _block_at(cell: Vector3i) -> int:
	if cell.x == 10 and cell.y < 12:
		return TerrainGenerator.STONE
	if cell.x == 20 and cell.y < 20 and absi(cell.z) <= 2:
		return TerrainGenerator.STONE
	if cell.x >= 24 and cell.x < 27 and cell.y in [8, 9]:
		return TerrainGenerator.WATER
	return TerrainGenerator.STONE if cell.y < 10 else TerrainGenerator.AIR


func test_standing_still_calls_it_once() -> void:
	var b := Breeze.new()
	var got := _run(b, 30.0, Vector3(0, 10, 0), Vector3.ZERO)
	assert_eq(got.size(), 1, "once, until they have walked on")
	assert_eq(got[0][1], Breeze.CALLED)
	assert_true(got[0][0] >= Breeze.STILL - 0.2 and got[0][0] < Breeze.STILL + 1.0)
	_run(b, 2.0, Vector3(0, 10, 0), Vector3(0, 0, 3))
	assert_eq(_run(b, 10.0, Vector3(0, 10, 6), Vector3.ZERO).size(), 1, "and then again")
	assert_eq(_run(Breeze.new(), 30.0, Vector3(0, 10, 0), Vector3.ZERO, GOAL, false), [], "not while their hands are busy")
	assert_eq(_run(Breeze.new(), 300.0, Vector3(0, 10, 0), Vector3.ZERO, null), [], "nowhere to lead to")


func test_it_comes_to_those_who_stray() -> void:
	var got := _run(Breeze.new(), 500.0, Vector3(0, 10, 0), Vector3(-1, 0, 0))
	assert_eq(got.map(func(g: Array) -> String: return g[1]), [Breeze.STRAY, Breeze.STRAY, Breeze.STRAY], "less often when nobody follows")
	assert_true(absf(got[0][0] - Breeze.STRAY_AFTER) < 1.0)
	assert_true(got[2][0] - got[1][0] > got[1][0] - got[0][0])
	assert_eq(_run(Breeze.new(), 95.0, Vector3(0, 10, 0), Vector3(1, 0, 0)), [], "never to somebody on their way")
	var b := Breeze.new()
	var near: Array = []
	for i in 3000:  # pottering about beside the lamp
		if b.tick(0.1, GOAL + Vector3(sin(i * 0.1) * 6.0, 0, cos(i * 0.1) * 6.0), GOAL, false) != "":
			near.append(i)
	assert_eq(near, [])


func test_elsewhere_it_is_seldom_and_never_called() -> void:
	var b := Breeze.new()
	b.calls = false
	b.wait = 60.0
	b.longest = 60.0 * BreezeView.LEFT_ALONE
	assert_eq(_run(b, 50.0, Vector3(0, 10, 0), Vector3.ZERO), [], "standing still at home calls nothing")
	var got := _run(b, 3600.0, Vector3(0, 10, 0), Vector3.ZERO)
	assert_true(got.size() in [5, 6], "six times in an hour at most for somebody who builds there: %d" % got.size())
	var ground := func(_x: int, _z: int) -> int: return 30
	var rumors := {"a": Vector2(150, 0), "b": Vector2(-90, 0), "c": Vector2(500, 0)}
	var post := Vector3(20, 31, 0)
	assert_eq(BreezeView.pick(Vector3.ZERO, rumors, [post], ground), {"at": Vector3(-90, 31.5, 0), "wait": BreezeView.RUMOR_WAIT}, "the nearest rumor")
	assert_eq(BreezeView.pick(Vector3(0, 30, 900), rumors, [Vector3(0, 30, 800)], ground).wait, BreezeView.TRAIL_WAIT, "a trail waits longer: the riddle comes first")
	assert_eq(BreezeView.pick(Vector3(0, 30, 2000), rumors, [post], ground), {})


func test_the_way_over_the_land() -> void:
	var goal := Vector3(35.5, 10.5, 0.5)
	var way := PackedVector3Array([Vector3(0.5, 10, 0.5)])
	while way.size() < 60 and Vector2(way[way.size() - 1].x - goal.x, way[way.size() - 1].z - goal.z).length() > 0.1:
		way.append(Breeze.next_point(way[way.size() - 1], goal, _block_at))
	assert_true(way.size() < 40, "it gets there")
	assert_true((Breeze.along(way, 1000.0)).distance_to(goal) < 0.01, "to the lamp itself")
	for p in way.slice(0, -1):
		assert_true(p.y >= 10.0 and p.y <= 12.0, "on the ground, over the low wall, round the high one, over the water: %s" % p)
		assert_false(BuildingController.is_solid(_block_at(Vector3i(p.floor()))), str(p))
	for i in 200:
		var q := Breeze.along(way, i * 0.25 - 6.0)
		assert_true(q.is_finite() and q.y > 10.0)
	for i in 400:
		assert_true(Breeze.along(way, i * 0.1 - 2.0).distance_to(Breeze.along(way, i * 0.1 - 1.9)) < 0.5, "no jumps")
	assert_true(Breeze.along(way, 1000.0).distance_to(way[way.size() - 1] + Vector3(0, Breeze.OVER, 0)) < 0.01, "it ends at the lamp")
	assert_true(Breeze.along(way, -4.0).x < way[0].x, "it comes from behind")
	assert_true(Breeze.along(PackedVector3Array(), 3.0).is_finite())


func test_more_with_every_lamp() -> void:
	var none := Breeze.strength(0, 7)
	var all := Breeze.strength(7, 7)
	assert_true(none.x >= 8.0 and all.x > none.x and all.x <= BreezeView.MOST)
	assert_eq([none.y, all.y], [0.0, 1.0])


func test_it_blows_and_is_over() -> void:
	var story := StorySync.new()
	story.city = "x"
	host.add_child(story)
	var v := BreezeView.new()
	v.setup(story, _block_at)
	host.add_child(v)
	v.set_process(false)
	assert_eq(v.goal(), null, "no valley, no breeze")
	for to: Vector3 in [Vector3(7.5, 10.5, 4.5), Vector3(200.5, 10.5, 0.5)]:
		v.blow(Vector3(0.5, 10, 0.5), to)
		var seconds := 0.0
		var seen := false
		while v.blowing and seconds < 40.0:
			v._go(0.05)
			seconds += 0.05
			seen = seen or v._mm.visible_instance_count > 0
		assert_true(seen and not v.blowing and seconds < 20.0, "%s s" % seconds)
		assert_eq(v.arrives, to.x < 100.0)
		assert_eq(v._mm.visible_instance_count, 0)
	assert_true(BreezeView.gust().get_length() > 4.0)
	for key: String in ["breeze.told", "ui.menu.breeze", "ui.menu.breeze_tip"]:
		assert_true(Strings.has(key), key)
	v.free()
	story.free()
