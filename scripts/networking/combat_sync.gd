class_name CombatSync
extends Node
## S22-2: fighting on Lightspire. The HOST runs the rules (CrystalFight): where the crystal creatures are, what each blow, arrow and shield
## does, and whom they reach (HealthSync). Two kinds of fights:
##   - packs that come up out of the ground near whoever walks about where it is dark;
##   - the great spire (S22-5): its wardens, and then the Nightglass, in three stages. Whoever is there when it shatters is thanked.
##   - waves, while a spire wakes: it only burns once they are beaten. If nobody is left standing there it falls asleep again, the shards
##     come back, and the next try goes on with the wave that was reached.
## In Peaceful they sleep: nothing comes, and spires wake by themselves. Weapons work everywhere, but strike only these and gloomwisps:
## never a pet, a villager or another player. Nothing here is saved.
##
##   C -> H   req_swing(forward, strong)      I swing my light blade
##   C -> H   req_guard(up)                   I hold up my shield, or let it sink
##   C -> H   req_step()                      I step quickly aside
##   C -> H   req_loose(forward, power)       I loose an arrow, the bow drawn this far (0..1)
##   H -> C   combat_prize(circlet, full)     the great spire is won: what is yours (circlet: that too; full: some of it waits for room)
##   H -> C   combat_state(foes)              CrystalFight.state(), twelve a second to those near
##   H -> C   combat_events(list)             CrystalFight.events, to those near
##   H -> C   combat_arrow(id, from, vel, by) an arrow flies: every peer works out its way until an event says where it ended
##   H -> C   combat_shield(power, broken)    what your shield can still take
##   H -> C   combat_knock(impulse, hurts)    you were struck
##   H -> all combat_waves(spire, wave, of, left)  how far the fight for a spire is (-1: none)
##
## Debug: /fight brings a pack, /fight lancer one lancer, /arms gives you everything (host).

signal knocked(impulse: Vector3, hurts: int)
## Every peer: [[what, id, where], ...] (CrystalFight.events).
signal happened(events: Array)
## HOST: an arrow of light has struck a wall or the ground at `at` (S22-6: LightWorks).
signal arrow_ended(at: Vector3)
signal arrow_flies(id: int, from: Vector3, vel: Vector3, by: int)
## Every peer: a wave has begun (`wave` from 0), or all are beaten (wave == of), or it was given up (spire -1).
signal waves_changed
## This peer: something to say to the player here ("ui.combat.<what>").
signal told(what: String)
## This peer: the great spire is won, and the player here was there.
signal prize(circlet: bool, full: bool)
## HOST. `peer` has been given something to wear.
signal keepsake_given(peer: int)

const TICK := 0.05
const EVERY := 0.083
const SEEN := 90.0
## Packs: the first after so long in the dark, then between these; so far away; and none while others are this near.
const FIRST_PACK := 7.0
const NEXT_PACK := Vector2(20.0, 34.0)
const PACK_NEAR := 13.0
const PACK_FAR := 20.0
const CROWDED := 40.0
## Waves: who stands this near the heart holds it; between two waves; and given up after so long with nobody there.
const HOLDS := 42.0
const BREATHER := 3.0
const GIVEN_UP := 9.0
## At the great spire it takes longer: from the nearest camp it is a long way back.
const GIVEN_UP_GREAT := 28.0
const THANKS := {"light_shard": 24, "skystone": 4}
const KEEPSAKE := "spire_circlet"
const ONE_EVERY := 0.4
## Everybody this near to one that is shattered is given its shards.
const SHARE := 26.0
const SHARD := "light_shard"
const NEAR_FOR_USE := 14.0
## S23-3: `waves.spire` of the fight at the Wreck of the Storm Isles.
const STORM := 20
## S23-4: and of the one on the Eye (WrightSync).
const EYE := 21
## S24-2: and of the one for the light of Bellhaven's harbour (TideSync).
const DEEP := 22
## S24-3: and of the one with the Salvor (SalvorSync). Whoever is this near its middle, between the city and the harbour, holds it.
const SALVAGE := 23
const SALVAGE_HOLDS := 66.0
## S25-3: and of the one on the top of Hoarfell (RimeSync). Whoever has been swept down a step still holds it.
const RIME := 24
const RIME_HOLDS := 64.0
## S27-3: and of the one in the Sink of Sandhallow (GiltSync).
const GILT := 25
## S28-4: Corvin Glede, in the hall of the six stones (GledeSync).
const GLEDE := 26

