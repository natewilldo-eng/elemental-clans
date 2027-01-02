extends "res://tests/base_test.gd"
## S25-4: hearthbacks: where they live and when, what they look like, and riding them: who may, how a rider goes, and when they get down.

const SEED := 12345
const A := 2
const DT := 1.0 / 60.0


func _spots() -> Array:
	var c := Hoarfell.middle(SEED)
	return WildSpawner.spots_near(SEED, Vector3(c.x, 0, c.y), 110.0, WildSpawner.by_biome(PetSpecies.load_all())).filter(func(o: Dictionary) -> bool: return o.species == "hearthback")


func test_they_live_on_the_mountain_once_the_beacon_burns() -> void:
	var was := TerrainGenerator.version
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	Hoarfell.calm = false
	assert_true(_spots().is_empty(), "not while it is dark")
	Hoarfell.calm = true
	var all := _spots()
	assert_eq(all.size(), WildSpawner.HOAR_SLOTS)
	var keys := {}
	for o: Dictionary in all:
		keys[o.key] = true
		assert_true(WildSpawner.is_valid_key(o.key) and o.biome == "hoarfell", str(o))
		assert_true(WildSpawner.has_spot(SEED, o.key, "hearthback", WildSpawner.by_biome(PetSpecies.load_all())))
		var cell := Vector3i((o.pos as Vector3).floor())
		assert_true(BuildingController.is_solid(TerrainGenerator.block_at(SEED, cell.x, cell.y - 1, cell.z)), "ground at %s" % cell)
		for up in 3:
			assert_false(BuildingController.is_solid(TerrainGenerator.block_at(SEED, cell.x, cell.y + up, cell.z)), "room at %s" % cell)
	assert_eq(keys.size(), all.size())
	assert_true(all.filter(func(o: Dictionary) -> bool: return o.pos.y < Hoarfell.LEVELS[0] + 6).size() >= 3, "one meets them without a climb")
	Hoarfell.calm = false
	TerrainGenerator.use_version(was)


func test_its_kind_and_its_look() -> void:
	var kind := PetSpecies.load_id("hearthback")
	assert_eq(kind.problems, [] as Array[String])
	assert_eq([kind.home_biome, kind.build, kind.feet, kind.taming_method], ["hoarfell", "shaggy", "claws", "food"])
	assert_true(kind.saddle > 1.0)
	for id: String in PetSpecies.load_all():
		assert_eq((PetSpecies.load_all()[id] as PetSpecies).saddle > 0.0, id in ["hearthback", "dunestilt", "lanternewt"], id)
	var registry := ItemRegistry.load_file()
	for t in kind.treats:
		assert_true(registry.has_item(t), t)
	for key: String in ["ui.interact.ride", "ui.interact.ride_off", "ui.ride.on", "ui.ride.fight", "ui.ride.low", "hook.astride", "booklet.hint.hearthback", "pet.treat.hearthback"]:
		assert_true(Strings.has(key), key)


# --- Who may ride ---------------------------------------------------------------------------------------

class Rig extends RefCounted:
	var pets := PetSync.new()
	var rides := RideSync.new()
	var bodies := {}
	var sent: Array = []
	var told: Array = []
	var pet: PetSync.Pet
	var fight := false
	var sits := false
	var roof := false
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
	r.pet.id = "barley"
	r.pet.species = PetSpecies.load_id("hearthback")
	r.pet.brain = PetBrain.new()
	r.pet.leader_id = 1
	r.pet.owner_name = "Ann"
	r.players = MultiplayerManager.players
	MultiplayerManager.players = {1: {"name": "Ann"}, A: {"name": "Ben"}}
	r.pet.body = PetBody.new()
	r.pet.body.setup(true, null, r.pet.species)
	host.add_child(r.pet.body)
	r.pet.body.set_physics_process(false)
	r.pet.body.global_position = Vector3(12, 50, 0)
	r.pets.pets["barley"] = r.pet
	r.rides.bodies = func() -> Dictionary: return r.bodies
	r.rides.busy = func(_p: int) -> bool: return r.sits
	r.rides.fighting = func(_p: int) -> bool: return r.fight
	r.rides.transport = func(peer: int, method: StringName, args: Array) -> void: r.sent.append([peer, method, args])
	r.rides.told.connect(func(what: String) -> void: r.told.append(what))
	host.add_child(r.rides)
	r.rides.set_physics_process(false)
	r.rides.set_process(false)
	r.rides.setup(r.pets, func(c: Vector3i) -> int: return TerrainGenerator.STONE if c.y < 50 or r.roof and c.y >= 52 else TerrainGenerator.AIR, 1)
	return r


