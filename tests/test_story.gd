extends "res://tests/base_test.gd"
## S10-1: The Last Small Light: the letter, the silent valley, Orsa and the first two lamps.

const SEED := 12345

## Worked out once for the whole run, and kept on `host` (no static var: see test_updates.gd).
const CITY := &"test_story_city"


func _choice() -> String:
	if not host.has_meta(CITY):
		host.set_meta(CITY, SilentValley.choose(SEED, [], {}))
	return str(host.get_meta(CITY))


func _controller() -> BuildingController:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	return c


## One peer's side of a world (sharing blocks with others through `c`).
func _peer(c: BuildingController, mode: int, time: Array, bodies: Dictionary, saved: Variant = null) -> Dictionary:
	var s := StructureSync.new()
	s.light_data = BlockLightData.load_file(c.registry)
	host.add_child(s)
	s.setup(SEED, c, mode)
	var n := NpcSync.new()
	n.player_for = func(id: int) -> Node3D: return bodies.get(id)
	host.add_child(n)
	n._hour_override = 12.0
	n.setup(SEED, null, DialogueService.new(null) if mode == 1 else null, mode)
	var t := StorySync.new()
	var sent: Array = []
	var told: Array = []
	t.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	t.now = func() -> float: return time[0]
	t.bodies = func() -> Dictionary: return bodies
	t.told.connect(func(text: String) -> void: told.append(text))
	host.add_child(t)
	t.setup(SEED, c, s, n, mode, saved)
	return {"s": s, "n": n, "t": t, "sent": sent, "told": told}


func _free(p: Dictionary) -> void:
	for k: String in ["t", "n", "s"]:
		(p[k] as Node).free()


func _body(at: Vector3) -> Node3D:
	var b := Node3D.new()
	host.add_child(b)
	b.global_position = at
	return b


func test_the_valley_is_one_nobody_has_been_near() -> void:
	var first := _choice()
	assert_true(first != "", "there is a valley")
	assert_true(SilentValley.choose(SEED, [], {first: true}) != first, "not one somebody has found")
	var c := Vector2(Ruins.heart_by_id(SEED, first).center as Vector2i)
	assert_true(SilentValley.choose(SEED, [Vector3i(int(c.x) + 150, 30, int(c.y))], {}) != first, "not one somebody has built near")
	assert_eq(SilentValley.choose(SEED, [], {}, {"now": true}), "", "it can be told to stop")
	assert_eq(SilentValley.plan(SEED, "nonsense"), {})
	assert_eq(SilentValley.plan(SEED, "h999999_4"), {})


func test_how_it_is_laid_out() -> void:
	var p := SilentValley.plan(SEED, _choice())
	var c: Vector2 = p.center
	for place: StructurePlacer.Placement in [p.doorstep, p.lane]:
		var lamp := SilentValley.lamp_of(place)
		var at := Vector2(lamp.x, lamp.z)
		assert_true(SilentValley.inside(at, c) > 0.99, "%s stands in the silence" % place.id)
		assert_true(absi(TerrainGenerator.height_at(SEED, lamp.x, lamp.z) + 2 - lamp.y) <= SilentValley.ROUGH + 1, "on the ground")
	var a := SilentValley.lamp_of(p.doorstep)
	var b := SilentValley.lamp_of(p.lane)
	var apart := Vector2(a.x - b.x, a.z - b.z).length()
	assert_true(apart > SilentValley.HEAL * 1.6 and apart < 60.0, "the second lamp is a walk from the first: %.0f" % apart)
	var posts: Array[Vector3i] = p.posts
	assert_true(posts.size() >= 4)
	assert_eq(SilentValley.inside(Vector2(posts[0].x, posts[0].z), c), 0.0, "the first ribbon can be seen from outside")
	for i in range(1, posts.size()):
		assert_true(Vector2(posts[i].x - posts[i - 1].x, posts[i].z - posts[i - 1].z).length() < 24.0, "each ribbon is near the last")
	var last := posts[posts.size() - 1]
	assert_true(Vector2(last.x - a.x, last.z - a.z).length() < 22.0, "and they end at the gate")


