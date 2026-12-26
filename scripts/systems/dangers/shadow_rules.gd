class_name ShadowRules
extends RefCounted
## Shadow creatures (S4-15): the numbers from data/shadows.json and the rules for where one may
## appear and when it is driven off. Pure functions; ShadowSync (host) uses them.
##
## A gloomwisp appears only in the deep night, never near the spawn meadow, a bed someone slept in or
## a light (its range plus light_margin), and only near a player who is not in the light either. It
## is more likely near the dark mist.

const PATH := "res://data/shadows.json"
const DEFAULTS := {
	"kind": "gloomwisp", "name_key": "shadow.gloomwisp", "speed": 2.2, "reach": 1.5, "push": 5.5, "lift": 2.5,
	"hurt_points": 1, "hurt_cooldown": 2.5, "drive_off_reach": 4.5, "drive_off_angle": 40.0, "lens_reach": 9.0,
	"spawn_every": 20.0, "chance": 0.3, "chance_near_mist": 0.65, "per_player": 2, "spawn_near": 18.0,
	"spawn_far": 28.0, "follow_reach": 40.0, "safe_from_spawn": 80.0, "safe_from_bed": 24.0,
	"light_margin": 6.0, "fade_seconds": 1.5, "lifetime": 150.0,
}
## Night must be at least this far along (DarkMist.night_amount) for one to appear; below half they fade.
const DEEP_NIGHT := 0.9

## The numbers (DEFAULTS, overridden by the data file).
var d: Dictionary = DEFAULTS.duplicate()
## S6-22: those the world's difficulty changes (Difficulty.wisps).
var over: Dictionary = {}
## S13-5: the other kinds: their own numbers, where they differ from the gloomwisp's: kind -> {key: number}.
var kinds: Dictionary = {}
const STILLSHADE := "stillshade"
const FLIT := "flit"
## Every kind, in the order they are sent in.
const KINDS: Array[String] = ["", STILLSHADE, FLIT]
## A stillshade is seen by whoever looks its way: this far off, and within this angle (cosine) of straight ahead.
const SEEN_FAR := 34.0
const SEEN_COS := 0.6
## A flit darts from side to side this hard, and is off again for this long once it has touched somebody.
const DARTS := 3.4
const FLITS_OFF := 2.2


static func load_file(path: String = PATH) -> ShadowRules:
	return from_dict(JsonUtil.read_file(path))


## Unknown keys and values of the wrong type are ignored (the default stays).
static func from_dict(src: Variant) -> ShadowRules:
	var r := ShadowRules.new()
	if src is Dictionary:
		for k: String in DEFAULTS:
			var v: Variant = (src as Dictionary).get(k)
			if DEFAULTS[k] is String and v is String:
				r.d[k] = v
			elif not DEFAULTS[k] is String and (v is float or v is int) and is_finite(float(v)) and float(v) >= 0.0:
				r.d[k] = int(v) if DEFAULTS[k] is int else float(v)
		var more: Variant = (src as Dictionary).get("kinds")
		if more is Dictionary:
			for kind: String in KINDS:
				if kind != "" and more.get(kind) is Dictionary:
					var own := {}
					for k: Variant in more[kind]:
						var v: Variant = more[kind][k]
						if (v is float or v is int) and is_finite(float(v)) and float(v) >= 0.0:
							own[k] = float(v)
					r.kinds[kind] = own
	return r


func num(key: String) -> float:
	return float(over.get(key, d[key]))


## The same for a kind of its own; the world's difficulty changes it as much as it does the gloomwisp's.
func num_of(kind: String, key: String) -> float:
	var own: Dictionary = kinds.get(kind, {})
	if not own.has(key):
		return num(key) if d.has(key) else 0.0
	return float(own[key]) * (num(key) / float(d[key]) if d.has(key) and float(d[key]) > 0.0 else 1.0)


## Which kind comes out next (`roll`: 0..1): a stillshade only if there is none near, flits (a few at once) only if nothing is.
func pick(roll: float, near: int, still_near: bool) -> String:
	var still := num_of(STILLSHADE, "share")
	if roll < still:
		return "" if still_near else STILLSHADE
	return FLIT if near == 0 and roll < still + num_of(FLIT, "share") else ""


## True if somebody whose eyes are at `eye`, looking along `forward`, has `at` before them.
static func looked_at(eye: Vector3, forward: Vector3, at: Vector3) -> bool:
	var to := Vector3(at.x - eye.x, 0, at.z - eye.z)
	var ahead := Vector3(forward.x, 0, forward.z)
	return to.length() < SEEN_FAR and (to.length() < 0.3 or ahead.length() > 0.01 and to.normalized().dot(ahead.normalized()) > SEEN_COS)


## True if a gloomwisp may appear at `pos` (and is not too close to light) at `hour`. `beds`: the beds
## players slept in (Vector3i feet).
func may_appear(pos: Vector3, hour: float, lights: LightChooser, ranges: Dictionary, beds: Array) -> bool:
	if DarkMist.night_amount(hour) < DEEP_NIGHT:
		return false
	if Vector2(pos.x, pos.z).length() < num("safe_from_spawn"):
		return false
	var safe := num("safe_from_bed")
	for b: Vector3i in beds:
		if Vector3(b).distance_to(pos) < safe:
			return false
	return in_the_dark(pos, lights, ranges)


## True if no light reaches within light_margin of `pos`.
func in_the_dark(pos: Vector3, lights: LightChooser, ranges: Dictionary) -> bool:
	return DarkMist.light_clear(pos, lights, ranges, maxf(num("light_margin"), 0.01)) >= 1.0


## True if a swing from `eye` along `forward` reaches a wisp at `at`.
func swing_reaches(eye: Vector3, forward: Vector3, at: Vector3) -> bool:
	var to := at - eye
	if to.length() > num("drive_off_reach"):
		return false
	if to.length() < 0.6:
		return true
	return forward.normalized().dot(to.normalized()) >= cos(deg_to_rad(num("drive_off_angle")))


## The nudge a wisp at `from` gives a player at `to`: back, away from it, and a little up.
func nudge(from: Vector3, to: Vector3) -> Vector3:
	var flat := Vector3(to.x - from.x, 0, to.z - from.z)
	if flat.length() < 0.01:
		flat = Vector3.FORWARD
	return flat.normalized() * num("push") + Vector3.UP * num("lift")
