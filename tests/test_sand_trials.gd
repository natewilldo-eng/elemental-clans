extends "res://tests/base_test.gd"
## S27-2: the three places to solve in Sandhallow: where everything is, the watchers, the filling hall, the run before the storm (sailed here by a simple
## helmsman), the lid of the spring, how it is saved and sent; the sand skiff; and the creatures of the sand.

const SEED := 12345
const AIR := TerrainGenerator.AIR


class Body extends Node3D:
	pass


func _in18(what: Callable) -> void:
	var before := TerrainGenerator.version
	TerrainGenerator.use_version(18)
	what.call()
	TerrainGenerator.version = before


func _land(s: int) -> Callable:
	var columns := {}
	return func(cell: Vector3i) -> int:
		var at := Vector2i(cell.x, cell.z)
		if not columns.has(at):
			columns[at] = TerrainGenerator.column_at(s, at.x, at.y)
		return TerrainGenerator.block_in_column(columns[at], cell.x, cell.y, cell.z)


func _rig() -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	var k := SkiffSync.new()
	k.transport = func(_p: int, _m: StringName, _a: Array) -> void: pass
	k.setup(c, 1)
	host.add_child(k)
	k.set_process(false)
	k.set_physics_process(false)
	var d := DuneSync.new()
	host.add_child(d)
	d.set_process(false)
	d.set_physics_process(false)
	var b := Body.new()
	host.add_child(b)
	c.inventories[2] = Inventory.new(reg)
	var far := Body.new()
	host.add_child(far)
	var people := {1: b, 2: far}
	var said: Array = []
	var sent: Array = []
	d.skiffs = k
	d.bodies = func() -> Dictionary: return people
	d.seconds = func() -> float: return 5.0
	d.told.connect(func(w: String) -> void: said.append(w))
	d.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	d.setup(c, SEED, 1)
	far.global_position = Vector3(0, 40, 0)
	return {"building": c, "sync": d, "skiffs": k, "me": b, "other": far, "said": said, "sent": sent}


func _done(r: Dictionary) -> void:
	for n: Node in [r.sync, r.skiffs, r.me, r.other, r.building]:
		n.queue_free()


func test_everything_has_its_place() -> void:
	_in18(func() -> void:
		for s: int in [SEED, 7, 99]:
			var look := _land(s)
			for i in SandTrials.PARTS:
				var at := Vector3i(SandTrials.part(s, i).floor())
				assert_true(SandTrials.part(s, i) != Vector3.INF, "part %d, seed %d" % [i, s])
				assert_eq([BuildingController.is_solid(look.call(at)), BuildingController.is_solid(look.call(at + Vector3i.UP)), BuildingController.is_solid(look.call(at + Vector3i.DOWN))], [false, false, true], "part %d lies on the ground, seed %d" % [i, s])
			for at in Sandhallow.watchers(s):
				var c := Vector3i(at.floor())
				assert_eq([look.call(c), look.call(c + Vector3i.UP), look.call(c + Vector3i(0, 4, 0))], [TerrainGenerator.SAND, TerrainGenerator.SAND, AIR], "up to the neck in sand, %s, seed %d" % [at, s])
				assert_eq(look.call(c + Vector3i.DOWN), TerrainGenerator.CARVED_SAND)
			for i in SandTrials.BARS:
				var n := Vector3i(Sandhallow.niche(s, i).floor())
				var in_to := Vector3i(Sandhallow.niche_way(i).x, 0, Sandhallow.niche_way(i).y)
				for y in 3:
					assert_eq([look.call(n + Vector3i(0, y, 0)), look.call(n - in_to + Vector3i(0, y, 0)), look.call(n - in_to * 2 + Vector3i(0, y, 0))], [AIR, AIR, AIR], "alcove %d is open, seed %d" % [i, s])
				assert_true(BuildingController.is_solid(look.call(n + in_to)) and BuildingController.is_solid(look.call(n + Vector3i.DOWN)))
			var h := Vector3i(SandTrials.hall(s).floor())
			for y in Sandhallow.HALL_HIGH - 1:
				assert_eq(look.call(h + Vector3i(3, y, 3)), AIR, "nothing in the way in the hall")
			for i in SandTrials.gates():
				var g := Vector3i(SandTrials.gate(s, i).floor())
				assert_eq([look.call(g), look.call(g + Vector3i.UP)], [AIR, AIR], "gate %d stands free, seed %d" % [i, s])
				assert_eq(SandTrials.at_trial(s, SandTrials.gate(s, i)), SandTrials.RUN)
			assert_eq([SandTrials.at_trial(s, SandTrials.hall(s)), SandTrials.at_trial(s, Sandhallow.watchers(s)[4])], [SandTrials.HALL, SandTrials.WATCH]))


