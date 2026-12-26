class_name Emotes
extends RefCounted
## S9-3: what a player can do with their hands and feet to say something without words: wave, cheer, dance, point. Pure functions:
## how the body stands at each moment, the same on every peer. PlayerController.emote says which one is going on ("wave 3": the
## third thing they did, so that waving twice is seen twice); only looks, so nothing is asked of the host.

const KINDS: Array[String] = ["wave", "cheer", "dance", "point"]
## How long each lasts (seconds); walking off ends it sooner.
const SECONDS := {"wave": 2.4, "cheer": 2.6, "dance": 24.0, "point": 4.0}
## How soon the body is in it, and out of it again.
const EASE := 0.22
## How far off someone waves back, and how long they think about it.
const WAVE_BACK := 7.0
const WAVE_BACK_AFTER := 0.7
## How far somebody can point at something.
const POINT_FAR := 60.0
const BEAT := 0.52  # of the dance (seconds)


## The kind named by `word` ("wave 3"), or "" if there is none such.
static func kind_of(word: String) -> String:
	var kind := word.get_slice(" ", 0)
	return kind if kind in KINDS else ""


## The word for doing `kind` once more after `before`.
static func again(before: String, kind: String) -> String:
	return "%s %d" % [kind, (before.get_slice(" ", 1).to_int() + 1) % 100]


## How far into `kind` the body is after `t` seconds: 0..1.
static func weight(kind: String, t: float) -> float:
	var long: float = SECONDS.get(kind, 0.0)
	return smoothstep(0.0, EASE, t) * (1.0 - smoothstep(long - EASE, long, t))


## The body `t` seconds into `kind`: {left, right: how each arm is turned (x forward and up, z out to the side), elbows: [left,
## right] the same way, legs: [left, right] forward, knees: [left, right], up: metres off the ground, sway: how the whole
## body is turned}. `pitch`: how far up its eyes look, for pointing.
static func pose(kind: String, t: float, pitch: float = 0.0) -> Dictionary:
	var out := {"left": Vector3(0, 0, -0.11), "right": Vector3(0, 0, 0.11), "elbows": [Vector3(0.14, 0, 0), Vector3(0.14, 0, 0)],
		"legs": [0.0, 0.0], "knees": [-0.06, -0.06], "up": 0.0, "sway": Vector3.ZERO}
	match kind:
		"wave":
			out.right = Vector3(0.15, 0, 2.45)
			out.elbows[1] = Vector3(0, 0, 0.25 + sin(t * 11.0) * 0.55)
			out.sway = Vector3(0, 0, -0.04)
		"cheer":
			var pump := absf(sin(t * 5.2))
			out.left = Vector3(0.1, 0, -2.5 - pump * 0.35)
			out.right = Vector3(0.1, 0, 2.5 + pump * 0.35)
			out.elbows = [Vector3(0, 0, 0.5 * (1.0 - pump)), Vector3(0, 0, -0.5 * (1.0 - pump))]
			out.up = pump * 0.2
			out.knees = [-0.1 - (1.0 - pump) * 0.35, -0.1 - (1.0 - pump) * 0.35]
			out.legs = [(1.0 - pump) * 0.17, (1.0 - pump) * 0.17]
		"dance":
			# Four beats of stepping from side to side, then four turning round with the arms up.
			var beat := t / BEAT
			var side := sin(beat * PI)
			var bounce := absf(cos(beat * PI))
			var turning := fmod(beat, 8.0) >= 4.0
			out.up = bounce * 0.07
			out.legs = [maxf(side, 0.0) * 0.65, maxf(-side, 0.0) * 0.65]
			out.knees = [-0.1 - maxf(side, 0.0) * 1.0, -0.1 - maxf(-side, 0.0) * 1.0]
			if turning:
				out.sway = Vector3(0, smoothstep(0.0, 4.0, fmod(beat, 8.0) - 4.0) * TAU, side * 0.06)
				out.left = Vector3(0.2, 0, -2.3 + side * 0.3)
				out.right = Vector3(0.2, 0, 2.3 + side * 0.3)
				out.elbows = [Vector3(0, 0, 0.4), Vector3(0, 0, -0.4)]
			else:
				out.sway = Vector3(0, side * 0.3, side * 0.1)
				out.left = Vector3(0.75 + side * 0.6, 0, -0.35)
				out.right = Vector3(0.75 - side * 0.6, 0, 0.35)
				out.elbows = [Vector3(1.1, 0, 0), Vector3(1.1, 0, 0)]
		"point":
			out.right = Vector3(PI / 2.0 + clampf(pitch, -1.2, 1.2), 0, -0.04)
			out.elbows[1] = Vector3.ZERO
			out.left = Vector3(0.1, 0, -0.45)
			out.elbows[0] = Vector3(1.0, 0, 0)
	return out