func test_grey_and_healed() -> void:
	var c := Vector2(100, 50)
	assert_eq(SilentValley.grey_at(c, c, []), 1.0)
	assert_eq(SilentValley.grey_at(c + Vector2(SilentValley.RADIUS + 1.0, 0), c, []), 0.0)
	var lamp := c + Vector2(80, 0)
	assert_eq(SilentValley.grey_at(lamp, c, [Vector3(lamp.x, lamp.y, 0.0)]), 1.0, "it has only just been lit")
	assert_eq(SilentValley.grey_at(lamp, c, [Vector3(lamp.x, lamp.y, SilentValley.HEAL)]), 0.0)
	assert_eq(SilentValley.grey_at(lamp + Vector2(0, SilentValley.HEAL + 1.0), c, [Vector3(lamp.x, lamp.y, SilentValley.HEAL)]), 1.0)


func test_a_cottage_faces_every_way() -> void:
	var s := StructurePlacer.structure("story/cottage")
	assert_true(s != null)
	for way: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var t := SilentValley.facing(s, way)
		assert_eq(t.blocks.size(), s.blocks.size())
		var lamp: Vector3i = t.markers_of("lamp")[0].pos
		var mid := Vector2(t.size.x, t.size.z) * 0.5
		assert_true((Vector2(lamp.x + 0.5, lamp.z + 0.5) - mid).dot(Vector2(way)) > 1.0, "the lamp is on the side it faces: %s" % way)
		for m in t.markers_of("stand"):
			assert_true(BlockLibrary.walk_through(t.block_at(m.pos)) and BlockLibrary.walk_through(t.block_at(m.pos + Vector3i.UP)), "room to stand at %s, facing %s" % [m.id, way])


func test_when_the_letter_comes() -> void:
	var hour := float(SilentValley.data().letter_hour) / 24.0
	assert_near(StorySync.letter_time(85.7), 86.0 + hour, 0.001, "the next morning")
	assert_near(StorySync.letter_time(85.1), 85.0 + hour, 0.001, "before breakfast: the same morning")
	assert_near(StorySync.letter_time(0.3), float(SilentValley.data().first_day) + hour, 0.001, "a new world gets to know itself first")