func test_watchers_are_freed_turned_and_look_at_one_another() -> void:
	_in18(func() -> void:
		var r := _rig()
		var d: DuneSync = r.sync
		for i in SandTrials.WATCHERS:
			assert_false(SandTrials.met(SEED, d.faces, i), "none stands right at first")
			assert_eq(SandTrials.partner(SandTrials.partner(i)), i)
			var to := (Sandhallow.watchers(SEED)[SandTrials.partner(i)] - Sandhallow.watchers(SEED)[i]) * Vector3(1, 0, 1)
			assert_true(SandTrials.looks(SEED, SandTrials.goal(SEED, i)).angle_to(to) < 0.06, "one of its eight ways is just right")
		var me: Node3D = r.me
		me.global_position = Sandhallow.watchers(SEED)[0] + Vector3(1.5, 3, 0)
		assert_eq(d.handle_use(1, "watcher0"), "buried")
		assert_eq(d.handle_use(2, "watcher0"), "too_far")
		for i in SandTrials.WATCHERS:
			var at := Vector3i(Sandhallow.watchers(SEED)[i].floor())
			for x in range(-1, 2):
				for z in range(-1, 2):
					for y in 3:
						(r.building as BuildingController).world_edit(at + Vector3i(x, y, z), AIR)
			assert_true(d.is_free(i))
			me.global_position = Vector3(at) + Vector3(1.6, 0, 0.5)
			var turns := 0
			while d.in_use("watcher%d" % i) and turns < SandTrials.WAYS and d.faces[i] != SandTrials.goal(SEED, i):
				assert_eq(d.handle_use(1, "watcher%d" % i), "")
				turns += 1
			if i == 2:
				assert_true(d.kept().is_empty(), "no pair yet")
			if i == 3:
				assert_eq(d.kept().size(), 2, "the first pair: no storm covers it again")
				assert_false(d.in_use("watcher3"))
		assert_true(d.won.has(SandTrials.WATCH))
		assert_true(r.building.inventories[1].count("light_shard") > 0, "with thanks")
		_done(r))


func test_a_storm_leaves_the_pairs_alone() -> void:
	_in18(func() -> void:
		var at := Sandhallow.watchers(SEED)[0]
		var cell := Vector3i(at.floor())
		var was := func(_c: Vector3i) -> int: return TerrainGenerator.SAND
		assert_eq(Sandstorm.covers({cell: AIR}, was).size(), 1)
		var keep: Array[Vector3] = [at]
		assert_eq(Sandstorm.covers({cell: AIR, cell + Vector3i(20, 0, 0): AIR}, was, keep), [cell + Vector3i(20, 0, 0)] as Array[Vector3i]))


