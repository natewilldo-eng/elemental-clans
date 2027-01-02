class_name WildSpawner
extends RefCounted
## Where wild creatures live, from the world seed: pure functions, so the same seed always gives the
## same creatures in the same places (the host places them; every player sees the host's).
##
## The world is cut into REGION x REGION squares. Each square has SLOTS spots; a spot holds a creature
## when its roll passes SLOT_CHANCE and some species lives in the biome there (PetSpecies.home_biome:
## "meadow", "grove", "highlands", "coast" or "ruinwood", from TerrainGenerator.biome_at). Never in the spawn clearing, never on a
## structure's site. At most SLOTS per square keeps numbers sensible.
##
## Each spot has a key ("w<rx>_<rz>_<slot>"), which is also the creature's pet ID while it is wild.
## A tamed creature keeps it (as its wild_key), so its spot stays empty from then on.

const REGION := 48
const SLOTS := 3
const SLOT_CHANCE := 0.75
## No wild creatures this close to the world's origin (players arrive there; Biscuit lives there).
const SPAWN_CLEAR := 20.0
## Most creatures in one pack (PetSpecies.pack): the leader at the spot, the rest close by.
const PACK_MAX := 4
## S8-8: how many creatures live in the great hall of a cave (Caves), and the biome they are told by.
const CAVE_SLOTS := 3
const CAVE := "cave"
## S23-4: how many creatures live on each of the Storm Isles once the storm is over, and what they are told by.
const STORM_SLOTS := 3
const STORM := "storm"
## S24-4: how many live in Bellhaven once the Salvor is beaten (Bellhaven.freed), and what they are told by.
const BELL_SLOTS := 4
const BELL := "bellhaven"
## S25-4: how many live on Hoarfell once its beacon burns (Hoarfell.calm), and what they are told by.
const HOAR_SLOTS := 5
const HOAR := "hoarfell"
## S27-4: how many live in Sandhallow once its spring runs (Sandhallow.green), by its oases, and what they are told by.
const SAND_SLOTS := 5
const SAND := "sandhallow"
## S28-5: those of Underhaven: in so many of the regions one lives on the floor of its caverns.
const UNDER := "underhaven"
const UNDER_SLOTS := 1
const UNDER_CHANCE := 0.3
## Most regions a caller of spots_near remembers.
const MAX_KNOWN := 2048


