extends "res://tests/base_test.gd"
## S5-12 (terrain version 8): villages across the world, the people in them and their days.

const SEEDS := [12345, 777, 4242]
const T := preload("res://scripts/systems/building/terrain_generator.gd")


## The nearest village to spawn in each biome of seed `s`.
func _nearest(s: int, reach: float = 2600.0) -> Dictionary:
	T.use_version(T.VERSION)
	var out := {}
	for v: Dictionary in Villages.near(s, Vector2.ZERO, reach):
		if not out.has(v.biome) or Vector2(v.center).length() < Vector2(out[v.biome].center).length():
			out[v.biome] = v
	return out


func test_every_world_has_villages_in_each_kind_of_land() -> void:
	for s: int in SEEDS:
		var near := _nearest(s)
		for biome: String in ["meadow", "highlands", "coast", "ruinwood"]:
			assert_true(near.has(biome), "seed %d has a village in the %s" % [s, biome])
		for v: Dictionary in near.values():
			assert_true(Vector2(v.center).length() >= Regions.HOME, "a good walk from spawn")


func test_villages_stand_level_with_their_homes_and_square() -> void:
	for v: Dictionary in _nearest(12345).values():
		var c: Vector2i = v.center
		var y: int = v.floor
		var p: StructurePlacer.Placement = v.structures[0]
		assert_eq(Vector3i(p.structure.size.x, 0, p.structure.size.z), Vector3i(Villages.SIZE, 0, Villages.SIZE))
		for d: Vector2i in [Vector2i(0, 0), Vector2i(22, 22), Vector2i(-22, 9), Vector2i(3, -20)]:
			assert_eq(T.height_at(12345, c.x + d.x, c.y + d.y), y, "%s is level" % v.biome)
		assert_eq(T.block_at(12345, c.x + 5, y + 3, c.y - 5), BlockLibrary.LANTERN, "a lantern on the square")
		assert_eq(T.block_at(12345, c.x + 4, y + 1, c.y), T.AIR, "room to stand by the water")
		var beds := 0
		for cell: Vector3i in p.structure.blocks:
			if p.structure.blocks[cell] == BlockLibrary.BED:
				beds += 1
				var by := 0
				for d: Vector3i in BlockLibrary.DIRS:
					by += 1 if p.structure.block_at(cell + d) == BlockLibrary.BED_HEAD else 0
				assert_eq(by, 1, "a whole bed")
			if p.structure.blocks[cell] in BlockLibrary.PLANTS:
				assert_true(p.structure.block_at(cell + Vector3i.DOWN) in BlockLibrary.SOIL, "plants stand in soil at %s in the %s" % [cell, v.biome])
		assert_true(beds >= 4, "a bed in every home")


func test_everyone_can_walk_their_day() -> void:
	for s: int in [12345, 777]:
		for v: Dictionary in _nearest(s).values():
			var p: StructurePlacer.Placement = v.structures[0]
			var spots := p.structure.markers_of("npc_spot")
			assert_true(spots.size() >= 3 and spots.size() <= 5)
			for m in spots:
				var r := NpcRoute.from_marker(m)
				assert_true(r != null, "a whole day")
				if r == null:
					continue
				for leg: Dictionary in r.legs:
					var path: Array[Vector3] = leg.path
					for i in range(1, path.size()):
						if not is_equal_approx(path[i].y, path[i - 1].y):
							continue  # the steps up to a stilt house
						for k in ceili(path[i].distance_to(path[i - 1])) + 1:
							var at := path[i - 1].move_toward(path[i], k)
							var cell := Vector3i(at.round())
							var under := p.structure.block_at(cell + Vector3i.DOWN)
							if p.structure.block_at(cell) != T.AIR and p.structure.block_at(cell) != T.FLOWER or p.structure.block_at(cell + Vector3i.UP) != T.AIR \
									or cell.y > 1 and under == T.AIR or under == T.WATER:
								assert_true(false, "%s, %s: %s cannot stand at %s" % [s, v.biome, m.id, cell])
								return
				var night := r.at(2.0, 70.0)
				var noon := r.at(12.9, 70.0)
				assert_false(night.walking or noon.walking, "at rest at night and at noon")
				assert_true((noon.pos as Vector3).distance_to(Vector3(22, 1, 22)) < 5.0, "by the water at noon")
				assert_true((night.pos as Vector3).distance_to(Vector3(22, 1, 22)) > 11.0, "home at night")