func test_the_hall_fills_and_carries_one_up() -> void:
	_in18(func() -> void:
		var r := _rig()
		var d: DuneSync = r.sync
		var me: Node3D = r.me
		var mid := SandTrials.hall(SEED)
		me.global_position = mid + Vector3(1, 0, 1)
		assert_eq(d.handle_use(1, "bar0"), "too_far")
		assert_eq(d.handle_use(1, "sand"), "")
		assert_eq(d.handle_use(1, "sand"), "done", "once is enough")
		# Nobody pulls: it runs out again.
		var t := 0.0
		while d.flow >= 0.0 and t < 60.0:
			d.step(0.1)
			t += 0.1
			me.global_position.y = mid.y + d.sand
		assert_true(t > 8.0 and t < 20.0, "%f" % t)
		assert_true(r.said.has("late"))
		while d.flow != 0.0 and t < 90.0:
			d.step(0.1)
			t += 0.1
		assert_eq([d.sand, d.bars], [0.0, 0])
		# Every bar in its time.
		me.global_position = mid + Vector3(1, 0, 1)
		assert_eq(d.handle_use(1, "sand"), "")
		var goes := 0.0
		for i in SandTrials.BARS:
			me.global_position = mid + Vector3(0, d.sand, 0)
			while not SandTrials.can_pull(i, d.sand):
				d.step(0.1)
				goes += 0.1
				assert_true(goes < 60.0)
				if goes >= 60.0:
					return
			if i == 1:
				assert_eq(d.handle_use(1, "bar1"), "too_far")
			me.global_position = Sandhallow.niche(SEED, i)
			assert_eq(d.handle_use(1, "bar%d" % i), "", "bar %d" % i)
		while not d.won.has(SandTrials.HALL) and goes < 90.0:
			me.global_position = mid + Vector3(0, d.sand, 0)
			d.step(0.1)
			goes += 0.1
		assert_true(d.won.has(SandTrials.HALL))
		assert_true(goes > 20.0 and goes < 50.0, "%f seconds up" % goes)
		# Whoever leaves stops it.
		var q := _rig()
		q.me.global_position = mid
		q.sync.handle_use(1, "sand")
		q.me.global_position = mid + Vector3(40, 0, 0)
		for k in 200:
			q.sync.step(0.1)
		assert_eq([q.sync.sand, q.sync.flow], [0.0, 0.0])
		_done(q)
		_done(r))


## A helmsman who steers for a point a little ahead on the run.
func _sail(d: DuneSync, k: SkiffSync, late: float) -> Dictionary:
	var b: BoatSync.Boat = k.boats.values()[0]
	var t := 0.0
	var out := {"caught": false, "fell": 0.0, "top": 0.0}
	b.seats[0] = 1
	var gate := 0
	while t < 60.0 and not d.won.has(SandTrials.RUN):
		gate = maxi(d.next_gate, 0)
		var far := SandTrials.along_run(SEED, b.motion.pos)
		var g := SandTrials.gate(SEED, gate)
		var left := (SandTrials.gate_turn(gate) - Sandhallow.RUN_FROM) * Sandhallow.RUN - far
		var u := clampf(8.0 / maxf(left, 8.0), 0.0, 1.0)
		var here := Vector2(b.motion.pos.x, b.motion.pos.z) - Sandhallow.center(SEED)
		var aside := lerpf(here.length(), Vector2(g.x, g.z).distance_to(Sandhallow.center(SEED)), u) - Sandhallow.RUN
		var to := Sandhallow.run_at(SEED, Sandhallow.RUN_FROM + (far + 8.0) / Sandhallow.RUN, aside) - b.motion.pos
		var err := angle_difference(b.motion.yaw, atan2(-to.x, -to.z))
		k.take_keys(1, 1.0 if t > late else 0.0, clampf(-err * 2.5, -1.0, 1.0))
		k.tick(1.0 / 30.0)
		d.step(1.0 / 30.0)
		t += 1.0 / 30.0
		out.top = maxf(out.top, b.motion.speed)
		if OS.has_environment("SAIL") and int(t * 30.0) % 15 == 0:
			print("[sail] t %.1f far %.0f aside %.1f speed %.1f y %.1f gate %d storm %.0f %s" % [t, far, here.length() - Sandhallow.RUN, b.motion.speed, b.motion.pos.y, d.next_gate, d.storm, b.motion.stopped_by])
	out["t"] = t
	return out