func test_the_story_as_far_as_it_goes() -> void:
	var c := _controller()
	var time := [85.7]
	var bodies := {1: _body(Vector3(0, 40, 0)), 2: _body(Vector3(0, 40, 0))}
	var a := _peer(c, 1, time, bodies)
	var t: StorySync = a.t
	t.tick()
	t.tick()
	assert_eq(t.city, "", "not before the morning")
	assert_eq(c.edit_log.edit_count(), 0, "and nothing has been built")
	time[0] = 86.4
	t.tick()
	assert_eq(t.city, _choice())
	assert_true(t.letter is Vector3i)
	assert_true(Vector2(t.letter.x, t.letter.z).length() <= StorySync.LETTER_FAR + 1.0, "the letter is near home")
	assert_true(a.s.spots.has(StorySync.LETTER))
	assert_eq(a.told, [Strings.t("story.told.letter")])
	assert_eq(Vector3i((t.goal() as Vector3).floor()), t.letter, "the compass shows the letter first")
	for dx in [-2, 0, 2]:
		for dz in [-2, 0, 2]:
			assert_eq(TerrainGenerator.height_at(SEED, t.letter.x + dx, t.letter.z + dz), t.letter.y - 1, "it stands on level ground")
	var door := SilentValley.lamp_of(t.valley.doorstep)
	var lane := SilentValley.lamp_of(t.valley.lane)
	for p: StructurePlacer.Placement in [t.valley.doorstep, t.valley.lane]:
		for cell: Vector3i in p.structure.blocks:
			assert_eq(c.block_at(p.to_world(cell)), int(p.structure.blocks[cell]))
	assert_true(a.s.lamps.has("story/doorstep/lamp") and not a.s.lamps["story/doorstep/lamp"].lit)

	# Reading it: only from beside it.
	(bodies[2] as Node3D).global_position = Vector3(t.letter) + Vector3(90, 0, 0)
	assert_eq(t.handle_read(2), "far")
	(bodies[2] as Node3D).global_position = Vector3(t.letter) + Vector3(1, 0, 1)
	assert_eq(t.handle_read(2), "")
	assert_true(t.read)
	assert_eq(Vector3i((t.goal() as Vector3).floor()), door)

	# A guest who joins is told, and works out the rest.
	var guest := _peer(c, 0, time, bodies)
	assert_eq(guest.sent, [[1, &"req_story", []]])
	guest.t.receive_state(t.state(), "")
	assert_eq(guest.t.valley.posts, t.valley.posts)
	assert_eq(guest.told, [], "nothing has just happened")
	assert_true(guest.n.residents.has(StorySync.ORSA))
	guest.t.receive_state("rubbish", "")
	guest.t.receive_state({"city": 5, "lit": [3]}, "read")
	assert_eq(guest.t.state(), t.state())

	# Orsa: her own words, in order, to each player.
	var orsa: Dictionary = SilentValley.data().orsa
	assert_eq(a.n.say_instead.call(1, StorySync.ORSA, "greet"), orsa.dark.first[0])
	assert_eq(t.line_for(1), orsa.dark.first[1])
	assert_eq(t.line_for(2), orsa.dark.first[0])
	for i in 12:
		assert_true(t.line_for(1) != "")

	# The lamp.
	assert_true(c.world_edit(door, BlockLibrary.LANTERN).ok)
	assert_eq(t.lit, [SilentValley.DOORSTEP] as Array[String])
	assert_eq(Vector3i((t.goal() as Vector3).floor()), lane, "and now the lane's lamp")
	assert_eq(t.line_for(1), orsa.doorstep.first[0])
	assert_eq(t.healed(), {SilentValley.DOORSTEP: door})
	c.world_edit(door, TerrainGenerator.AIR)
	assert_eq(t.lit.size(), 1, "what is healed stays healed")
	c.world_edit(door, BlockLibrary.LANTERN)
	assert_eq(t.lit.size(), 1)
	c.world_edit(lane, BlockLibrary.LANTERN)
	assert_eq(t.stage(), "lane")
	assert_eq(a.told.size(), 4, "letter, read, and each lamp once")

	for i in SilentValley.SITES.size() + 1:
		t.tick()  # (the lamps beyond the lane: test_the_lamps_beyond_the_lane)
	# Saved and loaded: nothing is built twice.
	var kept: Variant = JSON.parse_string(JSON.stringify(t.to_save()))
	var edits := c.edit_log.edit_count()
	_free(a)
	var again := _peer(c, 1, time, bodies, kept)
	assert_eq(again.t.state().lit, [SilentValley.DOORSTEP, SilentValley.LANE])
	again.t.tick()
	assert_eq(c.edit_log.edit_count(), edits)
	assert_eq(again.told, [])
	_free(again)
	_free(guest)
	for b: Node3D in bodies.values():
		b.free()
	c.free()


