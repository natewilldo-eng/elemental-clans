extends "res://tests/base_test.gd"
## S14-1: the Bell Thief: the rules of the chase (BellChase), and the host bringing him to a village (ThiefSync).

const DT := 0.05
const MID := Vector3(100.5, 40, 100.5)


## A square with four homes round it, their ridges seven blocks up; players run round them.
func _chase(people: Dictionary) -> BellChase:
	var c := BellChase.new()
	c.floor_at = func(_at: Vector3, _reach: int) -> float: return 40.0
	var roofs: Array[Vector3] = []
	var spots: Array[Vector3] = []
	for s: Vector2i in Villages.SIDES:
		roofs.append(MID + Vector3(s.x * 13, 8, s.y * 13))
		spots.append(MID + Vector3(s.x * 8 + s.y * 3, 0, s.y * 8 + s.x * 3))
	c.begin("v", MID, roofs, spots, people)
	return c


## Players of ordinary skill: they run at 6.8, see what happens half a second late, and click a few times a second.
func _play(c: BellChase, people: Dictionary, most: float, tries := true) -> float:
	var t := 0.0
	var seen: Array = []
	var click := {}
	while not c.gone and t < most:
		t += DT
		seen.append([c.pos, c.act, c.fallen.duplicate(), c.bells.duplicate(), c.target])
		var s: Array = seen[maxi(seen.size() - 10, 0)]
		var k := 0
		for peer: int in people:
			var to: Vector3 = s[0]
			var loose: int = (s[3] as Array).find(BellChase.LOOSE)
			if loose >= 0 and k % 2 == 0:
				to = s[2][loose]
			elif s[1] in ["perch", "leap"]:
				to = MID.lerp(c.spots[s[4]], 0.55) if k == 0 else c.spots[(k * 2) % 4]
			k += 1
			if tries:
				people[peer] = (people[peer] as Vector3).move_toward(Vector3(to.x, 40, to.z), 6.8 * DT)
				click[peer] = float(click.get(peer, 0.0)) - DT
				if click[peer] <= 0.0:
					click[peer] = 0.3
					if not c.grab(peer, people[peer]):
						for i in BellChase.BIRDS:
							if c.beaks[i] >= 0 and c.swat(peer, i, people[peer]):
								break
		c.step(DT, people)
	return t


func test_he_gets_away_where_nobody_does_anything() -> void:
	var people := {1: MID}
	var c := _chase(people)
	var t := _play(c, people, 200.0, false)
	assert_eq(c.over, "gone")
	assert_eq(c.in_sack(), 4)
	assert_true(t > 20.0 and t < 60.0, str(t))


func test_players_catch_him() -> void:
	for n: int in [1, 2, 4]:
		for hard: float in [0.85, 1.0, 1.2]:
			var people := {}
			for i in n:
				people[i + 1] = MID + Vector3(i, 0, 2)
			var c := _chase(people)
			c.hard = hard
			var t := _play(c, people, 320.0)
			print("[thief] %d players, hard %s: %s after %.0f s, saved %d, pushed %d, nerve %d" % [n, hard, c.over, t, c.saved.size(), c.hits.size(), c.nerve])
			assert_eq(c.over, "driven", "%d players, hard %s" % [n, hard])
			assert_true(t > 12.0 and t < 200.0, str(t))
			assert_eq(c.bells.count(BellChase.HUNG), 4, "every bell is back")