func test_the_run_is_won_before_the_storm_by_who_sails_well() -> void:
	_in18(func() -> void:
		var r := _rig()
		var d: DuneSync = r.sync
		var k: SkiffSync = r.skiffs
		var me: Node3D = r.me
		me.global_position = SandTrials.wreck(SEED)
		assert_eq(d.handle_use(1, "wreck"), "no_parts")
		for i in SandTrials.PARTS:
			me.global_position = SandTrials.part(SEED, i)
			assert_eq(d.handle_use(1, "part%d" % i), "")
			assert_eq(d.handle_use(1, "part%d" % i), "done")
		me.global_position = SandTrials.wreck(SEED)
		assert_eq(d.handle_use(1, "wreck"), "", "mended")
		assert_eq(k.boats.size(), 1)
		assert_eq(d.handle_use(1, "wreck"), "stands", "one is enough")
		me.global_position = SandTrials.stand(SEED)
		var out := _sail(d, k, 0.0)
		assert_true(d.won.has(SandTrials.RUN), "%s" % out)
		assert_false(r.said.has("caught") or r.said.has("fell"), "at the first try: %s %s" % [out, r.said])
		_done(r))


func test_who_dawdles_is_caught_and_stands_at_the_start_again() -> void:
	_in18(func() -> void:
		var r := _rig()
		var d: DuneSync = r.sync
		var k: SkiffSync = r.skiffs
		r.me.global_position = SandTrials.stand(SEED)
		for i in 3:
			d.parts[i] = true
		d.mended = true
		r.me.global_position = SandTrials.wreck(SEED)
		assert_eq(d.handle_use(1, "wreck"), "", "another is brought")
		var b: BoatSync.Boat = k.boats.values()[0]
		b.seats[0] = 1
		b.motion.place(SandTrials.gate(SEED, 0), SandTrials.stand_yaw(SEED))
		b.motion.speed = 3.0
		d.step(0.1)
		assert_eq(d.next_gate, 1)
		assert_false(d.is_wild(SandTrials.gate(SEED, 2)), "nothing comes up on the run meanwhile")
		b.motion.speed = 0.0
		for i in 120:
			d.step(0.1)
		assert_true(r.said.has("caught") and d.next_gate < 0)
		assert_true(b.motion.pos.distance_to(SandTrials.stand(SEED)) < 3.0 and b.seats[0] == 1, "with who sits in it")
		# Down in a canyon.
		b.motion.place(SandTrials.gate(SEED, 0), SandTrials.stand_yaw(SEED))
		b.motion.speed = 3.0
		d.step(0.1)
		var gap := Sandhallow.run_at(SEED, 3.95)
		assert_true(SandTrials.fallen(gap), "%s is deep" % gap)
		b.motion.place(gap, 0.0)
		for i in 15:
			d.step(0.1)
		assert_true(r.said.has("fell"))
		_done(r))


func test_the_lid_wants_all_three_keys() -> void:
	_in18(func() -> void:
		var r := _rig()
		var d: DuneSync = r.sync
		r.me.global_position = SandTrials.lid(SEED) + Vector3(2, -1, 0)
		assert_eq(d.handle_use(1, "lid"), "no_keys")
		for i in SandTrials.COUNT:
			d.win(i)
		assert_eq(d.goals_at(r.me.global_position).lines.size(), 1)
		assert_eq(d.handle_use(1, "lid"), "")
		assert_true(d.ready_now)
		assert_eq(d.handle_use(1, "lid"), "done")
		_done(r))


func test_it_is_saved_and_sent_and_nonsense_does_nothing() -> void:
	_in18(func() -> void:
		var r := _rig()
		var d: DuneSync = r.sync
		d.faces[0] = 7
		d.faces[1] = 7
		d.parts[1] = true
		d.win(SandTrials.HALL)
		var again := _rig()
		again.sync.receive(JSON.parse_string(JSON.stringify(d.to_save())), false)
		assert_eq(again.sync.state(), d.state())
		for bad: Variant in [null, [], {"won": "x", "faces": [1, 2]}, {"faces": [9, 9, 9, 9, 9, 9], "parts": [77], "mended": true, "ready": true}]:
			again.sync.receive(bad, false)
		assert_eq(again.sync.state(), d.state())
		assert_true(d.receive_live([3.5, 0.6, 1, 2, -4.0]))
		assert_eq([d.bars, d.next_gate], [1, 2])
		for bad: Variant in [null, [], [1.0, 1.0, 9, 1, 1.0], [NAN, 1.0, 1, 1, 1.0], [1.0, 1.0, 1, 99, 1.0], ["a", 1.0, 1, 1, 1.0]]:
			assert_false(d.receive_live(bad))
		for bad: Variant in [null, 7, "", "watcher9", "bar7", "part8", "nothing"]:
			assert_eq(d.handle_use(1, bad), "malformed", "%s" % bad)
		assert_eq(WorldSave.migrate({"format_version": 63}).envelope.sand, {})
		assert_eq(WorldSave.migrate({"format_version": 63}).envelope.skiffs, [])
		_done(r)
		_done(again))


