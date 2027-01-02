extends "res://tests/base_test.gd"
## S27-4: the spring of Sandhallow (SpringSync): what turns green and what does not, opening it, what is saved; dunestilts, and riding behind somebody.

const SEED := 12345
const A := 7
const DT := 1.0 / 60.0


func before_each() -> void:
	Sandhallow.know(null)
	Sandstorm.calm = false


func after_each() -> void:
	Sandhallow.know(null)
	Sandstorm.calm = false


func _column(x: int, z: int, green: bool) -> Dictionary:
	return Sandhallow.column(SEED, x, z, Sandhallow._high(SEED, Vector2i(x, z)), green)


func test_the_fountain_runs_and_the_way_down_is_shut() -> void:
	before_each()
	var m := Sandhallow.middle(SEED)
	assert_eq(TerrainGenerator.block_at(SEED, m.x, Sandhallow.STREET + 2, m.y), TerrainGenerator.CARVED_SAND, "the lid")
	Sandhallow.know(["l0", Sandhallow.WORD])
	assert_eq(TerrainGenerator.block_at(SEED, m.x, Sandhallow.STREET + 1, m.y), TerrainGenerator.WATER)
	assert_eq(TerrainGenerator.block_at(SEED, m.x, Sandhallow.STREET + 2, m.y), TerrainGenerator.AIR)
	assert_eq(TerrainGenerator.block_at(SEED, m.x + 8, Sandhallow.STREET, m.y), TerrainGenerator.WATER, "a channel")
	var s := Sandhallow.seal(SEED)
	assert_eq(TerrainGenerator.block_at(SEED, floori(s.x), int(s.y) - 1, floori(s.z)), TerrainGenerator.CARVED_STONE)
	assert_eq(TerrainGenerator.block_at(SEED, floori(s.x), int(s.y), floori(s.z)), TerrainGenerator.AIR, "level with the sand")
	Sandhallow.know([])
	assert_false(Sandhallow.green)
	after_each()


func test_every_oasis_holds_its_water() -> void:
	before_each()
	var all := Sandhallow.pools(SEED)
	assert_true(all.size() >= 3, "%d" % all.size())
	Sandhallow.know([Sandhallow.WORD])
	for p in all:
		var c := Vector2i(floori(p.x), floori(p.z))
		var level := Sandhallow.oasis_level(SEED, p)
		assert_eq(TerrainGenerator.block_at(SEED, c.x, level, c.y), TerrainGenerator.WATER)
		for dx in range(-7, 8):
			for dz in range(-7, 8):
				if TerrainGenerator.block_at(SEED, c.x + dx, level, c.y + dz) != TerrainGenerator.WATER:
					continue
				for way: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					assert_true(TerrainGenerator.block_at(SEED, c.x + dx + way.x, level, c.y + dz + way.y) != TerrainGenerator.AIR, "it would run out")
		assert_false(Sandhallow.on_run(SEED, c, 6.0), "never where the skiffs run")
	after_each()


func test_how_much_turns_green() -> void:
	before_each()
	var m := Sandhallow.middle(SEED)
	var grass := 0
	var land := 0
	for i in 2400:
		var at := Vector2i((Vector2.from_angle(i * 2.39996) * sqrt(i / 2400.0) * 94.0).round()) + m
		if Sandhallow._high(SEED, at) < TerrainGenerator.SEA_LEVEL + 2:
			continue
		land += 1
		assert_false(int(_column(at.x, at.y, false).ground) == TerrainGenerator.GRASS, "all sand before")
		var now := _column(at.x, at.y, true)
		if int(now.ground) == TerrainGenerator.GRASS:
			grass += 1
			assert_false(Sandhallow.on_run(SEED, at, 0.0) or Vector2(at).distance_to(Sandhallow.sink(SEED)) < Sandhallow.SINK_CLEAR, "the run and the Sink stay sand")
	var part := float(grass) / land
	assert_true(part > 0.15 and part < 0.6, "%.2f" % part)
	after_each()


