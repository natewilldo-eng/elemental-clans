extends "res://tests/base_test.gd"
## S24-4: bellfins: where they live and when, how they swim along, and holding on to a fin.

const SEED := 12345
const A := 2


func _spots() -> Array:
	var by := WildSpawner.by_biome(PetSpecies.load_all())
	var c := Bellhaven.middle(SEED)
	return WildSpawner.spots_near(SEED, Vector3(c.x, 0, c.y), 90.0, by).filter(func(o: Dictionary) -> bool: return o.species == "bellfin")


func test_they_live_in_the_city_once_the_salvor_is_beaten() -> void:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	Bellhaven.freed = false
	assert_true(_spots().is_empty(), "not while he is about")
	var s := SalvorSync.new()
	s.load_saved({"beaten": true})
	assert_true(Bellhaven.freed)
	var all := _spots()
	assert_eq(all.size(), WildSpawner.BELL_SLOTS)
	var keys := {}
	for o: Dictionary in all:
		keys[o.key] = true
		assert_true(WildSpawner.is_valid_key(o.key) and Bellhaven.in_dome(SEED, o.pos + Vector3.UP), "%s" % o)
		var cell := Vector3i((o.pos as Vector3).floor())
		assert_true(BuildingController.is_solid(TerrainGenerator.block_at(SEED, cell.x, cell.y - 1, cell.z)))
		for up in 2:
			assert_false(BuildingController.is_solid(TerrainGenerator.block_at(SEED, cell.x, cell.y + up, cell.z)))
		assert_true(WildSpawner.has_spot(SEED, o.key, "bellfin", WildSpawner.by_biome(PetSpecies.load_all())))
	assert_eq(keys.size(), all.size())
	s.free()
	Bellhaven.freed = false


func test_its_kind_and_its_look() -> void:
	var kind := PetSpecies.load_id("bellfin")
	assert_eq(kind.problems, [] as Array[String])
	assert_eq([kind.home_biome, kind.build, kind.tail, kind.wings, kind.gait, kind.swims], ["bellhaven", "whale", "fluke", "flipper", "flutter", true])
	var a := PetAnimator.new()
	host.add_child(a)
	a.setup(kind, 0)
	assert_eq([a.wings.size(), a.tail.size(), a.legs[0].visible, a.legs[3].visible], [2, 2, false, false])
	for i in 30:
		a.animate(0.05, "walk", 3.0, true, null)
	assert_true(a.position.y > 0.5, "always on the wing")
	for i in 60:
		a.animate(0.05, "curl", 0.0, false, null)
	assert_true(a.position.y < 0.2)
	a.free()
	for key: String in ["ui.interact.fin", "ui.interact.fin_off", "ui.fin.held", "ui.fin.fight", "booklet.hint.bellfin", "pet.treat.bellfin"]:
		assert_true(Strings.has(key), key)


# --- Swimming along --------------------------------------------------------------------------------------

## Pets without a world: just what FinSync asks of them.
class Rig extends RefCounted:
	var pets := PetSync.new()
	var fins := FinSync.new()
	var bodies := {}
	var sent: Array = []
	var pet: PetSync.Pet
	var wet := true
	var wall := INF  # solid from this x on
	var fight := false
	var sits := false
	var players: Dictionary


func _rig() -> Rig:
	var r := Rig.new()
	for peer: int in [1, A]:
		var b: PlayerController = load("res://scenes/player/player.tscn").instantiate()
		host.add_child(b)
		b.set_physics_process(false)
		b.set_process(false)
		b.global_position = Vector3(0, 50, 0)
		r.bodies[peer] = b
	host.add_child(r.pets)
	r.pets.set_physics_process(false)
	r.pets.set_process(false)
	r.pets.player_for = func(peer: int) -> Node3D: return r.bodies.get(peer)
	r.pet = PetSync.Pet.new()
	r.pet.id = "fin"
	r.pet.species = PetSpecies.load_id("bellfin")
	r.pet.brain = PetBrain.new()
	r.pet.leader_id = 1
	r.pet.owner_name = "Ann"
	r.players = MultiplayerManager.players
	MultiplayerManager.players = {1: {"name": "Ann"}, A: {"name": "Ben"}}
	r.pet.body = PetBody.new()
	r.pet.body.setup(true, null, r.pet.species)
	host.add_child(r.pet.body)
	r.pet.body.set_physics_process(false)
	r.pet.body.global_position = Vector3(8, 50, 0)
	r.pets.pets["fin"] = r.pet
	r.fins.bodies = func() -> Dictionary: return r.bodies
	r.fins.busy = func(_p: int) -> bool: return r.sits
	r.fins.fighting = func(_p: int) -> bool: return r.fight
	r.fins.transport = func(peer: int, method: StringName, args: Array) -> void: r.sent.append([peer, method, args])
	host.add_child(r.fins)
	r.fins.set_physics_process(false)
	r.fins.set_process(false)
	r.fins.setup(r.pets, func(c: Vector3i) -> int: return TerrainGenerator.STONE if c.x >= r.wall else TerrainGenerator.WATER if r.wet else TerrainGenerator.AIR, 1)
	return r