var is_host := true
var local_peer := 1
var world_seed := 0
var building: BuildingController
var spires: LightspireSync
## S23-3. Optional.
var storm: StormSync
var wright: WrightSync
var tides: TideSync
var salvor: SalvorSync
var frost: FrostSync
var rime: RimeSync
## S27-2.
var dunes: DuneSync
var gilt: GiltSync
var glede: GledeSync
## S28-2.
var deep: DeepGround
## Callable() -> {peer: Node3D}.
var bodies: Callable
## HOST. Callable(peer) -> bool: dazed, on a break, in a story scene: nobody goes after them.
var out_of_it: Callable
## HOST. Callable(peer, half hearts).
var hurt: Callable
## HOST. Callable() -> String: the world's difficulty.
var level: Callable
## HOST. Callable(from, to, by) -> bool: an arrow has struck something else (a gloomwisp).
var other: Callable
var transport: Callable
## HOST. Callable(peer) -> String: their player ID; and who owns what to wear.
var id_for: Callable
var accessories: AccessoryStore

var fight := CrystalFight.new()
## Every peer. id -> CrystalFight.read_state's; how old it is; and my shield.
var shown: Dictionary = {}
var shield := 1.0
var shield_broken := false
## Every peer. {spire, wave, of, left} while a spire is fought for, or {}.
var waves: Dictionary = {}

var _tick := 0.0
var _since := 0.0
var _silent := 0.0
var _second := 0.0
var _pack_wait: Dictionary = {}  # HOST. peer -> seconds
var _kept: Dictionary = {}       # HOST. peer -> what their armour has kept back
var _reached: Dictionary = {}    # HOST. spire -> the wave that was reached
var _queue: Array[String] = []   # HOST. still to come up in this wave
var _pause := 0.0
var _nobody := 0.0
var _my_step := 0.0
var _thanks := Thanks.new()
var rng := RandomNumberGenerator.new()


func setup(p_building: BuildingController, p_seed: int, p_spires: LightspireSync, host_mode: int) -> void:
	building = p_building
	world_seed = p_seed
	spires = p_spires
	is_host = host_mode == 1
	rng.randomize()
	if is_host:
		fight.floor_at = ground
		fight.allowed = is_dark
		fight.sandy = func(at: Vector3) -> bool: return PalmFan.is_loose(building.block_at(Vector3i((at - Vector3(0, 0.4, 0)).floor())))
		fight.wall = wall
		fight.other = other
		spires.hold = begin_waves
	spires.woke.connect(_on_woke)


# --- Host -------------------------------------------------------------------------------------------

func _level() -> String:
	return str(level.call()) if level.is_valid() else Difficulty.NORMAL


func peaceful() -> bool:
	return _level() == Difficulty.PEACEFUL


## Is `at` on the island, where no spire burns?
func is_dark(at: Vector3) -> bool:
	var x := floori(at.x)
	var z := floori(at.z)
	return Lightspire.on(world_seed, x, z) and not Lightspire.is_lit(world_seed, x, z) or storm != null and (storm.is_wild(at) or waves.get("spire") == EYE and StormIsles.on_eye(world_seed, at)) or tides != null and tides.is_wild(at) or frost != null and frost.is_wild(at) or waves.get("spire") == RIME and rime.on_top(at) or dunes != null and dunes.is_wild(at) or waves.get("spire") == GILT and gilt.on_sink(at) or waves.get("spire") == GLEDE and glede.in_hall(at) or deep != null and deep.is_wild(at)


## The ground to stand on at `at`: under water the sea bed is that too (S24-2).
func ground(at: Vector3, reach: int) -> float:
	if tides != null and Bellhaven.deep_down(world_seed, at):
		return DeepPlaces.bed(at, reach, func(c: Vector3i) -> bool: return BuildingController.is_solid(building.block_at(c)))
	return RaidSync.ground(building, at, reach)


## Where something solid is on the way from `from` to `to`, or null.
func wall(from: Vector3, to: Vector3) -> Variant:
	if waves.get("spire") == RIME:  # (S25-3: the slabs of ice in the air)
		var way := from.direction_to(to)
		for i in mini(rime.slabs.size(), rime.spots.size()):
			var far := Rimewarden.meets(rime.spots[i], from, way) if rime.slabs[i] != Rimewarden.FALLEN else INF
			if far < from.distance_to(to):
				to = from + way * maxf(far - 0.1, 0.0)
				var before: Variant = _wall_of_blocks(from, to)
				return before if before != null else to
	if waves.get("spire") == GILT:  # (S27-3: the old columns)
		var way := from.direction_to(to)
		for i in gilt.up.size():
			var far := Borer.meets(gilt.spots[i], from, way) if gilt.up[i] else INF
			if far < from.distance_to(to):
				return from + way * maxf(far - 0.1, 0.0)
	return _wall_of_blocks(from, to)