func test_everything_has_words() -> void:
	for what: String in ["pack", "buried", "pour", "late", "swept", "part_0", "part_1", "part_2", "no_parts", "no_room", "stands", "mended", "run", "caught", "fell", "no_keys", "ready", "full", "won_0", "won_1", "won_2", "all"]:
		assert_true(Strings.has("ui.dune.%s" % what), what)
	for what: String in ["watcher", "buried", "sand", "bar", "part", "wreck", "again", "lid", "lid_shut"]:
		assert_true(Strings.has("dune.hint.%s" % what), what)
	for k: String in SkiffSync.TOLD.values() + ["skiff.hint", "compass.skiff", "compass.skiff_far"]:
		assert_true(Strings.has(k), k)
	assert_eq(BoatSync.EVENTS.keys().filter(func(k: String) -> bool: return not SkiffSync.TOLD.has(k)), [])
	assert_true(ItemIcons.image_for(SkiffSync.SKIFF, ItemRegistry.load_file()) != null)


# --- The skiff ----------------------------------------------------------------------------------

func test_a_skiff_sails_on_sand_and_crawls_on_grass() -> void:
	var far := {}
	for id: int in [TerrainGenerator.SAND, TerrainGenerator.SNOW, TerrainGenerator.GRASS]:
		var m := SkiffMotion.new(func(c: Vector3i) -> int: return id if c.y <= 30 else AIR)
		m.ridden = true
		m.place(Vector3(0.5, 31, 0.5), 0.0)
		for k in 100:
			m.step(0.05, 1.0, 0.0)
		far[id] = Vector2(m.pos.x, m.pos.z).length()
	assert_true(far[TerrainGenerator.SAND] > 45.0 and far[TerrainGenerator.SNOW] > 45.0, "%s" % far)
	assert_true(far[TerrainGenerator.GRASS] < 12.0, "%s" % far)


# --- The creatures ------------------------------------------------------------------------------

func _fight() -> CrystalFight:
	var f := CrystalFight.new()
	f.rng.seed = 4
	f.floor_at = func(_at: Vector3, _r: int) -> float: return 0.0
	f.sandy = func(at: Vector3) -> bool: return at.x < 20.0  # (stone beyond)
	return f


func test_a_delver_comes_up_under_ones_feet_and_lies_open() -> void:
	var f := _fight()
	var it: CrystalFight.Foe = f.foes[f.rise(SandFoes.DELVER, Vector3(-9, 0, 0))]
	assert_true(f.events.is_empty(), "nobody hears it come")
	var struck := false
	for k in 100:
		f.step(0.05, {1: Vector3.ZERO}, {1: Vector3.FORWARD})
		if it.act == "tunnel":
			assert_eq(f.swing(1, it.pos + Vector3(0, 1.5, 1), Vector3(0, -0.8, -0.6).normalized(), false) > 0, false, "under the sand nothing reaches it")
			f.hands_of(1).swing_wait = 0.0
		struck = struck or not f.hits.is_empty()
		if struck:
			break
	assert_true(struck, "thrown into the air")
	assert_eq(f.hits[0][2], SandFoes.DELVER)
	assert_true(CrystalFight.num(SandFoes.DELVER, "lift") > 12.0)
	for k in 30:
		f.step(0.05, {1: Vector3.ZERO}, {1: Vector3.FORWARD})
	assert_eq(it.act, "reel")
	assert_eq(f.swing(1, it.pos + Vector3(0, 1.5, 1.2), Vector3(0, -0.5, -1).normalized(), true), 1, "now it can be struck")
	# Whoever keeps going is not there any more when it bursts out.
	var g := _fight()
	g.rise(SandFoes.DELVER, Vector3(-9, 0, 0))
	for k in 300:
		g.step(0.05, {1: Vector3(-30.0 + k * 0.05 * 5.5, 0, 0)}, {1: Vector3.FORWARD})
		if k * 0.05 * 5.5 > 48.0:
			break
	assert_true(g.hits.is_empty(), "%s" % [g.hits])