func test_the_lamps_beyond_the_lane() -> void:
	var c := _controller()
	var bodies := {1: _body(Vector3(0, 40, 0))}
	# (a world whose story began before there were any)
	var a := _peer(c, 1, [90.0], bodies, {"city": _choice(), "letter": [5, 40, 5], "read": true, "lit": [SilentValley.DOORSTEP, SilentValley.LANE], "due": 86.0})
	var t: StorySync = a.t
	var there: Dictionary = t.valley.sites
	assert_true(there.size() >= 3, "room for some: %s" % [there.keys()])
	var first: String = there.keys()[0]
	c.world_edit(SilentValley.lamp_of(there[first]) + Vector3i(0, 1, 0), BlockLibrary.PLANKS)
	for i in there.size() + 1:
		t.tick()
	assert_eq(t.sites.size(), there.size())
	assert_false(t.sites[first], "never where somebody has built")
	assert_eq(t.standing_sites().size(), there.size() - 1)
	assert_eq(t.stage(), "lane")
	var guest := _peer(c, 0, [90.0], bodies)
	guest.t.receive_state(t.state(), "")
	assert_eq(guest.t.standing_sites(), t.standing_sites())
	var said: int = a.told.size()
	for n in t.standing_sites().size():
		var id: String = t.standing_sites()[n]
		var p: StructurePlacer.Placement = there[id]
		var lamp := SilentValley.lamp_of(p)
		(bodies[1] as Node3D).global_position = Vector3(lamp)
		t.me = func() -> Vector3: return Vector3(lamp)
		assert_eq(Vector3i((t.goal() as Vector3).floor()), lamp, "the compass shows the nearest dark one")
		assert_true(Strings.has(t.goal_words()) and Strings.has(t.goal_words() + "_far"))
		var left := SilentValley.task_left(p, c.block_at)
		assert_eq(left > 0, id != "story/pillar", id)
		assert_eq(t.goals_at(Vector3(lamp)).lines.size(), 1 if id == "story/pillar" else 2)
		assert_true(c.world_edit(lamp, BlockLibrary.LANTERN).ok)
		t.tick()
		assert_eq(t.lit.has(id), left == 0, "a flame alone is not enough where something wants mending")
		for m in p.structure.markers_of("task"):
			for cell: Array in m.get("clear", []):
				c.world_edit(p.to_world(Vector3i(int(cell[0]), int(cell[1]), int(cell[2]))), TerrainGenerator.AIR)
			for cell: Array in m.get("fill", []):
				c.world_edit(p.to_world(Vector3i(int(cell[0]), int(cell[1]), int(cell[2]))), BlockLibrary.PLANKS)
		t.tick()
		assert_true(t.lit.has(id), id)
		t.tick()
		assert_false(t.homes.has(id), "nobody comes out of thin air")
		(bodies[1] as Node3D).global_position = Vector3(lamp) + Vector3(90, 0, 0)
		t.tick()
		assert_true(t.homes.has(id) and a.n.residents.has(id + ":home"))
		assert_eq(a.n.say_instead.call(1, id + ":home", "greet"), SilentValley.data().sites[id].first[0])
	assert_eq(a.told.size() - said, t.standing_sites().size() * 2, "each lamp, and each coming home, once")
	assert_eq(t.stage(), "all")
	assert_eq([t.goal(), t.goals_at(Vector3(t.valley.center.x, 40, t.valley.center.y))], [null, {}])
	guest.t.receive_state(t.state(), str(t.standing_sites()[0]) + ":home")
	assert_eq(guest.t.homes, t.homes)
	assert_eq(guest.told.size(), 1)
	assert_true(guest.n.residents.has(str(t.homes[0]) + ":home"))
	assert_eq(guest.t.healed().size(), t.lit.size())
	# Saved and loaded: nothing is built twice, and they are still home.
	var kept: Variant = JSON.parse_string(JSON.stringify(t.to_save()))
	var edits := c.edit_log.edit_count()
	var homes := t.homes.duplicate()
	_free(a)
	var again := _peer(c, 1, [91.0], bodies, kept)
	again.t.tick()
	assert_eq([c.edit_log.edit_count(), again.t.homes, again.t.stage(), again.told], [edits, homes, "all", []])
	assert_true(again.n.residents.has(str(homes[0]) + ":home"))
	_free(again)
	_free(guest)
	(bodies[1] as Node3D).free()
	c.free()


