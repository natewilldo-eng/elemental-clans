extends "res://tests/base_test.gd"
## S15-5: snow drifts: in which blocks snow banks up, and that this follows the land. (Their shape is the shader's.)

const KNOWN := Rect2i(-32, -32, 64, 64)


## Ground at 60, and at 61 from x 4 on; a path along z 2.
func _drifts(land: Dictionary) -> SnowDrifts:
	var d := SnowDrifts.new()
	d.height = func(c: Vector2i) -> float: return float(land.get(c, 61.0 if c.x >= 4 else 60.0)) if KNOWN.has_point(c) else SnowCover.UNKNOWN
	d.snowy = func(c: Vector2i) -> bool: return c.y != 2
	return d


func test_snow_banks_up_below_a_step_and_nowhere_else() -> void:
	var land := {}
	var d := _drifts(land)
	assert_eq([d.bank_at(Vector2i(3, 0)), d.bank_at(Vector2i(4, 0)), d.bank_at(Vector2i(2, 0))], [60.0, SnowDrifts.NONE, SnowDrifts.NONE])
	assert_eq(d.bank_at(Vector2i(3, 2)), SnowDrifts.NONE, "a path is kept clear")
	land[Vector2i(3, 0)] = TerrainGenerator.SEA_LEVEL - 3.0
	assert_eq(d.bank_at(Vector2i(3, 0)), SnowDrifts.NONE, "none in the sea")
	d.free()


func test_it_follows_the_land() -> void:
	var land := {}
	var d := _drifts(land)
	var lies := func(c: Vector2i) -> float: return d._lies[SnowCover.slot_of(c)]
	d.changed(Vector2i(3, 5))
	d.work(KNOWN, 0)
	assert_eq([lies.call(Vector2i(3, 4)), lies.call(Vector2i(3, 6)), lies.call(Vector2i(3, 9))], [60.0, 60.0, SnowDrifts.NONE])
	for z in range(3, 8):
		land[Vector2i(4, z)] = 60.0
	d.changed(Vector2i(4, 5))
	d.work(KNOWN, 0)
	assert_eq(lies.call(Vector2i(3, 5)), SnowDrifts.NONE, "dug away")
	assert_eq(lies.call(Vector2i(4, 5)), 60.0, "and it banks up a block further on")
	d.forget(SnowCover.slot_of(Vector2i(4, 5)))
	assert_eq(lies.call(Vector2i(4, 5)), SnowDrifts.NONE)
	d.changed(Vector2i(4, 5))
	d.work(KNOWN, 0)
	d.clear()
	assert_eq(d._lies.count(SnowDrifts.NONE), SnowCover.SIDE * SnowCover.SIDE)
	d.free()


func test_the_snow_map_says_where_paths_are() -> void:
	var s := SnowCover.new()
	s.setup([] as Array[ShaderMaterial])
	s._corner = Vector2i(-32, -32)
	s._tops[SnowCover.slot_of(Vector2i(1, 1))] = 62.0 + SnowCover.BARE  # (a path whose top is at 61)
	s._tops[SnowCover.slot_of(Vector2i(2, 1))] = 61.5
	assert_eq([s.ground(Vector2i(1, 1)), s.ground(Vector2i(2, 1)), s.ground(Vector2i(3, 1)), s.ground(Vector2i(90, 1))], [61.0, 61.5, SnowCover.UNKNOWN, SnowCover.UNKNOWN])
	assert_eq([s.drifts.snowy.call(Vector2i(1, 1)), s.drifts.snowy.call(Vector2i(2, 1))], [false, true])
	s.drifts.show_snow(0.0, s._known(), 60.0)
	assert_false(s.drifts.visible, "melted")
	s.free()
