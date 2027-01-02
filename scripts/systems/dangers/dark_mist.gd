class_name DarkMist
extends RefCounted
## The dark mist (S4-15): where and when it gathers, as pure functions of the seed, the hour and the
## light blocks. Every peer works it out for itself (same seed, same shared clock, same edits), so the
## mist is never sent over the network; the host alone decides what it costs (MistWatch).
##
## It gathers at night only (thin at dusk, gone after dawn), in banks (a noise pattern of the seed),
## never near the spawn meadow and more of it the further out you go. It never comes within the reach
## of a light block (a lantern or torch: its S4-12 range, plus CLEAR_EDGE), so lighting a path or a
## camp makes it safe. A Lamp Charm somebody carries keeps it back too (S5-33, `lamps`).

## No mist this close to the spawn (blocks from the meadow at 0, 0).
const SAFE_RADIUS := 80.0
## From here out the mist is as common as it gets.
const FAR_RADIUS := 420.0
## The noise level above which there is mist, close in (rare) and far out (common).
const THRESHOLD_NEAR := 0.42
const THRESHOLD_FAR := 0.12
## How soft a bank's edge is, in noise units.
const EDGE := 0.22
## Size of the banks: the noise frequency (1 / blocks).
const FREQUENCY := 1.0 / 56.0
## Hours: it starts to gather, is full, starts to thin, is gone.
const GATHER_FROM := 19.5
const GATHER_FULL := 21.0
const THIN_FROM := 4.5
const GONE := 6.0
## Blocks past a light's range over which the mist comes back.
const CLEAR_EDGE := 3.0
## Mist at or above this density counts as standing in it (slower, hearts wear down).
const IN_MIST := 0.4
## Walking speed at full density (fraction of normal).
const SLOWEST := 0.7
## Seconds in the mist per half heart lost.
const HURT_SECONDS := 6.0

## How far a carried Lamp Charm keeps the mist back (blocks), before CLEAR_EDGE.
const LAMP_RANGE := 3.0

## Where Lamp Charms are being carried now (CharmSync keeps this up to date on every peer).
var lamps: Array[Vector3] = []
var noise := FastNoiseLite.new()


var _seed := 0


func _init(world_seed: int) -> void:
	_seed = world_seed
	noise.seed = world_seed ^ 0x6d157
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = FREQUENCY
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 2


## 0 by day, 1 in the deep night, easing in at dusk and out at dawn.
static func night_amount(hour: float) -> float:
	var h := fposmod(hour, 24.0)
	if h >= GATHER_FROM:
		return smoothstep(GATHER_FROM, GATHER_FULL, h)
	if h < THIN_FROM:
		return 1.0
	if h < GONE:
		return 1.0 - smoothstep(THIN_FROM, GONE, h)
	return 0.0


## 0 near the spawn, rising to 1 far out.
static func far_amount(x: float, z: float) -> float:
	return smoothstep(SAFE_RADIUS, FAR_RADIUS, Vector2(x, z).length())


## How dense the mist would be at (x, z) in the deep night with no lights about: 0..1.
func bank_at(x: float, z: float) -> float:
	var far := far_amount(x, z)
	if far <= 0.0 or Lightspire.on(_seed, floori(x), floori(z)) or Bellhaven.near(_seed, Vector3(x, 0, z)) or Hoarfell.near(_seed, Vector3(x, 0, z)) or Sandhallow.near(_seed, Vector3(x, 0, z)):  # (Lightspire has a dark of its own; none over Bellhaven)
		return 0.0
	var t := lerpf(THRESHOLD_NEAR, THRESHOLD_FAR, far)
	return smoothstep(t, t + EDGE, noise.get_noise_2d(x, z)) * minf(far * 4.0, 1.0)


## How far light keeps the mist back from `pos`: 0 inside a light's range, rising to 1 CLEAR_EDGE
## blocks past it (or `edge`). `lights`: the light blocks (BlockLights.chooser); `ranges`: block id -> range.
static func light_clear(pos: Vector3, lights: LightChooser, ranges: Dictionary, edge: float = CLEAR_EDGE) -> float:
	if lights == null:
		return 1.0
	var out := 1.0
	for b: Vector3i in lights.beacons:
		out = minf(out, clampf((Vector2(b.x + 0.5 - pos.x, b.z + 0.5 - pos.z).length() - float(lights.beacons[b])) / edge, 0.0, 1.0))
	if lights.count == 0 or out <= 0.0:
		return out
	var reach := 0.0
	for id: int in ranges:
		reach = maxf(reach, float(ranges[id]))
	reach += edge
	var lo := LightChooser.tile_of(Vector3i(floori(pos.x - reach), 0, floori(pos.z - reach)))
	var hi := LightChooser.tile_of(Vector3i(floori(pos.x + reach), 0, floori(pos.z + reach)))
	for tz in range(lo.y, hi.y + 1):
		for tx in range(lo.x, hi.x + 1):
			var t: Dictionary = lights.tiles.get(Vector2i(tx, tz), {})
			for cell: Vector3i in t:
				var r := float(ranges.get(t[cell], 0.0))
				if r <= 0.0:
					continue
				var d := (Vector3(cell) + Vector3(0.5, 0.5, 0.5)).distance_to(pos)
				out = minf(out, clampf((d - r) / edge, 0.0, 1.0))
				if out <= 0.0:
					return 0.0
	return out


## The mist's density at `pos` at `hour`: 0..1.
func density(pos: Vector3, hour: float, lights: LightChooser = null, ranges: Dictionary = {}) -> float:
	var n := night_amount(hour)
	if n <= 0.0:
		return 0.0
	var b := bank_at(pos.x, pos.z) * n
	if b <= 0.0 or DeepWays.gloom(_seed, pos) > 0.0 or not Catacombs.at(_seed, pos).is_empty() or not Caves.at(_seed, pos).is_empty() or not ThroneHalls.at(_seed, pos).is_empty():  # (it lies on the land, not in the halls under it)
		return 0.0
	for l in lamps:
		b *= clampf((l.distance_to(pos) - LAMP_RANGE) / CLEAR_EDGE, 0.0, 1.0)
		if b <= 0.0:
			return 0.0
	return b * light_clear(pos, lights, ranges)


## Walking speed in mist of `d` density (a fraction of normal): 1 outside it.
static func speed_scale(d: float) -> float:
	if d < IN_MIST:
		return 1.0
	return lerpf(1.0, SLOWEST, clampf((d - IN_MIST) / (1.0 - IN_MIST), 0.0, 1.0) * 0.5 + 0.5)