func _done(r: Rig) -> void:
	MultiplayerManager.players = r.players
	r.rides.free()
	r.pets.pets.clear()
	r.pet.body.free()
	r.pets.free()
	for b: Node in r.bodies.values():
		b.free()


func test_getting_on_and_down() -> void:
	var r := _rig()
	var me: PlayerController = r.bodies[1]
	assert_eq(r.rides.handle(1, "barley"), "no", "too far")
	r.pet.body.global_position = Vector3(2, 50, 0)
	assert_eq([r.rides.handle(1, 7), r.rides.handle(1, "nobody"), r.rides.handle(A, "barley")], ["malformed", "no", "no"])
	r.roof = true
	assert_eq(r.rides.handle(1, "barley"), "low")
	r.roof = false
	r.fight = true
	assert_eq(r.rides.handle(1, "barley"), "fight")
	r.fight = false
	r.pet.brain.sitting = true
	assert_true(r.rides.can_ride("barley"))
	assert_eq(r.rides.handle(1, "barley"), "")
	assert_false(r.pet.brain.sitting, "it gets up")
	assert_false(r.rides.can_ride("barley"))
	assert_true(r.rides.rides(1) and r.rides.mine() == "barley" and r.rides.along(r.pet, DT))
	assert_eq(r.sent.back(), [0, &"rides_now", [[[1, "barley"]]]])
	assert_eq(r.told, ["low", "fight", "on"])
	me.global_position = Vector3(30, 60, 9)
	me.rotation.y = 1.0
	r.rides._process(DT)
	assert_near(me.astride, r.pet.species.saddle, 0.001)
	assert_near(r.pet.body.global_position.distance_to(me.global_position), 0.0, 0.3)
	assert_near(r.pet.body.global_rotation.y, 1.0, 0.01)
	assert_true(me.lifted() > 0.5 and EditSync.eye_of(me).y > me.global_position.y + 2.0, "one sits high")
	for why in 6:
		if why == 0:
			r.sits = true
		elif why == 1:
			r.fight = true
		elif why == 2:
			r.pet.at_home = true
		elif why == 3:
			r.pet.brain.sitting = true
		elif why == 4:
			r.pet.leader_id = A
			r.pet.owner_name = "Ben"
		else:
			r.pets.pets.erase("barley")
		r.rides.check()
		assert_false(r.rides.rides(1), "gets down: %d" % why)
		assert_eq(r.sent.back(), [0, &"rides_now", [[]]])
		r.sits = false
		r.fight = false
		r.pet.at_home = false
		r.pet.brain.sitting = false
		r.pet.leader_id = 1
		r.pet.owner_name = "Ann"
		r.pets.pets["barley"] = r.pet
		r.pet.body.global_position = me.global_position
		if why < 5:
			assert_eq(me.astride, 0.0)
			assert_eq(r.rides.handle(1, "barley"), "")
			r.rides._process(DT)
	r.rides.receive([["x", 1], 3, [A, "barley"]])
	assert_eq(r.rides.ridden, {A: "barley"})
	r.rides.receive(null)
	assert_eq(r.rides.ridden, {})
	_done(r)


func test_it_sits_in_no_jeep() -> void:
	var r := _rig()
	r.pet.body.global_position = Vector3(1, 50, 0)
	assert_eq(JeepSync.follower_near(r.pets, 1, Vector3(0, 50, 0), 9.0), "")
	r.pet.species = PetSpecies.load_id("cat")
	assert_eq(JeepSync.follower_near(r.pets, 1, Vector3(0, 50, 0), 9.0), "barley")
	_done(r)


# --- How a rider goes -------------------------------------------------------------------------------------