func _wall_of_blocks(from: Vector3, to: Vector3) -> Variant:
	var n := maxi(ceili(from.distance_to(to) / 0.25), 1)
	var last := from
	for i in range(1, n + 1):
		var p := from.lerp(to, float(i) / n)
		var id := building.block_at(Vector3i(p.floor()))
		if id != TerrainGenerator.AIR and not BlockLibrary.walk_through(id) and not BlockLibrary.is_leaves(id):
			return last
		last = p
	return null


func _people(all: Dictionary) -> Dictionary:
	var out := {}
	for peer: int in all:
		if is_instance_valid(all[peer]) and not (out_of_it.is_valid() and bool(out_of_it.call(peer))):
			out[peer] = (all[peer] as Node3D).global_position
	return out


func _process(delta: float) -> void:
	_my_step = maxf(_my_step - delta, 0.0)
	if building == null:
		return
	if not is_host:
		_silent += delta
		if _silent > 2.0 and not shown.is_empty():
			shown = {}  # (too far away to be told)
		return
	_tick += delta
	while _tick >= TICK:
		_tick -= TICK
		step(TICK)
	_since += delta
	if _since >= EVERY:
		_since = 0.0
		broadcast()


## HOST. One step of everything.
func step(delta: float) -> void:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	var people := _people(all)
	var now := Difficulty.crystal(_level())
	fight.tough = now.tough
	fight.fast = now.fast
	fight.hard = now.hard
	fight.stay = not waves.is_empty()
	if peaceful():
		for f: CrystalFight.Foe in fight.foes.values():
			f.again = false
			fight.sink(f)
	else:
		_run_waves(delta, people)
		_second += delta
		if _second >= 1.0:
			_second -= 1.0
			_thanks.building = building
			_thanks.tick()
			_roam(people)
	if fight.foes.is_empty() and fight.embers.is_empty() and fight.arrows.is_empty() and fight.hands.is_empty():
		return
	var looks := {}
	for peer: int in people:
		looks[peer] = -(all[peer] as Node3D).global_basis.z
	fight.ropes = _ropes(all, people)
	fight.hooks.clear()
	if waves.get("spire") == RIME:
		for peer: int in people:
			var p := all[peer] as PlayerController
			if p != null and p.hook != Vector3.ZERO:
				fight.hooks[peer] = p.hook
	fight.step(delta, people, looks)
	for hit: Array in fight.hits:
		_strike(hit)
	fight.hits.clear()
	for gone: Array in fight.fallen:
		_share(gone, people)
	fight.fallen.clear()
	_tell_events(all)


## HOST. Who hangs on a rope over Hoarfell, and where it holds (S25-2).
func _ropes(all: Dictionary, people: Dictionary) -> Dictionary:
	var out := {}
	if frost == null:
		return out
	for peer: int in people:
		var p := all[peer] as PlayerController
		if p != null and p.hook != Vector3.ZERO and (frost.is_wild(people[peer]) or waves.get("spire") == RIME) and is_nan(ground(people[peer], 1)):
			out[peer] = p.hook
	return out


func _strike(hit: Array) -> void:
	var peer: int = hit[0]
	var points: int = hit[3]
	var inv: Inventory = building.inventories.get(peer)
	if inv != null and inv.count(LightWeapons.ARMOR) > 0:
		var got := LightWeapons.through_armor(points, float(_kept.get(peer, 0.0)))
		points = got[0]
		_kept[peer] = got[1]
	if hurt.is_valid() and points > 0:
		hurt.call(peer, points)
	var impulse := (hit[1] as Vector3) * CrystalFight.num(hit[2], "push") + Vector3(0, maxf(CrystalFight.num(hit[2], "lift"), 3.0), 0)
	if peer == local_peer:
		knocked.emit(impulse, points)
	else:
		_send(peer, &"combat_knock", [impulse, points])


## Everybody who was there is given what is left of it.
func _share(gone: Array, people: Dictionary) -> void:
	for peer: int in people:
		var inv: Inventory = building.inventories.get(peer)
		if inv != null and (people[peer] as Vector3).distance_to(gone[1]) < SHARE:
			inv.add(SHARD, int(CrystalFight.num(gone[0], "drops")))


func _tell_events(all: Dictionary) -> void:
	if fight.events.is_empty():
		return
	var list := fight.events.duplicate()
	fight.events.clear()
	for e: Array in list:
		if e[0] == "arrow":
			arrow_ended.emit(e[2])
	for peer: int in all:
		if peer != local_peer and is_instance_valid(all[peer]):
			var at := (all[peer] as Node3D).global_position
			if list.any(func(e: Array) -> bool: return (e[2] as Vector3).distance_to(at) < SEEN):
				_send(peer, &"combat_events", [list])
		if list.any(func(e: Array) -> bool: return e[0] in ["block", "broken", "parry"]):
			_tell_shield(peer)
	happened.emit(list)