func _done(r: Rig) -> void:
	MultiplayerManager.players = r.players
	r.fins.free()
	r.pets.pets.clear()
	r.pet.body.free()
	r.pets.free()
	for b: Node in r.bodies.values():
		b.free()


func test_it_swims_along_wherever_its_person_swims() -> void:
	var r := _rig()
	for i in 120:
		assert_true(r.fins.along(r.pet, 1.0 / 60.0))
	assert_true(r.pet.body.global_position.distance_to(Vector3(0, 50, 0)) < 2.5, "%s" % r.pet.body.global_position)
	for i in 240:  # down and away, as fast as anybody swims
		r.bodies[1].global_position += Vector3(0, -3, -5) / 60.0
		r.fins.along(r.pet, 1.0 / 60.0)
	assert_true(r.pet.body.global_position.distance_to(r.bodies[1].global_position) < 5.0, "%s" % r.pet.body.global_position)
	r.bodies[1].global_position += Vector3(80, 0, 0)
	r.fins.along(r.pet, 1.0 / 60.0)
	assert_true(r.pet.body.global_position.distance_to(r.bodies[1].global_position) < 3.0, "from too far it is brought over")
	# A wall between them: it goes round nothing for long, and is then brought over too.
	r.pet.body.global_position = r.bodies[1].global_position + Vector3(12, 0, 0)
	r.wall = r.bodies[1].global_position.x + 4.0
	for i in 400:
		r.fins.along(r.pet, 1.0 / 60.0)
	assert_true(r.pet.body.global_position.distance_to(r.bodies[1].global_position) < 3.0)
	# On land, told to stay, or with its person in a boat, it does as other pets do.
	r.pet.brain.sitting = true
	assert_false(r.fins.along(r.pet, 0.02))
	r.pet.brain.sitting = false
	r.sits = true
	assert_false(r.fins.along(r.pet, 0.02))
	r.sits = false
	r.wet = false
	assert_false(r.fins.along(r.pet, 0.02))
	_done(r)


func test_holding_on_to_its_fin() -> void:
	var r := _rig()
	var me: PlayerController = r.bodies[1]
	assert_eq(r.fins.handle(1, "fin"), "no", "too far")
	r.pet.body.global_position = Vector3(1.5, 50.5, 0)
	assert_eq([r.fins.handle(1, 7), r.fins.handle(1, "nobody"), r.fins.handle(A, "fin")], ["malformed", "no", "no"])
	r.fight = true
	assert_eq(r.fins.handle(1, "fin"), "fight")
	r.fight = false
	assert_eq(r.fins.handle(1, "fin"), "")
	assert_true(r.fins.holds(1) and r.fins.mine() == "fin" and r.fins.along(r.pet, 0.02))
	assert_eq(r.sent.back(), [0, &"fins_now", [[[1, "fin"]]]])
	me.global_position = Vector3(30, 20, 9)
	r.fins._process(0.02)
	assert_true(me.towed and r.pet.body.global_position.distance_to(me.global_position) < 2.2)
	# Out of the water it lets go, not at the first splash.
	r.wet = false
	r.fins.check(0.3)
	assert_true(r.fins.holds(1))
	r.fins.check(0.5)
	assert_false(r.fins.holds(1))
	r.fins._process(0.02)
	assert_false(me.towed)
	assert_eq(r.sent.back(), [0, &"fins_now", [[]]])
	r.wet = true
	r.pet.body.global_position = me.global_position
	r.fins.handle(1, "fin")
	assert_eq(r.fins.handle(1, ""), "")
	assert_false(r.fins.holds(1))
	r.fins.handle(1, "fin")
	r.pets.pets.erase("fin")  # (it was given away, or set free)
	r.fins.check(0.02)
	assert_false(r.fins.holds(1))
	r.fins.receive([["x", 1], 3, [A, "fin"]])
	assert_eq(r.fins.held, {A: "fin"})
	r.pets.pets["fin"] = r.pet
	_done(r)