func test_what_changes() -> void:
	before_each()
	var list := Sandhallow.changes(SEED)
	assert_true(list.size() > 4000 and list.size() < 60000, "%d" % list.size())
	var m := Sandhallow.middle(SEED)
	assert_true((list[0][0] as Vector3i).distance_to(Vector3i(m.x, Sandhallow.STREET, m.y)) < 4.0, "from the fountain outwards")
	Sandhallow.know([Sandhallow.WORD])
	for i in range(0, list.size(), 97):
		var at: Vector3i = list[i][0]
		assert_eq(TerrainGenerator.block_at(SEED, at.x, at.y, at.z), list[i][1])
	after_each()


class Rig extends RefCounted:
	var spring := SpringSync.new()
	var gilt := GiltSync.new()
	var building := BuildingController.new()
	var body := Node3D.new()
	var sent: Array = []
	var told: Array = []


func _rig(host_mode := 1) -> Rig:
	var r := Rig.new()
	r.building.setup(SEED, ItemRegistry.load_file(), Inventory.new(ItemRegistry.load_file()))
	for n: Node in [r.building, r.gilt, r.spring, r.body]:
		host.add_child(n)
		n.set_process(false)
		n.set_physics_process(false)
	r.building.inventories[A] = Inventory.new(ItemRegistry.load_file())
	r.spring.gilt = r.gilt
	r.spring.bodies = func() -> Dictionary: return {A: r.body}
	r.spring.transport = func(peer: int, method: StringName, args: Array) -> void: r.sent.append([peer, method, args])
	r.spring.told.connect(func(what: String) -> void: r.told.append(what))
	r.spring.setup(r.building, SEED, host_mode)
	return r


func _done(r: Rig) -> void:
	for n: Node in [r.spring, r.gilt, r.building, r.body]:
		n.free()


func test_opening_it() -> void:
	before_each()
	var r := _rig()
	r.body.global_position = SandTrials.lid(SEED) + Vector3(2, -1, 0)
	assert_eq(r.spring.handle_use(A), "no", "she is still there")
	r.gilt.beaten = true
	r.body.global_position.x += 20.0
	assert_eq(r.spring.handle_use(A), "too_far")
	r.body.global_position.x -= 20.0
	assert_eq(r.spring.use_now(), "open")
	assert_eq(r.spring.handle_use(A), "")
	assert_eq(r.sent.back(), [A, &"spring_now", [false, SpringSync.RISE, false]])
	assert_eq(r.spring.handle_use(A), "no", "once is enough")
	assert_eq(r.spring.places(), {})
	for i in int(SpringSync.RISE * 10.0) + 2:
		r.spring._process(0.1)
	assert_true(r.spring.runs and Sandhallow.green and Sandstorm.calm)
	assert_eq(r.sent.back(), [A, &"spring_now", [true, -1.0, false]])
	assert_eq(r.told, ["rising", "runs"])
	assert_eq(r.spring.use_now(), "")
	assert_eq(Sandstorm.front(5.0), INF, "no more storms")
	assert_eq(r.spring.to_save(), {"runs": true, "below": false})
	var t := Homecoming.template((r.spring.places().values()[0] as Dictionary).kind)
	assert_eq((t.people as Array).size(), 2)
	_done(r)
	after_each()


func test_a_guest_hears_of_it() -> void:
	before_each()
	var r := _rig(0)
	assert_eq(r.sent.back(), [1, &"req_spring", []])
	for bad: Array in [[1, 2.0], [true, "x"], [null, null], [false, NAN]]:
		r.spring.receive(bad[0], bad[1])
	assert_true(not r.spring.runs and r.spring.rising < 0.0)
	r.spring.receive(false, 4.0)
	assert_near(r.spring.rising, 4.0, 0.01)
	r.spring.receive(true, -1.0)
	assert_true(r.spring.runs and Sandhallow.green)
	r.spring.load_saved({"runs": 1})
	assert_false(Sandhallow.green)
	_done(r)
	after_each()


# --- Dunestilts ------------------------------------------------------------------------------------------