## S13-3: where nobody looks in, the Snuffer puts a lamp out again.
func test_lamps_nobody_visits_go_dark_again() -> void:
	var c := _controller()
	var time := [90.5]
	var bodies := {1: _body(Vector3(0, 40, 0))}
	var a := _peer(c, 1, time, bodies, {"city": _choice(), "letter": [5, 40, 5], "read": true, "lit": [], "due": 86.0})
	var t: StorySync = a.t
	var door := SilentValley.lamp_of(t.valley.doorstep)
	var lane := SilentValley.lamp_of(t.valley.lane)
	c.world_edit(door, BlockLibrary.LANTERN)
	c.world_edit(lane, BlockLibrary.LANTERN)
	for i in SilentValley.SITES.size() + 1:
		t.tick()
	assert_eq(t.lit, [SilentValley.DOORSTEP, SilentValley.LANE] as Array[String])
	var guest := _peer(c, 0, time, bodies)
	guest.t.receive_state(t.state(), "")
	time[0] = 120.95
	t.tick()
	assert_eq(t.lit.size(), 2, "never in a Peaceful world, or where nobody says how long")
	var days := [7.0]
	t.relapse_days = func() -> float: return days[0]
	t.seen[SilentValley.LANE] = 114.5
	t.tick()
	assert_eq(t.lit.size(), 2, "not before the days are over")
	(bodies[1] as Node3D).global_position = Vector3(lane) + Vector3(30, 0, 0)
	t.tick()
	assert_eq(t.seen[SilentValley.LANE], 120.95, "somebody has looked in")
	(bodies[1] as Node3D).global_position = Vector3(0, 40, 0)
	time[0] = 128.5
	t.tick()
	assert_eq(t.lit.size(), 2, "only by night")
	time[0] = 128.95
	t.tick()
	assert_eq(t.lit, [SilentValley.DOORSTEP] as Array[String], "and never Orsa's own")
	assert_eq(c.block_at(lane), TerrainGenerator.AIR)
	assert_eq(a.told[-1], Strings.t("story.told.out", {"lamp": Strings.t("heart.answer.lane")}))
	assert_eq(Vector3i((t.goal() as Vector3).floor()), lane, "the compass leads there")
	assert_eq(t.stage(), "lane", "what has happened has happened")
	assert_eq(t.line_for(1), SilentValley.data().out.first[0])
	guest.t.receive_state(t.state(), StorySync.OUT + SilentValley.LANE)
	assert_eq([guest.t.lit, guest.t.snuffed], [t.lit, t.snuffed])
	assert_eq(guest.told, [a.told[-1]])
	# Saved like that, and lit again: by a torch, and the lantern he took is back.
	var kept: Variant = JSON.parse_string(JSON.stringify(t.to_save()))
	_free(a)
	a = _peer(c, 1, time, bodies, kept)
	t = a.t
	assert_eq([t.lit.size(), t.snuffed.size()], [1, 1])
	c.world_edit(lane, BlockLibrary.TORCH)
	assert_eq(a.told, [Strings.t("story.told.again")])
	guest.t.receive_state(t.state(), StorySync.AGAIN + SilentValley.LANE)
	assert_true(guest.t.lit.has(SilentValley.LANE))
	t.relapse_days = func() -> float: return days[0]
	t.tick()
	assert_eq([c.block_at(lane), t.snuffed, t.lit.size()], [BlockLibrary.LANTERN, {}, 2])
	guest.t.receive_state(t.state(), "")
	assert_eq(guest.t.state(), t.state())
	# One a night, however long they were away.
	for i in SilentValley.SITES.size():
		t.tick()
	t.lit.append_array(t.standing_sites())
	for id: String in t.lit:
		t.seen[id] = 100.0
	time[0] = 140.95
	t.tick()
	t.tick()
	assert_eq(t.snuffed.size(), 1)
	time[0] = 141.95
	t.tick()
	assert_eq(t.snuffed.size(), 2)
	assert_eq(t.site_line(1, str(t.snuffed.keys()[0]) + ":home"), SilentValley.data().site_out.first[0])
	_free(a)
	_free(guest)
	(bodies[1] as Node3D).free()
	c.free()


func test_what_stands_beyond_the_lane() -> void:
	for id: String in SilentValley.SITES:
		var s := StructurePlacer.structure(id)
		assert_true(s != null and s.overlay, id)
		assert_eq(s.markers_of("lamp").size(), 1)
		assert_true(BuildingController.is_solid(s.block_at(s.markers_of("lamp")[0].pos + Vector3i.DOWN)), "a torch can stand there: " + id)
		assert_eq(s.markers_of("stand").size(), 2)
		for m in s.markers_of("stand"):
			assert_true(BlockLibrary.walk_through(s.block_at(m.pos)) and BlockLibrary.walk_through(s.block_at(m.pos + Vector3i.UP)), "room to stand at %s" % id)
			assert_true(BuildingController.is_solid(s.block_at(m.pos + Vector3i.DOWN)), "and ground: %s" % id)
		var who: Dictionary = SilentValley.data().sites[id]
		for line: String in who.first + who.then:
			assert_true(line.length() <= 180, "short enough to read: %s" % line)
		var name := id.get_file()
		for words: String in ["story.told." + name, "goal.title." + ("bridge_small" if name == "bridge" else name)]:
			assert_true(Strings.has(words), words)
		if name != "pillar":
			assert_true(Strings.has("goal.task." + name), name)
	assert_eq(SilenceView.tune_for(1), "valley_tune")
	assert_eq(SilenceView.tune_for(7), "valley_tune_4")
	for t: Array in SilenceView.TUNES:
		assert_true(ResourceLoader.exists("res://data/music/%s.res" % t[1]), t[1])
	assert_true(SilentValley.heal(7) > SilentValley.heal(1) and is_equal_approx(SilentValley.heal(1), SilentValley.HEAL))


