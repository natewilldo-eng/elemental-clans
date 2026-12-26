extends "res://tests/base_test.gd"
## S12-4: what village people have heard of far places, and the mark it leaves on the compass.

const SEED := 12345
const ANN := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const BEN := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"


## Worked out once for the whole run (the caves are slow the first time).
func _heard() -> Array:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	if not host.has_meta(&"test_rumors"):
		host.set_meta(&"test_rumors", Rumors.around(SEED, Vector2(600, -100)))
	return host.get_meta(&"test_rumors")


func _compass(sent: Array) -> CompassSync:
	var s := CompassSync.new()
	s.setup(SEED, 1)
	s.players_info = func() -> Dictionary: return {1: {"name": "Ann", "id": ANN}, 7: {"name": "Ben", "id": BEN}}
	s.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	return s


func test_what_there_is_to_tell() -> void:
	var all := _heard()
	assert_true(all.size() > 1 and all.size() <= Rumors.MOST, str(all.size()))
	var last := 0.0
	for r: Dictionary in all:
		var off := Vector2(600, -100).distance_to(r.at)
		assert_true(off >= last and off <= Rumors.REACH + 150.0, "the nearest first")
		last = off
		assert_false(Landmarks.far(SEED, r.id).is_empty(), "the compass knows it: %s" % r.id)
		assert_true(Rumors.entrance(SEED, r.id).is_finite())
		for roll: float in [0.0, 0.5, 0.999, 1.0]:
			var said := Rumors.line(r, Vector2(600, -100), roll)
			assert_true(said.contains(" walk to the ") and not said.contains("{") and said.length() < 180, said)
	assert_true(all.any(func(r: Dictionary) -> bool: return r.kind == "cave"), "the cave to the east of home")
	assert_false(Rumors.entrance(SEED, "nowhere").is_finite())


func test_a_rumor_is_told_once_and_ends_when_the_place_is_found() -> void:
	var all := _heard()
	var sent: Array = []
	var c := _compass(sent)
	var told: Array = []
	c.rumored.connect(func(id: String) -> void: told.append(id))
	var id: String = all[0].id
	assert_true(c.add_rumor(1, id))
	assert_false(c.add_rumor(1, id), "once")
	assert_eq([told, c.my_rumors.keys(), c.open_rumors(7)], [[id], [id], 0], "only who was told")
	assert_true(c.add_rumor(7, id))
	assert_eq(sent, [[7, &"compass_rumors", [[id], id]]])
	var bar := CompassBar.new()
	bar.sync = c
	var to: Vector2 = c.my_rumors[id]
	var marks := bar.marks(Vector3(to.x - 100, 30, to.y), Vector3(1, 0, 0)).filter(func(m: Dictionary) -> bool: return str(m.text).begins_with("A rumor"))
	assert_eq(marks.size(), 1)
	assert_true(str(marks[0].text).ends_with(" 100 blocks"), marks[0].text)
	bar.free()
	# Saved, and loaded without what is malformed.
	var d := _compass([])
	d.load_rumors({ANN: [id, id, 5, "nowhere"], "x": [id], BEN: "no"})
	assert_eq(d.rumors, {ANN: [id]})
	assert_eq(d.my_rumors.keys(), [id])
	d.free()
	# Found: no rumor any more.
	var l := Landmarks.far(SEED, id)
	c.check_player(1, Vector3(l.center.x, minf(30.0, float(l.get("below", 31.0)) - 1.0), l.center.y))
	if c.mine.has(id):
		assert_eq([c.my_rumors.size(), c.rumors[ANN]], [0, []])
		assert_false(c.add_rumor(1, id), "they know it now")
	c.receive_rumors({"bad": 1}, 7)
	c.receive_rumors([3, "nowhere", id], "")
	assert_eq(c.my_rumors.keys(), [id], "a guest takes only what there is")
	c.free()


func test_people_tell_of_no_more_than_a_few_at_a_time() -> void:
	var all := _heard()
	var c := _compass([])
	var v := VillageSync.new()
	v.compass = c
	v.rumors["q"] = all
	v.awake["q"] = {"place": {"center": Vector2i(600, -100)}}
	var lines: Array = []
	for i in 10:
		var said := v.rumor_for(1, "q")
		if said != "":
			lines.append(said)
	assert_eq(lines.size(), mini(all.size(), CompassSync.MOST_RUMORS))
	assert_eq(v.rumor_for(7, "elsewhere"), "", "a village that has heard of nothing")
	v.free()
	c.free()