func _tell_shield(peer: int) -> void:
	var h := fight.hands_of(peer)
	if peer == local_peer:
		shield = h.power
		shield_broken = h.broken
	else:
		_send(peer, &"combat_shield", [h.power, h.broken])


## HOST. Tells those near where they all are.
func broadcast() -> void:
	var mine := fight.state()
	shown = CrystalFight.read_state(mine)
	if mine.is_empty() and _silent < 0.0:
		return
	_silent = -1.0 if mine.is_empty() else 0.0  # (once more when there are none left)
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if peer != local_peer and is_instance_valid(all[peer]):
			var near := fight.state((all[peer] as Node3D).global_position, SEEN)
			_send(peer, &"combat_state", [near])


## HOST. A spot to come up at, between `near` and `far` from `at`; or null.
func spot_near(at: Vector3, near: float, far: float) -> Variant:
	for k in 14:
		var p := at + Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(near, far)
		if not is_dark(p):
			continue
		var y := ground(p, 7)
		if not is_nan(y):
			return Vector3(p.x, y, p.z)
	return null


## HOST. The same for one of `kind`: a fish wants free water, no ground.
func spot_for(kind: String, at: Vector3, near: float, far: float) -> Variant:
	if kind == FrostFoes.SHEARWING:  # (S25-2: from above)
		var p := at + Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(near, far)
		return p + Vector3(0, FrostFoes.HIGH, 0) if is_dark(p) else null
	if kind == SandFoes.DELVER:
		for k in 6:
			var p: Variant = spot_near(at, near, far)
			if p != null and bool(fight.sandy.call(p)):
				return p
		return null
	if kind != CrystalFight.LURELING:
		return spot_near(at, near, far)
	for k in 14:
		var p := at + Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(near, far) + Vector3(0, rng.randf_range(-1.0, 2.5), 0)
		if is_dark(p) and BlockLibrary.is_water(building.block_at(Vector3i(p.floor()))) and wall(at + Vector3(0, 1.2, 0), p + Vector3(0, 0.6, 0)) == null:
			return p
	return null


## HOST. Once a second: does a pack come up near somebody?
func _roam(people: Dictionary) -> void:
	for peer: int in _pack_wait.keys():
		if not people.has(peer) or not is_dark(people[peer]):
			_pack_wait.erase(peer)
	if not waves.is_empty() or spires != null and spires.waking >= 0:
		return
	for peer: int in people:
		var at: Vector3 = people[peer]
		if not is_dark(at) or at.y < TerrainGenerator.SEA_LEVEL - 2 and not (tides != null and tides.is_wild(at)) and not (deep != null and deep.is_wild(at)):
			continue
		if fight.foes.values().any(func(f: CrystalFight.Foe) -> bool: return f.pos.distance_to(at) < CROWDED):
			_pack_wait[peer] = rng.randf_range(NEXT_PACK.x, NEXT_PACK.y)
			continue
		_pack_wait[peer] = float(_pack_wait.get(peer, FIRST_PACK)) - 1.0
		if _pack_wait[peer] > 0.0:
			continue
		var near := people.values().filter(func(p: Vector3) -> bool: return p.distance_to(at) < CROWDED).size()
		pack(at, near)
		if at.y < Underhaven.FROM:
			_pack_wait[peer] = rng.randf_range(NEXT_PACK.x, NEXT_PACK.y) * 1.6


## HOST. A pack comes up around `at`, for so many players. Returns how many there are of them.
func pack(at: Vector3, players: int, only: String = "") -> int:
	var kinds: Array[String] = []
	for i in rng.randi_range(2, 3) + players - 1:
		kinds.append(CrystalFight.SHARDLING)
	if rng.randf() < 0.35:
		kinds[0] = CrystalFight.LANCER
	var isle := StormTowers.isle_of(world_seed, at) if storm != null else 0
	if isle > 0:
		kinds = StormTowers.pack(isle, kinds.size(), rng)
	if tides != null and tides.is_wild(at):
		kinds = TideSync.pack(players, rng)
	if frost != null and frost.is_wild(at):
		kinds = FrostTrials.pack(FrostSync.step_of(at), players, not fight.ropes.is_empty(), rng)
	if dunes != null and dunes.is_wild(at):
		kinds = SandTrials.pack(players, rng)
	if deep != null and deep.is_wild(at):
		kinds = DeepFoes.pack(DeepLands.kind_at(world_seed, floori(at.x), floori(at.z)), players, rng)
	if only != "":
		kinds = [only]
	var middle: Variant = spot_for(kinds[0], at, PACK_NEAR, PACK_FAR)
	if middle == null:
		return 0
	var n := 0
	for kind in kinds:
		var p: Variant = spot_for(kind, middle, 0.5, 4.5)
		if p != null and fight.rise(kind, p) > 0:
			n += 1
	return n