func test_a_broken_save_starts_afresh() -> void:
	var c := _controller()
	for bad: Variant in [null, 5, {}, {"city": ["x"], "due": "soon"}, {"city": "h999999_4", "letter": [1, "a", 2], "lit": {}}]:
		var a := _peer(c, 1, [1.0], {}, bad)
		assert_eq(a.t.valley, {})
		a.t.tick()
		_free(a)
	c.free()


func test_the_silence() -> void:
	var look := {"fog_color": Color(0.7, 0.8, 0.9), "fog_density": 0.0035, "sun_energy": 1.0, "moon_energy": 0.0, "ambient": 1.0,
		"sky_top": Color.BLUE, "sky_horizon": Color.CYAN, "stars": 0.0}
	assert_eq(DayNight.with_silence(look, 0.0, 0.0), look, "outside nothing is different")
	var grey := DayNight.with_silence(look, 1.0, 1.0)
	var mended := DayNight.with_silence(look, 0.0, 1.0)
	assert_true(grey.fog_density > mended.fog_density and mended.fog_density > look.fog_density)
	assert_true(grey.sun_energy < mended.sun_energy)
	assert_true(SilenceView.bird().get_length() > 1.0)


func test_orsas_words() -> void:
	for part: String in ["out", "site_out"]:
		for line: String in SilentValley.data()[part].first + SilentValley.data()[part].then:
			assert_true(line.length() <= 180, "short enough to read: %s" % line)
	for what: String in ["out", "again"]:
		assert_true(Strings.has("story.told." + what))
	assert_eq([Difficulty.relapse_days("peaceful"), Difficulty.relapse_days("normal")], [0.0, 7.0])
	var orsa: Dictionary = SilentValley.data().orsa
	for stage: String in ["dark", "doorstep", "lane", "some", "all"]:
		assert_true((orsa[stage].first as Array).size() > 0 and (orsa[stage].then as Array).size() > 0)
		for line: String in orsa[stage].first + orsa[stage].then:
			assert_true(line.length() <= 180, "short enough to read: %s" % line)
	for what: String in ["letter", "read", "silence", "doorstep", "lane"]:
		assert_true(Strings.t("story.told.%s" % what) != "story.told.%s" % what)
	for i in StorySync.POST_NOTES:
		assert_true(Strings.t("story.post.%d" % i) != "story.post.%d" % i)