func test_the_same_seed_has_the_same_people() -> void:
	var names := {}
	for s: int in SEEDS:
		for v: Dictionary in _nearest(s).values():
			var people := VillagePeople.people(s, v)
			assert_eq(people.size(), (v.structures[0] as StructurePlacer.Placement).structure.markers_of("npc_spot").size())
			assert_eq(str(people), str(VillagePeople.people(s, v)), "the same again")
			var here := {}
			for i in people.size():
				var one := people[i]
				here[one.display_name] = true
				here[one.role] = true
				names[one.display_name] = true
				assert_eq(VillagePeople.data().roles.values().filter(func(r: Dictionary) -> bool: return r.name == one.role)[0].at, Villages.work_of(v.biome, i), "works where it suits")
				var total := 0
				for situation: String in ["greet", "chat", "farewell"]:
					assert_true((one.fallback_lines[situation] as Array).size() >= 3)
					for line: String in one.fallback_lines[situation]:
						total += 1
						assert_false(line.contains("{") or line.contains("}"), "filled in: " + line)
						assert_true(line.length() <= 220, line)
				assert_true(total >= 20, "%d lines" % total)
			assert_eq(here.size(), people.size() * 2, "nobody shares a name or a trade")
	assert_true(names.size() >= 20, "%d different people" % names.size())


func test_neighbours_are_not_alike() -> void:
	var manners := VillagePeople.manners()
	assert_true(manners.size() >= 8)
	var said := {}
	var text := JSON.stringify(manners).to_lower()
	for w: String in load("res://tests/test_dialogue.gd").FORBIDDEN_IP_WORDS:
		assert_false(text.contains(w), w)
	for m: String in manners:
		assert_true(str(manners[m].persona).length() > 40, m)
		assert_true((manners[m].greet as Array).size() >= 3 and (manners[m].chat as Array).size() >= 8 and (manners[m].farewell as Array).size() >= 2, m)
		assert_true((manners[m].asks as Array).size() >= 2 and (manners[m].thanks as Array).size() >= 2, m)
		for line: String in (manners[m].greet as Array) + (manners[m].chat as Array) + (manners[m].farewell as Array):
			assert_false(said.has(line), "only one kind of person says: " + line)
			said[line] = true
	var worn: Array = []
	for r: Dictionary in VillagePeople.data().roles.values():
		worn.append_array(r.wear)
	for m: Dictionary in manners.values():
		worn.append_array(m.wear)
	for id: String in worn:
		assert_false(Accessories.boxes_of(id).is_empty(), id)
		assert_true(Accessories.slot_of(id) != "", id)
		assert_false(Accessories.prizes().has(id) and Accessories.gear().has(id), id)
	for s: int in SEEDS:
		for v: Dictionary in _nearest(s).values():
			var people := VillagePeople.people(s, v)
			var here := {}
			for one in people:
				here[one.manner] = true
				assert_true(str(one.persona_prompt).contains(manners[one.manner].persona), "the AI knows what they are like")
				for line: String in one.fallback_lines.chat:
					assert_false(line.contains(str(one.display_name).get_slice(" ", 0) + " "), "nobody teases themselves: " + line)
			assert_eq(here.size(), mini(people.size(), manners.size()), "no two alike")
			for n in VillageGrowth.steps().size():
				var new := VillageGrowth.newcomer(s, v, n, people)
				assert_true(manners.has(new.manner) and not JSON.stringify(new.fallback_lines).contains("{other}"))
				if here.size() < manners.size():
					assert_false(here.has(new.manner), "newcomers are like nobody there")
					here[new.manner] = true
	var alone: Dictionary = {"display_name": "Cora Dale", "fallback_lines": {"chat": ["Hello.", "{other} sings."]}}
	VillagePeople.among(alone, ["Cora"])
	assert_eq(alone.fallback_lines.chat, ["Hello."], "with nobody to tease")


func test_people_speak_of_places_that_are_there() -> void:
	var v: Dictionary = _nearest(12345).meadow
	var known := VillagePeople.places_known(12345, v)
	assert_true(known.size() >= 2, str(known))
	var one := VillagePeople.people(12345, v)[0]
	assert_true((one.fallback_lines.chat as Array).any(func(l: String) -> bool: return l.to_lower().contains(str(known[0].place).to_lower())))
	assert_true(str(one.knowledge).contains(known[0].direction))
	var village := VillagePeople.village_name(12345, v.center, v.biome)
	assert_true(village.length() > 3 and str(one.persona_prompt).contains(village))