# --- Host: the waves ----------------------------------------------------------------------------------

## HOST. Spire `i` has been given its shards. True: it is fought for, and waits (LightspireSync.hold).
func begin_waves(i: int) -> bool:
	var of := int(Difficulty.crystal(_level()).waves)
	if of <= 0:
		return false
	if i == EYE:
		of = GaleWalker.STAGES
	if i == SALVAGE:
		of = Salvor.WAVES
	if i == RIME:
		of = Rimewarden.WAVES
	if i == GILT:
		of = Borer.WAVES
	if i == GLEDE:
		of = Lampeater.WAVES
	if i == Lightspire.GREAT:
		of = CrystalFight.GREAT_WAVES
	waves = {"spire": i, "wave": mini(int(_reached.get(i, 0)), of - 1), "of": of, "left": 0}
	_pause = BREATHER
	_nobody = 0.0
	_queue.clear()
	_next_wave()
	return true


## Where one of `kind` comes in the fight with the Salvor, or null.
func _salvage_spot(kind: String, people: Dictionary) -> Variant:
	if kind == Salvor.CLAMP:
		return Salvor.clamp_at(world_seed, _queue.count(kind) - 1)
	var harbour := DeepPlaces.spot(world_seed, DeepPlaces.HARBOUR)
	if kind == Salvor.KIND:
		return spot_near(harbour, 5.0, 11.0)
	var out := people.values().filter(is_dark)  # (the fish come to whoever is outside)
	return spot_for(kind, (out[rng.randi() % out.size()] as Vector3) if not out.is_empty() else harbour + Vector3(0, 2, 0), 8.0, 15.0)


## Where one of `kind` comes in the fight on the top of Hoarfell, or null.
func _rime_spot(kind: String) -> Variant:
	if kind == Rimewarden.KIND and int(waves.wave) == 0 and not fight.slabs.is_empty():
		return fight.slabs[fight.slabs.size() / 2].at
	return spot_near(heart_of(RIME), 7.0, 16.0)


## Where one of `kind` comes in the fight in the Sink, or null.
func _gilt_spot(kind: String) -> Variant:
	var at := heart_of(GILT)
	if kind != Borer.KIND:
		return spot_for(kind, at, 9.0, 16.0)
	if int(waves.wave) > 0:
		return at
	var p := at + Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * Borer.ROUND
	var y := ground(p + Vector3(0, 6, 0), 9)
	return Vector3(p.x, y if not is_nan(y) else at.y + 6.0, p.z)


## Where one of `kind` comes in the hall of the six stones, or null.
func _glede_spot(kind: String) -> Variant:
	return heart_of(GLEDE) if kind in Lampeater.KINDS else spot_for(kind, heart_of(GLEDE), 9.0, 16.0)


static func holds_of(i: int) -> float:
	return SALVAGE_HOLDS if i == SALVAGE else RIME_HOLDS if i == RIME else HOLDS


func _next_wave() -> void:
	var heart := _heart()
	var n := 0
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for at: Vector3 in _people(all).values():
		n += 1 if at.distance_to(heart) < holds_of(waves.spire) else 0
	fight.crowd = clampi(n, 1, 6)
	_queue = Lampeater.wave(waves.wave, fight.crowd) if waves.spire == GLEDE else Borer.wave(waves.wave, fight.crowd) if waves.spire == GILT else Rimewarden.wave(waves.wave, fight.crowd) if waves.spire == RIME else Salvor.wave(waves.wave, fight.crowd) if waves.spire == SALVAGE else TideSync.wave(waves.wave, fight.crowd) if waves.spire == DEEP else StormTowers.wave(waves.wave, fight.crowd) if waves.spire == STORM else GaleWalker.wave(waves.wave, fight.crowd) if waves.spire == EYE else CrystalFight.great_wave(waves.wave, fight.crowd) if waves.spire == Lightspire.GREAT else CrystalFight.wave(waves.wave, fight.crowd)
	waves.left = _queue.size()
	_tell_waves()


func _heart() -> Vector3:
	return heart_of(waves.spire)


## Every peer. Where spire `i` is fought for.
func heart_of(i: int) -> Vector3:
	if i == EYE:
		return StormTowers.eye_ground(world_seed)
	if i == DEEP:
		return DeepPlaces.spot(world_seed, DeepPlaces.HARBOUR)
	if i == SALVAGE:
		return DeepPlaces.spot(world_seed, DeepPlaces.HARBOUR).lerp(Vector3(Bellhaven.square_spot(world_seed)), 0.42)
	if i == RIME:
		return RimeSync.middle(world_seed)
	if i == GILT:
		return Borer.middle(world_seed)
	if i == GLEDE:
		return GledeSync.middle(world_seed)
	return StormTowers.brake(world_seed) if i == STORM else Vector3(Lightspire.sites(world_seed)[i].heart) + Vector3(0.5, 0, 0.5)