## The spots in region (rx, rz): [{key, pos: Vector3 (standing on the ground), species: String,
## biome: String, coat_roll: int (picks its coat: coat_roll % the species' coat count)}].
## `species_by_biome`: biome -> the species living there (see by_biome()): species IDs, or
## {id, weight, pack} to pick some more often than others and have them live in packs. A pack's other
## members stand a few blocks from the spot, with keys after the SLOTS spot keys (pack_key).
static func spots_in_region(world_seed: int, rx: int, rz: int, species_by_biome: Dictionary) -> Array:
	var out: Array = []
	for slot in SLOTS:
		var r := TerrainGenerator._hash(world_seed ^ 0x5bd1e995, rx * SLOTS + slot, rz)
		if TerrainGenerator._unit(r) >= SLOT_CHANCE:
			continue
		var x := rx * REGION + 4 + int(TerrainGenerator.roll(world_seed ^ 0x27d4eb2f, rx * 31 + slot, rz) * (REGION - 8))
		var z := rz * REGION + 4 + int(TerrainGenerator.roll(world_seed ^ 0x165667b1, rx, rz * 31 + slot) * (REGION - 8))
		if Vector2(x, z).length() < SPAWN_CLEAR or StructurePlacer.near(world_seed, x, z, 4) \
				or TerrainGenerator.is_wet(world_seed, x, z) or Ruins.occupied(world_seed, x, z) or Wilds.occupied(world_seed, x, z) or Mazes.occupied(world_seed, x, z) \
				or Caves.occupied(world_seed, x, z) or DeepWays.occupied(world_seed, x, z):
			continue
		var biome := TerrainGenerator.biome_at(world_seed, x, z)
		if biome == BELL or biome == HOAR or biome == SAND:
			continue  # (_in_city, _on_mountain)
		var ground := TerrainGenerator.height_at(world_seed, x, z)
		var kinds: Array = (species_by_biome.get(biome, []) as Array).filter(func(k: Variant) -> bool:
			var above := ground - TerrainGenerator.SEA_LEVEL
			return not k is Dictionary or above >= int(k.get("high", 0)) and above <= int(k.get("low", 999)))
		if biome == "lightspire" and not Lightspire.lit.has(Lightspire.GREAT):
			continue  # (S22-5: they come back with the light of the great spire)
		if kinds.is_empty() or not _has_room(world_seed, x, ground, z, biome):
			continue
		var kind := _pick(kinds, TerrainGenerator._unit(TerrainGenerator._hash(world_seed ^ 0x2545f491, rx * SLOTS + slot, rz)))
		out.append({"key": key_for(rx, rz, slot), "pos": Vector3(x + 0.5, ground + 1.05, z + 0.5),
			"species": kind.id, "biome": biome, "coat_roll": (r >> 4) & 0xffff})
		for m in range(1, mini(int(kind.pack), PACK_MAX)):
			var mr := TerrainGenerator._hash(world_seed ^ 0x61c88647, (rx * SLOTS + slot) * PACK_MAX + m, rz)
			var mx := x + (mr % 5) - 2 + (2 if m % 2 == 1 else -2)
			var mz := z + ((mr >> 8) % 5) - 2
			if TerrainGenerator.biome_at(world_seed, mx, mz) != biome or TerrainGenerator.is_wet(world_seed, mx, mz) or Ruins.occupied(world_seed, mx, mz) \
					or Wilds.occupied(world_seed, mx, mz) or Mazes.occupied(world_seed, mx, mz) or Caves.occupied(world_seed, mx, mz) or DeepWays.occupied(world_seed, mx, mz):
				continue
			out.append({"key": key_for(rx, rz, pack_slot(slot, m)), "pos": Vector3(mx + 0.5, TerrainGenerator.height_at(world_seed, mx, mz) + 1.05, mz + 0.5),
				"species": kind.id, "biome": biome, "coat_roll": (mr >> 4) & 0xffff})
	if species_by_biome.has(CAVE):
		_in_caves(world_seed, rx, rz, species_by_biome[CAVE], out)
	if species_by_biome.has(STORM) and StormIsles.exists() and StormIsles.calm_on.has(StormIsles.EYE):
		_on_isles(world_seed, rx, rz, species_by_biome[STORM], out)
	if species_by_biome.has(BELL) and Bellhaven.exists() and Bellhaven.freed:
		_in_city(world_seed, rx, rz, species_by_biome[BELL], out)
	if species_by_biome.has(HOAR) and Hoarfell.exists() and Hoarfell.calm:
		_on_mountain(world_seed, rx, rz, species_by_biome[HOAR], out)
	if species_by_biome.has(SAND) and Sandhallow.exists() and Sandhallow.green:
		_by_oases(world_seed, rx, rz, species_by_biome[SAND], out)
	if species_by_biome.has(UNDER) and Underhaven.exists():
		_in_caverns(world_seed, rx, rz, species_by_biome[UNDER], out)
	return out


## S28-5: one in some of the regions, on dry, level ground among the mushrooms: in no ruin, no crevasse and not where it is hot.
static func _in_caverns(world_seed: int, rx: int, rz: int, kinds: Array, out: Array) -> void:
	if TerrainGenerator.roll(world_seed ^ 0x7c31a9d, rx, rz) > UNDER_CHANCE:
		return
	for tries in 14:
		var r := TerrainGenerator._hash(world_seed ^ 0x3d5e91b7, rx * 64 + tries, rz)
		var x := rx * REGION + 3 + r % (REGION - 6)
		var z := rz * REGION + 3 + (r >> 9) % (REGION - 6)
		var h := Underhaven.hollow(world_seed, x, z)
		if h.x <= Underhaven.LAKE + 1 or h.y - h.x < 8 or DeepHolds.clears(world_seed, Vector2i(x, z)) or not DeepWays.near(world_seed, Vector2(x, z), 12.0).is_empty():
			continue
		var y := _open_ground(world_seed, Vector3i(x, h.x + 1, z))
		if y == 0 or not TerrainGenerator.block_at(world_seed, x, y - 1, z) in [TerrainGenerator.PALE_CRUST, TerrainGenerator.DARK_LOAM, TerrainGenerator.DEEP_STONE]:
			continue
		out.append({"key": key_for(rx, rz, SLOTS + SLOTS * PACK_MAX + CAVE_SLOTS + STORM_SLOTS + BELL_SLOTS + HOAR_SLOTS + SAND_SLOTS), "pos": Vector3(x + 0.5, y + 0.05, z + 0.5),
			"species": _pick(kinds, TerrainGenerator._unit(r)).id, "biome": UNDER, "coat_roll": (r >> 4) & 0xffff})
		return