func test_dunestilts_live_by_the_oases() -> void:
	before_each()
	var c := Sandhallow.center(SEED)
	var by := WildSpawner.by_biome(PetSpecies.load_all())
	assert_eq(WildSpawner.spots_near(SEED, Vector3(c.x, 0, c.y), 110.0, by).filter(func(o: Dictionary) -> bool: return o.species == "dunestilt").size(), 0, "not before the water")
	Sandhallow.know([Sandhallow.WORD])
	var all := WildSpawner.spots_near(SEED, Vector3(c.x, 0, c.y), 110.0, by).filter(func(o: Dictionary) -> bool: return o.species == "dunestilt")
	assert_true(all.size() >= 3, "%d" % all.size())
	for o: Dictionary in all:
		assert_true(WildSpawner.has_spot(SEED, o.key, "dunestilt", by))
		var cell := Vector3i((o.pos as Vector3).floor())
		assert_true(BuildingController.is_solid(TerrainGenerator.block_at(SEED, cell.x, cell.y - 1, cell.z)) and not BuildingController.is_solid(TerrainGenerator.block_at(SEED, cell.x, cell.y, cell.z)))
	var kind := PetSpecies.load_id("dunestilt")
	assert_eq(kind.problems, [] as Array[String])
	assert_eq([kind.seats, kind.rides, kind.treats], [2, "sand", ["water_bucket", "cactus_fruit"] as Array[String]])
	after_each()


func test_two_on_one_back() -> void:
	var pets := PetSync.new()
	var rides := RideSync.new()
	var bodies := {}
	for peer: int in [1, A, 9]:
		var b: PlayerController = load("res://scenes/player/player.tscn").instantiate()
		host.add_child(b)
		b.set_physics_process(false)
		b.set_process(false)
		b.global_position = Vector3(peer * 0.2, 50, 0)
		bodies[peer] = b
	host.add_child(pets)
	pets.set_physics_process(false)
	pets.set_process(false)
	var pet := PetSync.Pet.new()
	pet.id = "saffron"
	pet.species = PetSpecies.load_id("dunestilt")
	pet.brain = PetBrain.new()
	pet.leader_id = 1
	pet.owner_name = "Ann"
	var players: Dictionary = MultiplayerManager.players
	MultiplayerManager.players = {1: {"name": "Ann"}, A: {"name": "Ben"}, 9: {"name": "Cy"}}
	pet.body = PetBody.new()
	pet.body.setup(true, null, pet.species)
	host.add_child(pet.body)
	pet.body.set_physics_process(false)
	pet.body.global_position = Vector3(1, 50, 1)
	pets.pets["saffron"] = pet
	var sent: Array = []
	var away := [false]
	rides.bodies = func() -> Dictionary: return bodies
	rides.busy = func(peer: int) -> bool: return away[0] and peer == A
	rides.local_peer = A
	rides.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	host.add_child(rides)
	rides.set_physics_process(false)
	rides.set_process(false)
	rides.setup(pets, func(c: Vector3i) -> int: return TerrainGenerator.SAND if c.y < 50 else TerrainGenerator.AIR, 1)
	assert_eq(rides.handle(A, "saffron"), "no", "nobody may take it from its person")
	assert_eq(rides.handle(1, "saffron"), "")
	assert_true(rides.can_ride("saffron"))
	assert_eq(rides.handle(A, "saffron"), "")
	assert_eq(rides.handle(9, "saffron"), "no", "two and no more")
	assert_eq(sent.back(), [0, &"rides_now", [[[1, "saffron"], [A, "saffron", true]]]])
	var first: PlayerController = bodies[1]
	var second: PlayerController = bodies[A]
	first.global_position = Vector3(20, 50, 5)
	rides._process(DT)
	assert_eq(first.mount, "sand")
	assert_true(second.riding and second.pillion and not first.riding)
	assert_near(second.global_position.distance_to(first.global_position + Vector3(0, first.lifted(), RideSync.SEAT_BEHIND)), 0.0, 0.05)
	away[0] = true
	rides.check()
	assert_true(not rides.rides(A) and rides.rides(1) and not second.riding and not second.pillion)
	away[0] = false
	second.global_position = first.global_position
	pet.body.global_position = first.global_position
	assert_eq(rides.handle(A, "saffron"), "")
	rides._process(DT)
	assert_eq(rides.handle(1, ""), "", "its person gets down")
	assert_true(not rides.rides(1) and not rides.rides(A) and not second.riding)
	MultiplayerManager.players = players
	rides.free()
	pets.pets.clear()
	pet.body.free()
	pets.free()
	for b: Node in bodies.values():
		b.free()