func _run_waves(delta: float, people: Dictionary) -> void:
	if waves.is_empty():
		return
	var holds := holds_of(waves.spire)
	if waves.spire < STORM and (spires.waking != waves.spire or not spires.held):
		_end_waves()
		return
	var heart := _heart()
	if people.values().any(func(at: Vector3) -> bool: return at.distance_to(heart) < holds):
		_nobody = 0.0
	else:
		_nobody += delta
		if _nobody > (GIVEN_UP_GREAT if waves.spire in [Lightspire.GREAT, EYE, DEEP, SALVAGE, RIME, GILT, GLEDE] else GIVEN_UP):
			_reached[waves.spire] = waves.wave
			for f: CrystalFight.Foe in fight.foes.values():
				f.again = false
				fight.sink(f)
			var was: int = waves.spire
			if was < STORM:
				spires.fall_asleep()
			_end_waves()
			if was == STORM:
				storm.fought(false)
			elif was == EYE:
				wright.fought(false)
			elif was == DEEP:
				tides.fought(false)
			elif was == SALVAGE:
				salvor.fought(false)
			elif was == RIME:
				rime.fought(false)
			elif was == GILT:
				gilt.fought(false)
			elif was == GLEDE:
				glede.fought(false)
			return
	_pause -= delta
	if _pause > 0.0:
		return
	if not _queue.is_empty():
		_pause = ONE_EVERY
		var at: Variant = _glede_spot(_queue[0]) if waves.spire == GLEDE else _gilt_spot(_queue[0]) if waves.spire == GILT else _rime_spot(_queue[0]) if waves.spire == RIME else _salvage_spot(_queue[0], people) if waves.spire == SALVAGE else spot_for(_queue[0], heart + Vector3(0, 1.5 if waves.spire == DEEP else 0.0, 0), 9.0, 17.0)
		var id := fight.rise(_queue[0], at) if at != null else 0
		if id > 0:
			if waves.spire == RIME:
				if CrystalFight.is_great(_queue[0]):
					Rimewarden.enter(fight, fight.foes[id], waves.wave)
			elif waves.spire == GLEDE:
				if _queue[0] in Lampeater.KINDS:
					Lampeater.enter(fight, fight.foes[id], waves.wave)
			elif waves.spire == GILT:
				if _queue[0] == Borer.KIND:
					Borer.enter(fight, fight.foes[id], waves.wave)
			elif CrystalFight.is_great(_queue[0]):
				NightGlass.enter(fight.foes[id], waves.wave - (1 if waves.spire in [Lightspire.GREAT, SALVAGE] else 0))
			_queue.pop_front()
	var left := _queue.size() + fight.foes.size()
	if left != int(waves.left):
		waves.left = left
		_tell_waves()
	if left > 0:
		return
	waves.wave += 1
	_pause = BREATHER
	if waves.wave < waves.of:
		_next_wave()
		return
	_reached.erase(waves.spire)
	if waves.spire == Lightspire.GREAT:
		_reward(heart, people)
	var was: int = waves.spire
	_end_waves()
	if was == STORM:
		storm.fought(true)
	elif was == EYE:
		wright.fought(true)
	elif was == DEEP:
		tides.fought(true)
	elif was == SALVAGE:
		salvor.fought(true)
	elif was == RIME:
		rime.fought(true)
	elif was == GILT:
		gilt.fought(true)
	elif was == GLEDE:
		glede.fought(true)
	else:
		spires.release()


## HOST. The Nightglass is no more: thanks for everybody who is there, or was a moment ago.
func _reward(heart: Vector3, _people_up: Dictionary) -> void:
	_thanks.building = building
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if not is_instance_valid(all[peer]) or (all[peer] as Node3D).global_position.distance_to(heart) > SEEN * 1.5:
			continue
		var g := _thanks.give(peer, THANKS, "")
		if not g.ok:
			continue
		var id: String = id_for.call(peer) if id_for.is_valid() else ""
		var circlet := id != "" and accessories != null and accessories.give(id, KEEPSAKE)
		if circlet:
			keepsake_given.emit(peer)
		if peer == local_peer:
			prize.emit(circlet, g.full)
		else:
			_send(peer, &"combat_prize", [circlet, g.full])


func _end_waves() -> void:
	waves = {}
	_queue.clear()
	_tell_waves()


func _tell_waves() -> void:
	for peer: int in building.inventories:
		if peer != local_peer:
			_send(peer, &"combat_waves", [waves.get("spire", -1), waves.get("wave", 0), waves.get("of", 0), waves.get("left", 0)])
	waves_changed.emit()