func test_a_bell_falls_and_a_magpie_fetches_it() -> void:
	var c := _chase({1: MID})
	c.pos = MID
	c.bells[2] = BellChase.SACK
	c._do("dash")
	assert_false(c.grab(1, MID + Vector3(9, 0, 0)))
	assert_false(c.grab(1, MID + Vector3(0, 6, 0)), "not from under a roof")
	assert_true(c.grab(1, MID + Vector3(1, 0, 0)))
	assert_eq([c.bells[2], c.nerve, c.act], [BellChase.LOOSE, 4, "caught"])
	assert_false(c.grab(1, c.pos), "he has only just got loose")
	for i in 200:
		c.step(DT, {})
		if c.bells[2] == BellChase.CARRIED:
			break
	assert_eq(c.bells[2], BellChase.CARRIED)
	var bird := c.beaks.find(2)
	assert_true(c.swat(1, bird, c.birds[bird] - Vector3(0, 1, 0)))
	assert_eq(c.bells[2], BellChase.LOOSE)
	assert_false(c.swat(1, bird, c.birds[bird]), "it keeps away for a while")
	assert_false(c.swat(1, 9, MID))
	for i in 8:
		c.step(DT, {1: c.fallen[2]})
	assert_eq([c.bells[2], c.saved], [BellChase.HUNG, [[1, 2]]])


func test_on_a_roof_he_is_wary() -> void:
	var c := _chase({1: MID})
	var was := c.target
	var by := c.roofs[was]
	c.step(DT, {1: by + Vector3(1, 0, 0)})
	assert_true(c.can_grab(by + Vector3(1, 0, 0)), "a quick one gets him")
	for i in 12:
		c.step(DT, {1: by + Vector3(1, 0, 0)})
	assert_eq(c.act, "leap")
	assert_true(c.target != was)


func test_the_state_travels_whole_or_not_at_all() -> void:
	var c := _chase({1: MID})
	for i in 90:
		c.step(DT, {1: MID})
	var g := BellChase.new()
	assert_true(g.take(bytes_to_var(var_to_bytes(c.state()))))
	assert_eq(g.state(), c.state())
	for bad: Variant in [null, [], [1, 2], c.state().slice(1)]:
		assert_false(g.take(bad))
	for k in c.state().size():
		var d := c.state()
		d[k] = {"x": 1}
		assert_false(g.take(d), "entry %d" % k)
	var d := c.state()
	d[10] = PackedInt32Array([0, 0, 9, 0])
	assert_false(g.take(d))
	assert_eq(g.state(), c.state())


# --- In a village of the world --------------------------------------------------------------------



func test_every_kind_of_village_has_roofs_and_walls_for_it() -> void:
	for biome: String in ["meadow", "highlands", "ruinwood", "coast"]:
		for at: Vector2i in [Vector2i(300, 300), Vector2i(-811, 1290)]:
			var s := Villages.build(12345, {"biome": biome, "center": at, "id": "v"})
			var origin := Vector3i(at.x, 40, at.y)
			var corner := origin - Vector3i(Villages.MID, 0, Villages.MID)
			var block := func(cell: Vector3i) -> int:
				return int(s.blocks.get(cell - corner, TerrainGenerator.STONE if cell.y <= 40 else TerrainGenerator.AIR))
			var l := ThiefSync.layout(block, origin)
			for i in 4:
				assert_true((l.roofs[i] as Vector3).y >= 46.0, "%s roof %d: %s" % [biome, i, l.roofs[i]])
				assert_eq((l.spots[i] as Vector3).y, 41.0)
				var hook: Vector3 = l.hooks[i][0]
				assert_true(BuildingController.is_solid(block.call(Vector3i((hook - (l.hooks[i][1] as Vector3) * 0.3).floor()))), "%s: bell %d hangs on a wall" % [biome, i])
				assert_true(hook.distance_to(l.spots[i]) < 3.6)


func _sync(sent: Array, awake: Dictionary, bodies: Dictionary, time: Array) -> ThiefSync:
	var t := ThiefSync.new()
	t.building = BuildingController.new()
	host.add_child(t.building)
	var reg := ItemRegistry.load_file()
	t.building.setup(12345, reg, Inventory.new(reg))
	for peer: int in bodies:
		t.building.inventories[peer] = Inventory.new(t.building.registry)
	t.awake = func() -> Dictionary: return awake
	t.bodies = func() -> Dictionary: return bodies
	t.now = func() -> float: return time[0]
	t.thief_days = func() -> float: return 3.0
	t.transport = func(peer: int, m: StringName, args: Array) -> void: sent.append([peer, m, args])
	host.add_child(t)
	t.set_physics_process(false)
	return t