## A floor, and a wall `tall` blocks high from z = -8 on, of block `of`.
func _ground(tall: float, of: int) -> Dictionary:
	var g := {"nodes": []}
	for box: Array in [[Vector3(40, 2, 80), Vector3(0, -1, 0)], [Vector3(40, tall, 40), Vector3(0, tall / 2.0, -28)]]:
		var b := StaticBody3D.new()
		var s := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = box[0]
		s.shape = shape
		b.add_child(s)
		b.position = (box[1] as Vector3) + Vector3(0, 200, 0)
		host.add_child(b)
		g.nodes.append(b)
	var p: PlayerController = load("res://scenes/player/player.tscn").instantiate()
	host.add_child(p)
	p.set_physics_process(false)
	p.block_at = func(c: Vector3i) -> int: return TerrainGenerator.STONE if c.y < 200 else of if c.z < -8 and c.y < 200 + tall else TerrainGenerator.AIR
	p.waiting_for_ground = false
	p.global_position = Vector3(0, 200.05, 4)
	g.p = p
	return g


func _walk(p: PlayerController, seconds: float) -> void:
	await host.get_tree().physics_frame
	await host.get_tree().physics_frame
	Input.action_press("move_forward")
	for i in ceili(seconds / DT):
		p._physics_process(DT)
		if i % 20 == 0:
			await host.get_tree().physics_frame
	Input.action_release("move_forward")


func _clear(g: Dictionary) -> void:
	for n: Node in g.nodes + [g.p]:
		n.free()


func test_a_rider_goes_up_a_block_without_a_jump_and_climbs_ice() -> void:
	for how: Array in [[1.0, TerrainGenerator.STONE, 0.0, false], [1.0, TerrainGenerator.STONE, 1.42, true], [6.0, TerrainGenerator.BLUE_ICE, 0.0, false],
			[6.0, TerrainGenerator.BLUE_ICE, 1.42, true], [6.0, TerrainGenerator.STONE, 1.42, false]]:
		var g := _ground(how[0], how[1])
		var p: PlayerController = g.p
		p.astride = how[2]
		await _walk(p, 5.0)
		assert_eq(p.global_position.y > 200.0 + float(how[0]) - 0.1 and p.global_position.z < -9.0, how[3], "%s: %s" % [how, p.global_position])
		_clear(g)


func test_it_holds_on_to_a_wall_when_one_lets_go() -> void:
	for of: int in [TerrainGenerator.BLUE_ICE, TerrainGenerator.STONE]:
		var g := _ground(30.0, of)
		var p: PlayerController = g.p
		p.astride = 1.42
		p.global_position = Vector3(0, 220, -7.5)
		var fastest := 0.0
		await host.get_tree().physics_frame
		for i in 90:
			p._physics_process(DT)
			fastest = maxf(fastest, -p.velocity.y)
		assert_eq(fastest < 4.0, of == TerrainGenerator.BLUE_ICE, "%d: %s" % [of, fastest])
		_clear(g)


func test_a_rider_is_fast_lands_softly_and_uses_no_hook() -> void:
	var far: Array[float] = []
	for back: float in [0.0, 1.42]:
		var g := _ground(0.5, TerrainGenerator.STONE)
		var p: PlayerController = g.p
		p.global_position.z = 30.0
		p.astride = back
		await _walk(p, 2.0)
		far.append(30.0 - p.global_position.z)
		var fell: Array = []
		p.landed.connect(func(s: float) -> void: fell.append(s))
		p.on_landed(20.0)
		assert_near(fell[0], 20.0 if back == 0.0 else 20.0 * PlayerController.RIDE_SOFT, 0.01)
		var said: Array = []
		p.hook_told.connect(func(w: String) -> void: said.append(w))
		p.throw_hook()
		assert_eq(said, ["far"] if back == 0.0 else ["astride"])
		var shape := (p.get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D
		assert_eq(shape.height > 2.3, back > 0.0)
		p.astride = 0.0
		assert_near(((p.get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D).height, 1.75, 0.001)
		_clear(g)
	assert_true(far[1] > far[0] * 1.25, "%s" % [far])