## Whatever stands where it is bright now (or calm: S23-3) bursts.
func _on_woke(_i: int) -> void:
	if not is_host:
		return
	for f: CrystalFight.Foe in fight.foes.values():
		if not is_dark(f.pos):
			fight.foes.erase(f.id)
			fight.events.append(["shatter", f.id, CrystalFight.middle(f)])


# --- Host: what players ask for -------------------------------------------------------------------------

func _eye(peer: int) -> Variant:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	var body: Variant = all.get(peer)
	if not body is Node3D or not is_instance_valid(body) or out_of_it.is_valid() and bool(out_of_it.call(peer)):
		return null
	return (body as Node3D).global_position + Vector3(0, 1.6, 0)


func _has(peer: int, item: String) -> bool:
	var inv: Inventory = building.inventories.get(peer)
	return inv != null and inv.count(item) > 0


static func _is_way(v: Variant) -> bool:
	return v is Vector3 and (v as Vector3).is_finite() and (v as Vector3).length() > 0.01


## HOST. How many it struck, or -1.
func handle_swing(peer: int, forward: Variant, strong: Variant) -> int:
	var eye: Variant = _eye(peer)
	if eye == null or not _is_way(forward) or not strong is bool or not (_has(peer, LightWeapons.BLADE) or _has(peer, LightWeapons.WIND_BLADE)):
		return -1
	var n := fight.swing(peer, eye, forward, strong)
	if n >= 0 and strong and _has(peer, LightWeapons.WIND_BLADE):
		fight.gust(eye, forward)
		fight.events.append(["gust", 0, (eye as Vector3) + (forward as Vector3).normalized() * 2.0])
	return n


## HOST.
func handle_guard(peer: int, up: Variant) -> bool:
	if not up is bool or up and (_eye(peer) == null or not _has(peer, LightWeapons.SHIELD)):
		return false
	return fight.guard(peer, up)


## HOST.
func handle_step(peer: int) -> bool:
	return _eye(peer) != null and fight.sidestep(peer)


## HOST.
func handle_loose(peer: int, forward: Variant, power: Variant) -> bool:
	var eye: Variant = _eye(peer)
	if eye == null or not _is_way(forward) or not (power is float and is_finite(power)) or not _has(peer, LightWeapons.BOW) or not _has(peer, LightWeapons.ARROW):
		return false
	var way := (forward as Vector3).normalized()
	var a := fight.loose(peer, eye, way, clampf(power, 0.0, 1.0))
	if a == null:
		return false
	(building.inventories[peer] as Inventory).remove(LightWeapons.ARROW, 1)
	var all: Dictionary = bodies.call()
	for p: int in all:
		if p != local_peer and is_instance_valid(all[p]) and (all[p] as Node3D).global_position.distance_to(eye) < SEEN * 1.5:
			_send(p, &"combat_arrow", [a.id, a.pos, a.vel, peer])
	arrow_flies.emit(a.id, a.pos, a.vel, peer)
	return true


# --- Every peer -----------------------------------------------------------------------------------------

func request_swing(forward: Vector3, strong: bool) -> void:
	if is_host:
		handle_swing(local_peer, forward, strong)
	else:
		_send(1, &"req_swing", [forward, strong])


func request_guard(up: bool) -> void:
	if is_host:
		handle_guard(local_peer, up)
	else:
		_send(1, &"req_guard", [up])


## True if the player here may step aside now (and does).
func request_step() -> bool:
	if _my_step > 0.0:
		return false
	_my_step = LightWeapons.num("step", "wait")
	if is_host:
		handle_step(local_peer)
	else:
		_send(1, &"req_step", [])
	return true


func request_loose(forward: Vector3, power: float) -> void:
	if is_host:
		handle_loose(local_peer, forward, power)
	else:
		_send(1, &"req_loose", [forward, power])


## Is one of them near `at`? (Then a right click is for the shield, whatever stands there.)
func danger(at: Vector3, reach: float = NEAR_FOR_USE) -> bool:
	return shown.values().any(func(f: Dictionary) -> bool: return f.act != "lurk" and (f.pos as Vector3).distance_to(at) < reach)