func test_on_stone_one_is_safe_and_the_fan_lays_it_bare() -> void:
	var f := _fight()
	var it: CrystalFight.Foe = f.foes[f.rise(SandFoes.DELVER, Vector3(12, 0, 0))]
	for k in 200:
		f.step(0.05, {1: Vector3(25, 0, 0)}, {1: Vector3.FORWARD})
		assert_true(it.pos.x < 20.2)
		if it.pos.x >= 20.2:
			break
	assert_true(f.hits.is_empty(), "it cannot get there")
	assert_eq(it.act, "tunnel")
	assert_eq(SandFoes.puff(f, it.pos + Vector3(8, 0, 0), Vector3(25, 1, 0)), 0)
	assert_eq(SandFoes.puff(f, it.pos, Vector3(25, 1, 0)), 1)
	assert_eq(it.act, "reel")
	for k in 60:
		f.step(0.05, {1: Vector3(25, 0, 0)}, {1: Vector3.FORWARD})
	assert_eq(it.act, "reel", "it lies there longer")
	for k in 600:
		f.step(0.05, {1: Vector3(25, 0, 0)}, {1: Vector3.FORWARD})
	assert_true(f.foes.is_empty(), "and it does not wait for ever")


func test_of_five_hounds_only_one_bites() -> void:
	var f := _fight()
	var real := f.rise(SandFoes.HOUND, Vector3(6, 0, 0))
	for k in SandFoes.FALSE_ONES:
		f.rise(SandFoes.SHIMMER, Vector3(0, 0, 6).rotated(Vector3.UP, k))
	var melted := 0
	for k in 900:
		f.step(0.05, {1: Vector3.ZERO}, {1: Vector3.FORWARD})
		for h: Array in f.hits:
			assert_eq(h[2], SandFoes.HOUND, "only the real one")
		f.hits.clear()
		melted += f.events.filter(func(e: Array) -> bool: return e[0] == "melt").size()
		f.events.clear()
	assert_true(melted > 2, "the others run through one")
	assert_eq(f.foes.size(), 5, "and come again")
	var shimmer: CrystalFight.Foe = f.foes.values().filter(func(g: CrystalFight.Foe) -> bool: return g.kind == SandFoes.SHIMMER and g.act != "melt")[0]
	f._blow(shimmer, 99.0, Vector3.ZERO, 1, true)
	assert_true(f.foes.has(shimmer.id) and shimmer.act == "melt", "striking one is for nothing")
	f.hurt(f.foes[real], 999.0, 1)
	for k in 60:
		f.step(0.05, {1: Vector3.ZERO}, {1: Vector3.FORWARD})
	assert_true(f.foes.is_empty(), "without the real one they are gone")
	assert_eq(f.fallen.size(), 1)


func test_the_others_see_the_same_creatures() -> void:
	var f := _fight()
	f.rise(SandFoes.DELVER, Vector3.ZERO)
	f.rise(SandFoes.SHIMMER, Vector3.ZERO)
	(f.foes.values()[0] as CrystalFight.Foe).act = "tunnel"
	(f.foes.values()[1] as CrystalFight.Foe).act = "melt"
	var d: Variant = CrystalFight.read_state(f.state())
	assert_eq((d as Dictionary).values().map(func(s: Dictionary) -> String: return s.kind + " " + s.act), ["delver tunnel", "shimmer melt"])
