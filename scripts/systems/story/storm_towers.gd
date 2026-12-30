class_name StormTowers
extends RefCounted
## S23-3: the four old wind towers of the Storm Isles (docs/STORM_ISLES.md) and what wakes each: where everything for it is, from the seed,
## and the gusts of the Bellows, from the clock all peers share. Pure functions; StormSync is the host doing it.
##
##   The Anvil:   lightning strikes where somebody stands. Led into every iron rod, it wakes the tower.
##   The Orchard: the tower's four sails lie about the isle, and want bringing back.
##   The Bellows: three wheels, each in the lee of its wall, turned one soon after another, with gusts in between.
##   The Wreck:   its brake is stuck, and what nests in the broken ship comes out when somebody loosens it.

const ANVIL := 1
const ORCHARD := 2
const BELLOWS := 3
const WRECK := 4
const TOWERS: Array[int] = [ANVIL, ORCHARD, BELLOWS, WRECK]
const SAILS := 4
const WHEELS := 3
## A strike is shown this long before it comes; who stands this near is hit; and a rod this near takes it.
const GLOWS := 1.6
const STRIKES := 2.4
const DRAWS := 3.4
const STRIKE_HURTS := 2
const STRIKE_EVERY := Vector2(2.6, 4.2)
## The same for the creatures there.
const STRIKE_BREAKS := 6.0
## A wheel runs this long.
const RUNS := 32.0
## The gusts: one every so many seconds, that long, so strong; who has something solid this near upwind stands in its lee.
const BEAT := 5.0
const BLOWS := 1.9
const GUST := 10.0
const LEE := 5


static func rods(world_seed: int) -> Array[Vector3]:
	var one: Dictionary = StormIsles.isles(world_seed)[ANVIL]
	var out: Array[Vector3] = []
	for r: Vector3i in StormIsles.rods(world_seed, one):
		out.append(Vector3(r) + Vector3(0.5, 1.0, 0.5))
	return out


## Where the sails lie on the Orchard.
static func sails(world_seed: int) -> Array[Vector3]:
	var one: Dictionary = StormIsles.isles(world_seed)[ORCHARD]
	var out: Array[Vector3] = []
	for i in SAILS:
		var best := Vector2i(one.at)
		for k in 12:
			var a := TAU * (i + 0.5) / SAILS + 0.12 * k * (1.0 if k % 2 == 0 else -1.0)
			var c := StormIsles.spot(one, cos(a) * float(one.radius) * float(one.long) * 0.72, sin(a) * float(one.radius) * 0.72)
			if StormIsles.out_of(world_seed, one, c.x, c.y) < 0.86 and Vector2(c).distance_to(StormIsles.tower_spot(one)) > 8.0 \
					and StormIsles._mouths(one).all(func(m: Vector2i) -> bool: return Vector2(m).distance_to(c) > 5.0):
				best = c
				break
		out.append(_on(world_seed, one, best))
	return out


## The wheels on the Bellows, each behind a wall as the wind comes.
static func wheels(world_seed: int) -> Array[Vector3]:
	var one: Dictionary = StormIsles.isles(world_seed)[BELLOWS]
	var out: Array[Vector3] = []
	for i in WHEELS:
		out.append(_on(world_seed, one, StormIsles.spot(one, -14.0 + 14.0 * i + 2.5, 8.0 + (4.5 if i % 2 == 0 else -4.5))))
	return out


## The brake of the Wreck's tower, beside its door.
static func brake(world_seed: int) -> Vector3:
	var one: Dictionary = StormIsles.isles(world_seed)[WRECK]
	var face := StormIsles.facing(one)
	return _on(world_seed, one, StormIsles.tower_spot(one) + face * 5 + Vector2i(-face.y, face.x) * 2)


static func _on(world_seed: int, one: Dictionary, c: Vector2i) -> Vector3:
	return Vector3(c.x + 0.5, StormIsles.surface(world_seed, one, c.x, c.y) + 1.0, c.y + 0.5)