## S13-4: the nights when the Snuffer walks the valley for everybody to see (RaidSync; the rules: test_raid.gd).
func test_the_snuffer_walks_by_night() -> void:
	var time := [100.5]
	var bodies := {1: _body(Vector3(5000, 40, 0)), 7: _body(Vector3(5010, 40, 0))}
	var c := _controller()
	var a := _peer(c, 1, time, bodies, {"city": _choice(), "read": true, "letter": [3, 30, 3]})
	var t: StorySync = a.t
	c.world_edit(SilentValley.lamp_of(t.valley.doorstep), BlockLibrary.LANTERN)
	var lane := SilentValley.lamp_of(t.valley.lane)
	var r := RaidSync.new()
	c.inventories[7] = Inventory.new(c.registry)
	r.story = t
	r.building = c
	r.bodies = t.bodies
	var days := [0.0]
	r.raid_days = func() -> float: return days[0]
	r.id_for = func(peer: int) -> String: return "p%d" % peer
	r.accessories = AccessoryStore.new()
	var sent: Array = []
	r.transport = func(peer: int, m: StringName, args: Array) -> void: sent.append([peer, m, args])
	var told: Array = []
	r.told.connect(func(what: String) -> void: told.append(what))
	var gifts: Array = []
	r.prize.connect(func(first: bool, full: bool) -> void: gifts.append([first, full]))
	host.add_child(r)
	r.set_physics_process(false)
	time[0] = 120.95
	(bodies[1] as Node3D).global_position = Vector3(lane) + Vector3(30, 1, 0)
	r.tick()
	assert_true(r.raid == null and told.is_empty(), "never where nobody says how often")
	days[0] = 3.0
	r.tick()
	assert_true(r.raid == null, "Orsa's lamp is not for him")
	c.world_edit(lane, BlockLibrary.LANTERN)
	assert_true(t.lit.has(SilentValley.LANE))
	(bodies[1] as Node3D).global_position = Vector3(5000, 40, 0)
	time[0] = 121.8
	r.tick()
	r.tick()
	assert_eq(told, ["dusk"], "told once, at dusk")
	time[0] = 121.95
	r.tick()
	assert_true(r.raid == null, "nobody is there to see him: it costs nothing")
	(bodies[1] as Node3D).global_position = Vector3(lane) + Vector3(26, 1, 0)
	(bodies[7] as Node3D).global_position = Vector3(lane) + Vector3(27, 1, 0)
	r.tick()
	assert_true(r.raid != null and told == ["dusk", "out"])
	if r.raid == null:
		return
	assert_eq([r.raid.id, r.goal(Vector3(lane)) != null, r.goals_at(Vector3(lane)).lines.size()], [SilentValley.LANE, true, 3])
	# On the real land of the seed he gets there; the guest sees him; and they throw him back until he runs.
	(bodies[1] as Node3D).global_position = Vector3(lane) + Vector3(1.5, 0, 0)
	(bodies[7] as Node3D).global_position = Vector3(lane) + Vector3(0, 0, 1.5)
	c.inventories[1].add("stone", 100000)
	var ms := Time.get_ticks_usec()
	var steps := 0
	while r.raid != null and steps < 3000:
		steps += 1
		r.handle_flare(1 if steps % 2 == 0 else 7)
		r.step(0.1)
	print("[raid] on the land: %d steps, %.2f ms each" % [steps, (Time.get_ticks_usec() - ms) / 1000.0 / steps])
	assert_eq(told[-1], "driven", str(told))
	assert_eq(c.block_at(lane), BlockLibrary.LANTERN, "the lamp still burns")
	assert_eq(r.accessories.owned("p1"), [RaidSync.KEEPSAKE] as Array[String])
	assert_eq(gifts, [[true, true]], "a full pack")
	assert_eq(c.inventories[1].count("iron_ingot"), 0)
	c.inventories[1].remove("stone", c.inventories[1].count("stone"))
	r.tick()
	assert_true(sent.any(func(m: Array) -> bool: return m[1] == &"raid_state" and m[0] == 7))
	assert_true(sent.any(func(m: Array) -> bool: return m[1] == &"raid_prize" and m[0] == 7))
	assert_true(c.inventories[1].count("iron_ingot") >= 2)
	# The guest's own side.
	var g := RaidSync.new()
	g.is_host = false
	host.add_child(g)
	g.set_physics_process(false)
	var states := sent.filter(func(m: Array) -> bool: return m[1] == &"raid_state")
	g.receive_state(states[0][2][0])
	assert_true(g.raid != null and g.goal(Vector3(lane)) != null)
	g.receive_state("no")
	assert_true(g.raid != null)
	g.receive_state(states[-1][2][0])
	assert_true(g.raid == null, "gone")
	g.free()
	# Not the next night, but in three days; and if they only look on, the lamp goes out.
	time[0] = 122.95
	r.tick()
	assert_true(r.raid == null)
	time[0] = 124.95
	(bodies[1] as Node3D).global_position = Vector3(lane) + Vector3(30, 1, 0)
	(bodies[7] as Node3D).global_position = Vector3(lane) + Vector3(31, 1, 0)
	r.tick()
	assert_true(r.raid != null)
	steps = 0
	while r.raid != null and steps < 1500:
		steps += 1
		r.step(0.1)
	assert_eq([told[-1], c.block_at(lane), t.snuffed.size()], ["out", TerrainGenerator.AIR, 1])
	assert_eq(a.told[-1], Strings.t("story.told.taken", {"lamp": Strings.t("heart.answer.lane")}))
	assert_near(float(t.to_save().last_raid), 124.95, 0.01)
	r.free()
	_free(a)