func test_his_nights() -> void:
	var y := TerrainGenerator.height_at(12345, 300, 300)
	var awake := {"v": {"origin": Vector3i(300, y, 300)}}
	var bodies := {}
	for peer: int in [1, 7]:
		bodies[peer] = Node3D.new()
		host.add_child(bodies[peer])
		(bodies[peer] as Node3D).global_position = Vector3(900, y, 300)
	var sent: Array = []
	var time := [50.95]
	var t := _sync(sent, awake, bodies, time)
	var told: Array = []
	t.told.connect(func(what: String) -> void: told.append(what))
	var gifts: Array = []
	t.prize.connect(func(bell: bool, full: bool) -> void: gifts.append([bell, full]))
	t.tick()
	assert_true(t.chase == null and told.is_empty(), "nobody is in the village")
	for peer: int in bodies:
		(bodies[peer] as Node3D).global_position = Vector3(302, y, 300)
	time[0] = 51.82
	t.tick()
	t.tick()
	assert_eq(told, ["dusk"])
	time[0] = 51.9
	t.busy = func() -> bool: return true
	t.tick()
	assert_true(t.chase == null)
	t.busy = Callable()
	t.tick()
	assert_eq(told, ["dusk", "out"])
	assert_true(t.goal(Vector3(300, y, 300)) != null and t.goals_at(Vector3(300, y, 300)).lines.size() == 2)
	t.building.inventories[7].add("stone", 100000)
	var steps := 0
	while t.chase != null and steps < 3000:
		steps += 1
		for peer: int in bodies:
			(bodies[peer] as Node3D).global_position = t.chase.pos + Vector3(0.5, 0, 0)
		t.handle_grab(1 if t.chase.nerve % 2 == 1 else 7)
		t.step(0.1)
	assert_eq(told[-1], "driven")
	assert_eq(gifts.size(), 1)
	assert_eq([t.building.inventories[1].count(ThiefSync.BELL), t.building.inventories[1].count("iron_ingot"), t.building.inventories[7].count("iron_ingot")], [1, 2, 0])
	assert_true(sent.any(func(m: Array) -> bool: return m[1] == &"thief_prize" and m[0] == 7 and m[2] == [true, true]))
	t.building.inventories[7].remove("stone", 100000)
	t.building.inventories[7].remove("stone", t.building.inventories[7].count("stone"))
	t.tick()
	assert_eq(t.building.inventories[7].count(ThiefSync.BELL), 1, "it has waited for room")
	assert_true(t.chase == null, "not again tonight")
	var copy := ThiefSync.new()
	copy.load_saved(JSON.parse_string(JSON.stringify(t.to_save())))
	assert_near(copy.last, 51.9, 0.001)
	copy.load_saved("no")
	copy.load_saved({"last": "x"})
	assert_near(copy.last, 51.9, 0.001)
	# If he gets away he is back the next night; and a guest sees him go.
	time[0] = 54.9
	for peer: int in bodies:
		(bodies[peer] as Node3D).global_position = Vector3(300, y + 1, 300)
	t.tick()
	steps = 0
	while t.chase != null and steps < 3000:
		steps += 1
		t.step(0.1)
	assert_eq(told[-1], "gone")
	assert_near(t.last, 52.9, 0.001)
	copy.is_host = false
	var states := sent.filter(func(m: Array) -> bool: return m[1] == &"thief_state")
	copy.receive_state(states[2][2][0])
	assert_true(copy.chase != null)
	copy.receive_state([1])
	assert_true(copy.chase != null)
	copy.receive_state(states[-1][2][0])
	assert_true(copy.chase == null)
	copy.free()
	t.building.free()
	t.free()
	for peer: int in bodies:
		(bodies[peer] as Node3D).free()