## S23-4: the middle of the Eye, on its ground; and the lever of the engine there.
static func eye_ground(world_seed: int) -> Vector3:
	var one: Dictionary = StormIsles.isles(world_seed)[StormIsles.EYE]
	return Vector3(one.at.x + 0.5, float(one.level) + 1.0, one.at.y + 0.5)


static func engine(world_seed: int) -> Vector3:
	var one: Dictionary = StormIsles.isles(world_seed)[StormIsles.EYE]
	var face := StormIsles.facing(one)
	return _on(world_seed, one, (one.at as Vector2i) + face * 8 + Vector2i(-face.y, face.x) * 2)


## Everything one can lay hands on: "engine", "sail_0" .. "sail_3", "wheel_0" .. "wheel_2", "brake". Where it is, or null.
static func thing(world_seed: int, what: String) -> Variant:
	var n := what.right(1).to_int()
	if what.begins_with("sail_") and what.length() == 6 and n < SAILS:
		return sails(world_seed)[n]
	if what.begins_with("wheel_") and what.length() == 7 and n < WHEELS:
		return wheels(world_seed)[n]
	if what == "engine":
		return engine(world_seed)
	return brake(world_seed) if what == "brake" else null


## The hub of the tower on isle `i`, before which its sails turn.
static func hub(world_seed: int, i: int) -> Vector3:
	var one: Dictionary = StormIsles.isles(world_seed)[i]
	var c := StormIsles.tower_spot(one)
	var face := StormIsles.facing(one)
	return Vector3(c.x + 0.5 + face.x * 5.2, StormIsles.surface(world_seed, one, c.x, c.y) + 17.5, c.y + 0.5 + face.y * 5.2)


## Which of the four sleeping towers' isles `at` is on (0: none).
static func isle_of(world_seed: int, at: Vector3) -> int:
	if not StormIsles.here(world_seed, at):
		return 0
	var i := int(StormIsles.at(world_seed, floori(at.x), floori(at.z)).get("id", 0))
	return i if i in TOWERS and at.y > StormIsles.LEVEL - 12.0 else 0


## Which way the wind of the Bellows blows.
static func wind_way(world_seed: int) -> Vector3:
	var d := Vector2.from_angle(float(StormIsles.isles(world_seed)[BELLOWS].turn))
	return Vector3(d.x, 0, d.y)


## How hard it blows there now, 0 to 1. `seconds`: the clock everybody shares.
static func gust(seconds: float) -> float:
	var t := fposmod(seconds, BEAT)
	return smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(BLOWS - 0.3, BLOWS, t))


## Whether whoever stands at `at` has something between them and the wind. `solid`: Callable(cell) -> bool.
static func in_lee(world_seed: int, at: Vector3, solid: Callable) -> bool:
	var back := -wind_way(world_seed)
	for k in range(1, LEE * 2 + 1):
		if solid.call(Vector3i((at + back * (k * 0.5) + Vector3(0, 1.1, 0)).floor())):
			return true
	return false


## Who comes in wave `k` (from 0) at the Wreck, for so many players.
static func wave(k: int, people: int) -> Array[String]:
	var out: Array[String] = []
	var more := clampi(people, 1, 6) - 1
	for i in mini(1 + k + more, 6):
		out.append(CrystalFight.BOLTLING)
	@warning_ignore("integer_division")
	for i in mini(1 + k + more / 2, 5):
		out.append(CrystalFight.SQUALL)
	return out


## Who roams isle `i`, `n` of them.
static func pack(i: int, n: int, rng: RandomNumberGenerator) -> Array[String]:
	var out: Array[String] = []
	for k in n:
		out.append(CrystalFight.BOLTLING if rng.randf() < (0.85 if i == ANVIL else 0.35) else CrystalFight.SQUALL)
	return out