## S27-4: the creatures of Sandhallow, one by each of its first oases that lies in this region.
static func _by_oases(world_seed: int, rx: int, rz: int, kinds: Array, out: Array) -> void:
	var all := Sandhallow.pools(world_seed)
	for i in mini(all.size(), SAND_SLOTS):
		if floori(all[i].x / REGION) != rx or floori(all[i].z / REGION) != rz:
			continue
		for tries in 50:
			var r := TerrainGenerator._hash(world_seed ^ 0x19c5b3e7, rx * 512 + i * 64 + tries, rz)
			var off := Vector2.from_angle(TerrainGenerator._unit(r) * TAU) * (7.0 + tries * 0.12)
			var cell := Vector3i(floori(all[i].x + off.x), 0, floori(all[i].z + off.y))
			cell.y = TerrainGenerator.height_at(world_seed, cell.x, cell.z)
			var y := _open_ground(world_seed, cell)
			if y == 0 or floori(float(cell.x) / REGION) != rx or floori(float(cell.z) / REGION) != rz:
				continue
			out.append({"key": key_for(rx, rz, SLOTS + SLOTS * PACK_MAX + CAVE_SLOTS + STORM_SLOTS + BELL_SLOTS + HOAR_SLOTS + i), "pos": Vector3(cell.x + 0.5, y + 0.05, cell.z + 0.5), "species": _pick(kinds, TerrainGenerator._unit(r)).id,
				"biome": SAND, "coat_roll": (r >> 4) & 0xffff})
			break


## S25-4: the creatures of Hoarfell, if its middle is in this region: three on the lowest step, one on the next, and one on the top.
static func _on_mountain(world_seed: int, rx: int, rz: int, kinds: Array, out: Array) -> void:
	var c := Hoarfell.middle(world_seed)
	if floori(float(c.x) / REGION) != rx or floori(float(c.y) / REGION) != rz:
		return
	var stood: Array[Vector3] = []
	for i in HOAR_SLOTS:
		var step := 0 if i < 3 else 1 if i == 3 else 3
		var inner: float = Hoarfell.EDGES[step + 1] if step < 3 else 6.0
		for tries in 60:
			var r := TerrainGenerator._hash(world_seed ^ 0x4e6b21d5, rx * 512 + i * 64 + tries, rz)
			var off := Vector2.from_angle(TerrainGenerator._unit(r) * TAU) * lerpf(inner + 4.0, Hoarfell.EDGES[step] - 4.0, float((r >> 8) % 1000) / 1000.0)
			var cell := Vector3i(c.x + roundi(off.x), Hoarfell.LEVELS[step], c.y + roundi(off.y))
			var y := _open_ground(world_seed, cell)
			var at := Vector3(cell.x + 0.5, y + 0.05, cell.z + 0.5)
			if y == 0 or stood.any(func(o: Vector3) -> bool: return o.distance_to(at) < 14.0):
				continue
			out.append({"key": key_for(rx, rz, SLOTS + SLOTS * PACK_MAX + CAVE_SLOTS + STORM_SLOTS + BELL_SLOTS + i), "pos": at, "species": _pick(kinds, TerrainGenerator._unit(r)).id, "biome": HOAR, "coat_roll": (r >> 4) & 0xffff})
			stood.append(at)
			break


## The height to stand at near `cell`, if there is room for something big with firm ground all round; else 0.
static func _open_ground(world_seed: int, cell: Vector3i) -> int:
	for y in range(cell.y + 4, cell.y - 3, -1):
		if not BuildingController.is_solid(TerrainGenerator.block_at(world_seed, cell.x, y - 1, cell.z)):
			continue
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				if not BuildingController.is_solid(TerrainGenerator.block_at(world_seed, cell.x + dx, y - 1, cell.z + dz)) and not BuildingController.is_solid(TerrainGenerator.block_at(world_seed, cell.x + dx, y - 2, cell.z + dz)):
					return 0
				for up in range(1, 4):
					if BuildingController.is_solid(TerrainGenerator.block_at(world_seed, cell.x + dx, y + up, cell.z + dz)):
						return 0
		return y
	return 0


