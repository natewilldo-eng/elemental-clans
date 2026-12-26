class_name StoneSong
extends RefCounted
## S11-6: the singing stones: five of a shrine's pillars each have a note of their own. The post in the middle hums a short
## tune, and whoever rings the pillars in the same order wakes them (PuzzleSync). Pure functions, but for ring(), which makes
## the sound.

const LENGTH := 5
## The notes of the pillars, in the order the "song" marker names them (MIDI keys: a scale in which nothing clashes).
static var KEYS: Array[int] = [62, 64, 66, 69, 71]
## Seconds from one note of the tune to the next.
const BEAT := 0.75

static var _sounds: Dictionary = {}


## The tune of the stones called `key`: which pillar comes when. Always the same, on every peer; never one twice running,
## and at least three different ones.
static func tune(key: String) -> Array[int]:
	var rng := RandomNumberGenerator.new()
	rng.seed = key.hash()
	var out: Array[int] = []
	while true:
		out.clear()
		var used := {}
		while out.size() < LENGTH:
			var next := rng.randi_range(0, KEYS.size() - 1)
			if out.is_empty() or out.back() != next:
				out.append(next)
				used[next] = true
		if used.size() >= 3:
			break
	return out


## How many notes of `key`'s tune are right after `stone` was rung, when `so_far` were.
static func after(key: String, so_far: int, stone: int) -> int:
	var t := tune(key)
	if so_far < t.size() and t[so_far] == stone:
		return so_far + 1
	return 1 if t[0] == stone else 0


## The sound of pillar `stone`: a soft bell.
static func ring(stone: int) -> AudioStreamWAV:
	if _sounds.has(stone):
		return _sounds[stone]
	var hz := 440.0 * pow(2.0, (KEYS[stone] - 69) / 12.0)
	var n := int(1.9 * EatingSfx.RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / EatingSfx.RATE
		var s := sin(TAU * hz * t) * exp(-2.4 * t) + 0.35 * sin(TAU * hz * 2.0 * t) * exp(-4.0 * t) + 0.12 * sin(TAU * hz * 5.4 * t) * exp(-9.0 * t)
		s *= minf(1.0, t * 90.0) * minf(1.0, (1.9 - t) * 12.0)
		data.encode_s16(i * 2, int(clampf(s * 0.42, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = EatingSfx.RATE
	wav.data = data
	_sounds[stone] = wav
	return wav
