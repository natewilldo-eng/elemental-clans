class_name WildSpawner
extends RefCounted
## Where wild creatures live, from the world seed: pure functions, so the same seed always gives the
## same creatures in the same places (the host places them; every player sees the host's).
##
## The world is cut into REGION x REGION squares. Each square has SLOTS spots; a spot holds a creature
## when its roll passes SLOT_CHANCE and some species lives in the biome there (PetSpecies.home_biome:
## "meadow" or "grove", from TerrainGenerator.is_grove). Never in the spawn clearing, never on a
## structure's site. At most SLOTS per square keeps numbers sensible.
##
## Each spot has a key ("w<rx>_<rz>_<slot>"), which is also the creature's pet ID while it is wild.
## A tamed creature keeps it (as its wild_key), so its spot stays empty from then on.

const REGION := 48
const SLOTS := 3
const SLOT_CHANCE := 0.75
## No wild creatures this close to the world's origin (players arrive there; Biscuit lives there).
const SPAWN_CLEAR := 20.0


## The spots in region (rx, rz): [{key, pos: Vector3 (standing on the ground), species: String,
## biome: String, coat_roll: int (picks its coat: coat_roll % the species' coat count)}]. `species_by_biome`: biome -> Array of species IDs living there (see by_biome()).
static func spots_in_region(world_seed: int, rx: int, rz: int, species_by_biome: Dictionary) -> Array:
	var out: Array = []
	for slot in SLOTS:
		var r := TerrainGenerator._hash(world_seed ^ 0x5bd1e995, rx * SLOTS + slot, rz)
		if TerrainGenerator._unit(r) >= SLOT_CHANCE:
			continue
		var x := rx * REGION + 4 + int(TerrainGenerator.roll(world_seed ^ 0x27d4eb2f, rx * 31 + slot, rz) * (REGION - 8))
		var z := rz * REGION + 4 + int(TerrainGenerator.roll(world_seed ^ 0x165667b1, rx, rz * 31 + slot) * (REGION - 8))
		if Vector2(x, z).length() < SPAWN_CLEAR or StructurePlacer.near(world_seed, x, z, 4):
			continue
		var biome := "grove" if TerrainGenerator.is_grove(world_seed, x, z) else "meadow"
		var kinds: Array = species_by_biome.get(biome, [])
		if kinds.is_empty():
			continue
		var species: String = kinds[(r >> 12) % kinds.size()]
		out.append({"key": key_for(rx, rz, slot), "pos": Vector3(x + 0.5, TerrainGenerator.height_at(world_seed, x, z) + 1.05, z + 0.5),
			"species": species, "biome": biome, "coat_roll": (r >> 4) & 0xffff})
	return out


## Every spot whose region lies within `radius` blocks (along the ground) of `center`.
static func spots_near(world_seed: int, center: Vector3, radius: float, species_by_biome: Dictionary) -> Array:
	var out: Array = []
	var r0x := floori((center.x - radius) / REGION)
	var r1x := floori((center.x + radius) / REGION)
	var r0z := floori((center.z - radius) / REGION)
	var r1z := floori((center.z + radius) / REGION)
	var c := Vector2(center.x, center.z)
	for rx in range(r0x, r1x + 1):
		for rz in range(r0z, r1z + 1):
			for s: Dictionary in spots_in_region(world_seed, rx, rz, species_by_biome):
				var p: Vector3 = s.pos
				if Vector2(p.x, p.z).distance_to(c) <= radius:
					out.append(s)
	return out


## biome -> sorted species IDs that live there, from `species` (id -> PetSpecies).
static func by_biome(species: Dictionary) -> Dictionary:
	var out := {}
	var ids: Array = species.keys()
	ids.sort()
	for id: String in ids:
		var s: PetSpecies = species[id]
		if not out.has(s.home_biome):
			out[s.home_biome] = []
		out[s.home_biome].append(id)
	return out


static func key_for(rx: int, rz: int, slot: int) -> String:
	return "w%d_%d_%d" % [rx, rz, slot]


## True for a key key_for() could make.
static func is_valid_key(key: String) -> bool:
	if not key.begins_with("w") or key.length() > 24:
		return false
	var parts := key.substr(1).split("_")
	return parts.size() == 3 and parts[0].is_valid_int() and parts[1].is_valid_int() and parts[2].is_valid_int() \
		and int(parts[2]) >= 0 and int(parts[2]) < SLOTS