## S24-4: the creatures of Bellhaven, if its middle is in this region: about its square and streets.
static func _in_city(world_seed: int, rx: int, rz: int, kinds: Array, out: Array) -> void:
	var c := Bellhaven.middle(world_seed)
	if floori(float(c.x) / REGION) != rx or floori(float(c.y) / REGION) != rz:
		return
	var stood: Array[Vector3] = []
	for tries in 80:
		var r := TerrainGenerator._hash(world_seed ^ 0x2b9d17c3, rx * 128 + tries, rz)
		var off := Vector2.from_angle(TerrainGenerator._unit(r) * TAU) * (8.0 + float((r >> 8) % 1000) / 1000.0 * 18.0)
		var cell := Vector3i(c.x + roundi(off.x), Bellhaven.FLOOR + 1, c.y + roundi(off.y))
		var at := Vector3(cell) + Vector3(0.5, 0.05, 0.5)
		if not Bellhaven.in_dome(world_seed, at + Vector3.UP) or stood.any(func(o: Vector3) -> bool: return o.distance_to(at) < 8.0) or not _dry(world_seed, cell) \
				or BuildingController.is_solid(TerrainGenerator.block_at(world_seed, cell.x, cell.y, cell.z)) or BuildingController.is_solid(TerrainGenerator.block_at(world_seed, cell.x, cell.y + 1, cell.z)):
			continue
		out.append({"key": key_for(rx, rz, SLOTS + SLOTS * PACK_MAX + CAVE_SLOTS + STORM_SLOTS + stood.size()), "pos": at, "species": _pick(kinds, TerrainGenerator._unit(r)).id, "biome": BELL, "coat_roll": (r >> 4) & 0xffff})
		stood.append(at)
		if stood.size() >= BELL_SLOTS:
			return


## S8-8: the creatures of a cave whose great hall is in this region. They stand about in its chambers, well apart.
static func _in_caves(world_seed: int, rx: int, rz: int, kinds: Array, out: Array) -> void:
	var middle := Vector2(rx + 0.5, rz + 0.5) * REGION
	for c: Dictionary in Caves.near(world_seed, middle, REGION):
		if floori(float(c.center.x) / REGION) != rx or floori(float(c.center.y) / REGION) != rz:
			continue
		var stood: Array[Vector3] = []
		for i in CAVE_SLOTS:
			var r := TerrainGenerator._hash(world_seed ^ 0x3a8f05c5, rx * CAVE_SLOTS + i, rz)
			for tries in 12:
				var cell: Vector3i = c.open[(r + tries * 7919) % (c.open as Array).size()]
				var at := Vector3(cell) + Vector3(0.5, 0.05, 0.5)
				if stood.any(func(o: Vector3) -> bool: return o.distance_to(at) < 5.0) or not _dry(world_seed, cell):
					continue
				stood.append(at)
				var kind := _pick(kinds, TerrainGenerator._unit(r))
				out.append({"key": key_for(rx, rz, SLOTS + SLOTS * PACK_MAX + i), "pos": at, "species": kind.id, "biome": CAVE, "coat_roll": (r >> 4) & 0xffff})
				break
		return


## S23-4: the creatures of a Storm Isle whose middle is in this region: on its grass, away from its edge. (Not on the Anvil and the Eye: bare rock.)
static func _on_isles(world_seed: int, rx: int, rz: int, kinds: Array, out: Array) -> void:
	for one: Dictionary in StormIsles.isles(world_seed):
		if one.id in [StormTowers.ANVIL, StormIsles.EYE] or floori(float(one.at.x) / REGION) != rx or floori(float(one.at.y) / REGION) != rz:
			continue
		var n := 0
		for tries in 40:
			var r := TerrainGenerator._hash(world_seed ^ 0x7c31e5a9, rx * 64 + tries, rz)
			var off := Vector2.from_angle(TerrainGenerator._unit(r) * TAU) * (5.0 + float((r >> 8) % 1000) / 1000.0 * float(one.radius) * 0.5)
			var x := int(one.at.x) + roundi(off.x)
			var z := int(one.at.y) + roundi(off.y)
			var y := StormIsles.surface(world_seed, one, x, z)
			if StormIsles.out_of(world_seed, one, x, z) > 0.7 or not BuildingController.is_solid(TerrainGenerator.block_at(world_seed, x, y, z)) \
					or BuildingController.is_solid(TerrainGenerator.block_at(world_seed, x, y + 1, z)) or BuildingController.is_solid(TerrainGenerator.block_at(world_seed, x, y + 2, z)):
				continue
			var kind := _pick(kinds, TerrainGenerator._unit(r))
			out.append({"key": key_for(rx, rz, SLOTS + SLOTS * PACK_MAX + CAVE_SLOTS + n), "pos": Vector3(x + 0.5, y + 1.05, z + 0.5), "species": kind.id, "biome": STORM, "coat_roll": (r >> 4) & 0xffff})
			n += 1
			if n >= STORM_SLOTS:
				return


static func _dry(world_seed: int, cell: Vector3i) -> bool:
	return not BlockLibrary.is_water(TerrainGenerator.block_at(world_seed, cell.x, cell.y, cell.z)) \
		and BuildingController.is_solid(TerrainGenerator.block_at(world_seed, cell.x, cell.y - 1, cell.z))

