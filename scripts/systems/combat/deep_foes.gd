class_name DeepFoes
extends RefCounted
## S28-2: what hunts in the dark of Underhaven, for CrystalFight. None of them goes where a light has been put down (DeepGround.is_wild), nor near a way up.
##
##   duskhopper: a pale cave cricket: circles, crouches and leaps. Little holds it, and there are always some of them.
##   shardback:  slow, its back grown over with crystal: nothing comes through that from the front. It lowers its head and charges; who steps aside sees it
##               run past and stand there dazed.
##   cinderling: small and quick, out of the fire. Struck down it glows, and a moment later bursts (`smoulder`): get away from it.

const HOPPER := "duskhopper"
const SHARDBACK := "shardback"
const CINDER := "cinderling"
const KINDS: Array[String] = [HOPPER, SHARDBACK, CINDER]
const SMOULDERS := 1.15
const BURSTS := 2.7


static func step(fight: CrystalFight, delta: float, people: Dictionary, looks: Dictionary) -> void:
	for e: Array in fight.embers.duplicate():
		e[1] -= delta
		if e[1] <= 0.0:
			fight.embers.erase(e)
			fight.events.append(["flare", 0, e[0]])
			fight.blast(null, e[0], BURSTS, CrystalFight.num(CINDER, "bursts"), people, looks, CINDER)


## One of them has been struck down at `at`.
static func gone(fight: CrystalFight, kind: String, at: Vector3) -> void:
	if kind == CINDER:
		fight.embers.append([at, SMOULDERS])
		fight.events.append(["smoulder", 0, at])


## Who comes near so many players in a country of DeepLands.
static func pack(country: String, players: int, rng: RandomNumberGenerator) -> Array[String]:
	var out: Array[String] = []
	var more := clampi(players, 1, 4) - 1
	match country:
		"crystal":
			out.append(SHARDBACK)
			for i in rng.randi_range(0, 1) + more:
				out.append(HOPPER)
		"ember":
			for i in rng.randi_range(2, 3) + more:
				out.append(CINDER)
		_:
			for i in rng.randi_range(2, 3) + more:
				out.append(HOPPER)
	return out