func test_a_village_wakes_on_host_and_guest_and_its_people_talk() -> void:
	var v: Dictionary = _nearest(12345).meadow
	var body := Node3D.new()
	host.add_child(body)
	var made: Array = []
	for mode: int in [1, 0]:
		var npcs := NpcSync.new()
		npcs.player_for = func(_id: int) -> Node3D: return body
		host.add_child(npcs)
		npcs._hour_override = 12.9
		npcs.setup(12345, null, DialogueService.new(null) if mode == 1 else null, mode)
		var things := StructureSync.new()
		host.add_child(things)
		var far := FarPlaces.new()
		far.world_seed = 12345
		far.structures = things
		far.npcs = npcs
		far.lights = LightChooser.new()
		far.bodies = func() -> Dictionary: return {}
		host.add_child(far)
		far.wake_near(Vector3(v.center.x + 60, v.floor, v.center.y))
		made.append([npcs, things, far])
	var h: NpcSync = made[0][0]
	var g: NpcSync = made[1][0]
	assert_eq(h.residents.keys(), g.residents.keys())
	assert_true(h.residents.size() >= 4, "the keeper and at least three more")
	var key := "%s/village:person0" % v.id
	assert_eq(h.positions(), g.positions(), "everyone stands in the same place on every PC")
	body.global_position = h.where(key).pos
	var r: Dictionary = await h.handle_talk(1, key)
	assert_true(r.ok and str(r.line).length() > 5, str(r))
	assert_eq(r.source, "scripted")
	assert_true(str(h.residents[key].npc.location).begins_with("the village of "))
	# No dark mist inside, on either side.
	var mist := DarkMist.new(12345)
	for one: Array in made:
		var lights: LightChooser = (one[2] as FarPlaces).lights
		for z in range(-30, 31, 6):
			for x in range(-20, 21, 5):
				assert_eq(mist.density(Vector3(v.center.x + x, v.floor + 1, v.center.y + z), 0.0, lights, {}), 0.0)
	for one: Array in made:
		for n: Node in one:
			n.free()
	body.free()


func test_a_village_comes_to_life_a_little_at_a_time() -> void:
	var v: Dictionary = _nearest(12345).meadow
	var npcs := NpcSync.new()
	var things := StructureSync.new()
	var body := Node3D.new()
	var far := FarPlaces.new()
	for n: Node in [npcs, things, body, far]:
		host.add_child(n)
	far.set_process(false)
	body.global_position = Vector3(v.center.x + 60, v.floor, v.center.y)
	far.world_seed = 12345
	far.structures = things
	far.npcs = npcs
	far.bodies = func() -> Dictionary: return {1: body}
	var most := 0
	for i in 400:
		var before := npcs.residents.size()
		far._process(1.0)
		if far.awake.is_empty() and far._task >= 0:  # (S22-4: the seed is asked on the worker thread first)
			WorkerThreadPool.wait_for_task_completion(far._task)
			far._task = -1
			far._looked = far._asked
		if far._steps.is_empty() and far.awake.has(v.id):
			break
		if far._steps.size() > 0:
			far.take_steps(1)
			most = maxi(most, npcs.residents.size() - before)
	assert_true(far.awake.has(v.id))
	assert_true(most <= 2, "%d moved in at once" % most)
	var people := VillagePeople.people(12345, v)
	assert_eq(npcs.residents.keys().filter(func(k: String) -> bool: return k.begins_with(v.structures[0].id + ":")).size(), people.size(), "all of them came")
	for n: Node in [far, npcs, things, body]:
		n.free()


func test_the_compass_calls_a_village_by_its_name() -> void:
	var v: Dictionary = _nearest(12345).meadow
	var l := Landmarks.far(12345, v.id)
	assert_eq(Landmarks.name_of(12345, l), VillagePeople.village_name(12345, v.center, v.biome))
	assert_eq(Landmarks.reached(Landmarks.around(12345, Vector3(v.center.x + 5, v.floor, v.center.y)), Vector3(v.center.x + 5, v.floor, v.center.y), {}), [v.id] as Array[String])


func test_the_templates_are_whole_and_on_brand() -> void:
	var d := VillagePeople.data()
	for work: String in ["garden", "hives", "yard", "racks", "stones", "square"]:
		assert_true(d.roles.values().any(func(r: Dictionary) -> bool: return r.at == work), "someone works at the " + work)
	for style: String in Villages.STYLES:
		assert_true(d.village_first.has(style) and d.village_last.has(style))
	var text := JSON.stringify(d).to_lower()
	for w: String in load("res://tests/test_dialogue.gd").FORBIDDEN_IP_WORDS:
		assert_false(text.contains(w), "the templates mention '%s'" % w)


func test_older_worlds_keep_their_land() -> void:
	T.use_version(7)
	assert_eq(Villages.near(12345, Vector2.ZERO, 1500.0), [])
	var before: Array = []
	for i in 1200:
		before.append(T.height_at(12345, (i * 97) % 1900 - 950, (i * 61) % 1800 - 900))
	T.use_version(8)
	var moved := 0
	for i in 1200:
		var x := (i * 97) % 1900 - 950
		var z := (i * 61) % 1800 - 900
		if T.height_at(12345, x, z) != before[i]:
			moved += 1
			if Vector2(x, z).length() < Regions.HOME - 60.0:
				assert_true(false, "%d, %d changed near spawn" % [x, z])
	assert_true(moved < 60, "%d of 1200 columns differ" % moved)