## S5-8: whether a creature can stand at column x, z on its ground: the coast has rocks, stacks and caves over
## its ground, and Ruinwood fallen stones. (Not asked in the older biomes, whose creatures stay where they are.)
static func _has_room(world_seed: int, x: int, ground: int, z: int, biome: String) -> bool:
	if biome != "coast" and biome != "ruinwood" and biome != "lightspire":
		return true
	return BuildingController.is_solid(TerrainGenerator.block_at(world_seed, x, ground, z)) \
		and not BuildingController.is_solid(TerrainGenerator.block_at(world_seed, x, ground + 1, z)) \
		and not BuildingController.is_solid(TerrainGenerator.block_at(world_seed, x, ground + 2, z))


## The slot number of member `m` (1..PACK_MAX-1) of the pack at `slot`.
static func pack_slot(slot: int, m: int) -> int:
	return SLOTS + slot * PACK_MAX + m


## One of `kinds` (IDs or {id, weight, pack}), chosen by `u` (0..1) in proportion to the weights.
## Returns {id, weight, pack}.
static func _pick(kinds: Array, u: float) -> Dictionary:
	var list := kinds.map(func(k: Variant) -> Dictionary:
		return k if k is Dictionary else {"id": k, "weight": 1.0, "pack": 1})
	var total := 0.0
	for k: Dictionary in list:
		total += float(k.weight)
	var at := u * total
	for k: Dictionary in list:
		at -= float(k.weight)
		if at < 0.0:
			return k
	return list[-1]


## The regions within `radius` of `center` that are not in `known`.
static func unknown_near(center: Vector3, radius: float, known: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for rx in range(floori((center.x - radius) / REGION), floori((center.x + radius) / REGION) + 1):
		for rz in range(floori((center.z - radius) / REGION), floori((center.z + radius) / REGION) + 1):
			if not known.has(Vector2i(rx, rz)):
				out.append(Vector2i(rx, rz))
	return out


## Every spot whose region lies within `radius` blocks (along the ground) of `center`. `known`: the caller's own
## memory of regions already worked out (they never change for one seed and species), filled in here.
static func spots_near(world_seed: int, center: Vector3, radius: float, species_by_biome: Dictionary, known: Dictionary = {}) -> Array:
	var out: Array = []
	var r0x := floori((center.x - radius) / REGION)
	var r1x := floori((center.x + radius) / REGION)
	var r0z := floori((center.z - radius) / REGION)
	var r1z := floori((center.z + radius) / REGION)
	var c := Vector2(center.x, center.z)
	for rx in range(r0x, r1x + 1):
		for rz in range(r0z, r1z + 1):
			var region := Vector2i(rx, rz)
			if not known.has(region):
				if known.size() >= MAX_KNOWN:
					known.clear()
				known[region] = spots_in_region(world_seed, rx, rz, species_by_biome)
			for s: Dictionary in known[region]:
				var p: Vector3 = s.pos
				if Vector2(p.x, p.z).distance_to(c) <= radius:
					out.append(s)
	return out


## biome -> [{id, weight, pack, high, low}] for the species that live there (sorted by ID), from `species`
## (id -> PetSpecies).
static func by_biome(species: Dictionary) -> Dictionary:
	var out := {}
	var ids: Array = species.keys()
	ids.sort()
	for id: String in ids:
		var s: PetSpecies = species[id]
		if not out.has(s.home_biome):
			out[s.home_biome] = []
		out[s.home_biome].append({"id": id, "weight": s.wild_weight, "pack": s.pack, "high": s.high_ground, "low": s.low_ground})
	return out


## Whether a creature of `species` lives at the spot called `key`.
static func has_spot(world_seed: int, key: String, species: String, species_by_biome: Dictionary) -> bool:
	if not is_valid_key(key):
		return false
	var parts := key.substr(1).split("_")
	return spots_in_region(world_seed, int(parts[0]), int(parts[1]), species_by_biome).any(func(s: Dictionary) -> bool:
		return s.key == key and s.species == species)


static func key_for(rx: int, rz: int, slot: int) -> String:
	return "w%d_%d_%d" % [rx, rz, slot]


## True for a key key_for() could make.
static func is_valid_key(key: String) -> bool:
	if not key.begins_with("w") or key.length() > 24:
		return false
	var parts := key.substr(1).split("_")
	return parts.size() == 3 and parts[0].is_valid_int() and parts[1].is_valid_int() and parts[2].is_valid_int() \
		and int(parts[2]) >= 0 and int(parts[2]) < SLOTS + SLOTS * PACK_MAX + CAVE_SLOTS + STORM_SLOTS + BELL_SLOTS + HOAR_SLOTS + SAND_SLOTS + UNDER_SLOTS
