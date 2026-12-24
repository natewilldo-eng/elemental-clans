extends "res://tests/base_test.gd"
## S8-5: the villagers' song at the end of the Lantern Walk: who comes, the ways they go, the song itself.

const SEED := 12345


func test_everybody_can_walk_to_their_place_and_back() -> void:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	for v: Dictionary in Villages.near(SEED, Vector2.ZERO, 1300.0).slice(0, 4):
		var origin := Vector3(v.center.x + 0.5, v.floor + 1.0, v.center.y + 0.5)
		var placed: StructurePlacer.Placement = v.structures[0]
		# What stands in the way: the village, what the season and the players' favors add.
		var there := {}
		for cell: Vector3i in placed.structure.blocks:
			there[cell + placed.origin] = placed.structure.blocks[cell]
		var extra := ChristmasSync.village_things()
		for i in (Favors.data().stages as Array).size():
			extra.merge(Favors.decorations(i), true)
		for cell: Vector3i in extra:
			there[Vector3i(v.center.x, v.floor, v.center.y) + cell] = extra[cell]
		var i := 0
		for m: Dictionary in placed.structure.markers_of("npc_spot"):
			var route := NpcRoute.from_marker(m, Vector3(placed.origin) + Vector3(0.5, 0, 0.5))
			for hour: float in [2.0, 7.0, 9.0, 12.5, 16.0, 18.5, 20.9, 21.6, 23.0]:
				var pos: Vector3 = route.at(hour, 70.0).pos
				var way := VillageChoir.way_to(route, pos, origin, VillageChoir.SPOTS[i])
				assert_true(way.back().is_equal_approx(origin + Vector3(VillageChoir.SPOTS[i].x, 0, VillageChoir.SPOTS[i].y)))
				_clear(there, pos, way, "%s person %d at %.1f" % [v.id, i, hour])
				var home := VillageChoir.way_home(route, way.back(), pos, origin)
				assert_true(home.back().is_equal_approx(pos))
				_clear(there, way.back(), home, "%s person %d back at %.1f" % [v.id, i, hour])
			i += 1


## Nothing solid at breast height along `way` (people step up and down by themselves; doors open).
func _clear(there: Dictionary, from: Vector3, way: Array[Vector3], what: String) -> void:
	var at := from
	var long := 0.0
	for to in way:
		var n := maxi(1, ceili(at.distance_to(to) / 0.2))
		long += at.distance_to(to)
		for k in n + 1:
			var p := at.lerp(to, float(k) / n) + Vector3(0, 0.6, 0)
			var block: int = there.get(Vector3i(p.floor()), 0)
			if not BlockLibrary.walk_through(block) and not BlockLibrary.is_door(block):
				assert_true(false, "%s: block %d at %s" % [what, block, p.floor()])
				return
		at = to
	assert_true(long < 90.0, "%s: %.0f blocks" % [what, long])


func test_they_come_sing_and_go_home() -> void:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var v: Dictionary = Villages.near(SEED, Vector2.ZERO, 1300.0)[0]
	var placed: StructurePlacer.Placement = v.structures[0]
	var npcs := NpcSync.new()
	host.add_child(npcs)
	npcs.set_process(false)
	npcs.setup(SEED, null, null, 1)
	npcs._hour_override = 22.0
	npcs.add_village(placed, VillagePeople.people(SEED, v))
	var sync := LanternSync.new()
	host.add_child(sync)
	sync.set_process(false)
	sync.awake = func() -> Dictionary: return {v.id: {"origin": Vector3i(v.center.x, v.floor, v.center.y), "home": placed.id}}
	var choir := VillageChoir.new()
	choir.setup(sync, npcs)
	choir.volume = func() -> float: return 0.0
	host.add_child(choir)
	choir.set_process(false)
	choir._process(0.1)
	assert_true(npcs._called.is_empty(), "no song, nobody comes")
	var keys: Array = npcs.residents.keys().filter(func(k: String) -> bool: return k.begins_with(placed.id))
	var homes := keys.map(func(k: String) -> Vector3: return npcs.where(k).pos)
	sync.song = v.id
	sync.song_from = Time.get_ticks_msec()
	choir._process(0.1)
	assert_eq(npcs._called.size(), keys.size())
	npcs._place_all(1.0)
	assert_true(npcs.where(keys[0]).walking and not npcs.has_come(keys[0]))
	for i in 30:
		npcs._place_all(1.0)
	assert_true(keys.all(npcs.has_come))
	sync.song_from -= int(30000)
	choir._since = sync.song_from
	choir._process(0.1)
	assert_true((npcs.residents[keys[0]].body as NpcBody).singing)
	(npcs.residents[keys[0]].body as NpcBody)._process(0.1)
	# One who moves in now stands there already.
	npcs._called.erase(keys[1])
	choir._singers.erase(keys[1])
	choir._process(0.1)
	assert_true(npcs.has_come(keys[1]))
	sync.song = ""
	choir._process(0.1)
	assert_false((npcs.residents[keys[0]].body as NpcBody).singing)
	for i in 40:
		npcs._place_all(1.0)
	assert_eq([npcs._called.size(), choir._singers.size()], [0, 0])
	assert_eq(keys.map(func(k: String) -> Vector3: return npcs.where(k).pos), homes, "in bed again")
	for n: Node in [choir, sync, npcs]:
		n.free()


func test_the_song() -> void:
	var data := LanternWalk.data()
	var sound := load(MusicPlayer.DIR + str(data.song) + ".res") as AudioStream
	assert_true(sound != null)
	assert_near(sound.get_length(), float(data.song_seconds), 1.0, "as long as the data says")
	var notes := MusicMaker.choir_notes("silent_night")
	for part in 3:
		var mine: Array = notes.filter(func(n: Array) -> bool: return n[4] == part)
		assert_true(mine.size() > 20)
		assert_true(mine.all(func(n: Array) -> bool: return n[1] >= 41 and n[1] <= 79), "notes that people can sing")
	assert_eq(notes.filter(func(n: Array) -> bool: return n[4] == 0).size() % 2, 0, "the tune twice")
	var f := PersonFigure.new()
	host.add_child(f)
	f.build(PlayerLook.colors(PlayerLook.for_id("x")))
	f._process(0.1)
	assert_eq(f._mouth, null)
	f.singing = true
	f._process(0.1)
	assert_true(f._mouth.visible)
	f.singing = false
	f._process(0.1)
	assert_false(f._mouth.visible)
	f.build(PlayerLook.colors(PlayerLook.for_id("y")))
	f._process(0.1)
	f.free()