## For the card of what is to do here.
func goals_at(at: Vector3) -> Dictionary:
	if waves.is_empty() or at.distance_to(heart_of(waves.spire)) > HOLDS * 1.4:
		return {}
	if waves.spire == Lightspire.GREAT and int(waves.wave) > 0:
		var it: Array = shown.values().filter(func(f: Dictionary) -> bool: return f.kind == NightGlass.KIND)
		return {"title": Strings.t("combat.goal.great"), "lines": [
			{"text": Strings.t("combat.goal.stage", {"n": waves.wave, "all": NightGlass.STAGES}), "done": false},
			{"text": Strings.t("combat.goal.shell", {"n": ceili(float(it[0].whole) * 100.0) if not it.is_empty() else 100}), "done": false},
			{"text": Strings.t("combat.goal.open" if not it.is_empty() and it[0].act in ["rest", "reel", "drink"] else "combat.goal.shut"), "done": false}]}
	if waves.spire == EYE:
		var him: Array = shown.values().filter(func(f: Dictionary) -> bool: return f.kind == GaleWalker.KIND)
		var act: String = him[0].act if not him.is_empty() else ""
		return {"title": Strings.t("storm.goal.title_5"), "lines": [
			{"text": Strings.t("combat.goal.stage", {"n": int(waves.wave) + 1, "all": GaleWalker.STAGES}), "done": false},
			{"text": Strings.t("storm.goal.plates", {"n": ceili(float(him[0].whole) * 100.0) if not him.is_empty() else 100}), "done": false},
			{"text": Strings.t("storm.goal.rod" if act == "rod" else "storm.goal.open" if act in ["rest", "reel"] else "storm.goal.firm"), "done": false}]}
	return {"title": Strings.t("tide.goal.title_3" if waves.spire == DEEP else "combat.goal.title" if waves.spire != STORM else "storm.goal.title_4"), "lines": [
		{"text": Strings.t("combat.goal.wave", {"n": mini(int(waves.wave) + 1, waves.of), "all": waves.of}), "done": false},
		{"text": Strings.t("tide.goal.left" if waves.spire == DEEP else "combat.goal.left", {"n": waves.left}), "done": int(waves.left) == 0}]}


func receive_state(d: Variant) -> void:
	var got: Variant = CrystalFight.read_state(d)
	if got != null:
		shown = got
		_silent = 0.0


func receive_events(list: Variant) -> void:
	if not list is Array or (list as Array).size() > 80:
		return
	for e: Variant in list:
		if not (e is Array and (e as Array).size() == 3 and e[0] is String and e[1] is int and e[2] is Vector3 and (e[2] as Vector3).is_finite()):
			return
	happened.emit(list)


func receive_waves(i: Variant, k: Variant, of: Variant, left: Variant) -> void:
	if i is int and k is int and of is int and left is int and (i <= Lightspire.GREAT or i in [STORM, EYE, DEEP, SALVAGE, RIME, GILT, GLEDE]) and k >= 0 and of >= 0 and of < 20 and left >= 0:
		waves = {} if i < 0 or of == 0 else {"spire": i, "wave": k, "of": of, "left": left}
		waves_changed.emit()


@rpc("any_peer", "call_remote", "reliable")
func req_swing(forward: Variant, strong: Variant) -> void:
	if is_host and building != null:
		handle_swing(multiplayer.get_remote_sender_id(), forward, strong)


@rpc("any_peer", "call_remote", "reliable")
func req_guard(up: Variant) -> void:
	if is_host and building != null:
		handle_guard(multiplayer.get_remote_sender_id(), up)


@rpc("any_peer", "call_remote", "reliable")
func req_step() -> void:
	if is_host and building != null:
		handle_step(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func req_loose(forward: Variant, power: Variant) -> void:
	if is_host and building != null:
		handle_loose(multiplayer.get_remote_sender_id(), forward, power)


@rpc("authority", "call_remote", "unreliable_ordered")
func combat_state(d: Variant) -> void:
	receive_state(d)


@rpc("authority", "call_remote", "reliable")
func combat_events(list: Variant) -> void:
	receive_events(list)


@rpc("authority", "call_remote", "reliable")
func combat_arrow(id: Variant, from: Variant, vel: Variant, by: Variant) -> void:
	if id is int and by is int and from is Vector3 and vel is Vector3 and (from as Vector3).is_finite() and (vel as Vector3).is_finite():
		arrow_flies.emit(id, from, vel, by)


@rpc("authority", "call_remote", "reliable")
func combat_shield(power: Variant, broken: Variant) -> void:
	if power is float and is_finite(power) and broken is bool:
		shield = clampf(power, 0.0, 1.0)
		shield_broken = broken


@rpc("authority", "call_remote", "reliable")
func combat_knock(impulse: Variant, hurts: Variant) -> void:
	if impulse is Vector3 and (impulse as Vector3).is_finite() and hurts is int:
		knocked.emit((impulse as Vector3).limit_length(16.0), hurts)


@rpc("authority", "call_remote", "reliable")
func combat_prize(circlet: Variant, full: Variant) -> void:
	if circlet is bool and full is bool:
		prize.emit(circlet, full)


@rpc("authority", "call_remote", "reliable")
func combat_waves(i: Variant, k: Variant, of: Variant, left: Variant) -> void:
	receive_waves(i, k, of, left)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
