class_name MusicMaker
extends RefCounted
## S5-22: writes and plays Haven's own quiet music, all in code: short pieces for a soft, felted piano, in the
## manner of classical piano miniatures, slow and a little worn, like an old recording. Every piece here is
## original: a chord progression, a way of breaking the chords (FIGURES) and a melody worked out from the piece's
## own number, so it is the same tune every time. X

const RATE := 22050
## The pieces: key (MIDI number of the home note), minor or not, seconds a beat, beats a bar, the left hand's
## figure, the chords of its two halves (degrees of the scale, 0 the home chord; +10: with its seventh), and a
## number the melody grows from.
static var PIECES: Dictionary = {
	"first_light": {"home": 60, "minor": false, "beat": 0.86, "bar": 4, "figure": "broken", "a": [0, 15, 3, 4, 0, 12, 13, 4], "b": [5, 2, 3, 0, 1, 15, 14, 14], "seed": 11},
	"slow_river": {"home": 57, "minor": true, "beat": 0.8, "bar": 3, "figure": "waltz", "a": [0, 0, 3, 0, 5, 12, 14, 4], "b": [2, 6, 5, 2, 3, 0, 14, 14], "seed": 23},
	"empty_chapel": {"home": 62, "minor": true, "beat": 1.05, "bar": 4, "figure": "chorale", "a": [0, 5, 2, 6, 3, 0, 14, 4], "b": [5, 6, 0, 13, 5, 2, 14, 14], "seed": 37},
	"snow_letters": {"home": 65, "minor": false, "beat": 0.98, "bar": 3, "figure": "bells", "a": [10, 13, 10, 13, 10, 13, 15, 14], "b": [12, 15, 11, 14, 12, 15, 11, 14], "seed": 41},
	"lamplight": {"home": 58, "minor": false, "beat": 0.92, "bar": 4, "figure": "rocking", "a": [10, 15, 11, 14, 12, 15, 11, 14], "b": [13, 14, 12, 15, 13, 12, 11, 14], "seed": 53},
	"old_garden": {"home": 55, "minor": true, "beat": 0.74, "bar": 4, "figure": "broken", "a": [0, 6, 5, 4, 0, 3, 14, 0], "b": [2, 6, 3, 0, 5, 3, 14, 14], "seed": 67},
}
## S6-16: carols for the Christmas season, old enough to belong to everybody (ASSETS.md). `bars`: the tune, each note [the
## step above home (7: the octave), beats long]; `chords`: under each bar, one or more evenly spread (as above).
static var CAROLS: Dictionary = {
	"silent_night": {"home": 58, "minor": false, "beat": 0.74, "bar": 3, "seed": 71,
		"bars": [[[4, 1.5], [5, 0.5], [4, 1]], [[2, 3]], [[4, 1.5], [5, 0.5], [4, 1]], [[2, 3]],
			[[8, 2], [8, 1]], [[6, 3]], [[7, 2], [7, 1]], [[4, 3]],
			[[5, 2], [5, 1]], [[7, 1.5], [6, 0.5], [5, 1]], [[4, 1.5], [5, 0.5], [4, 1]], [[2, 3]],
			[[5, 2], [5, 1]], [[7, 1.5], [6, 0.5], [5, 1]], [[4, 1.5], [5, 0.5], [4, 1]], [[2, 3]],
			[[8, 2], [8, 1]], [[10, 1.5], [8, 0.5], [6, 1]], [[7, 3]], [[9, 3]],
			[[7, 1], [4, 1], [2, 1]], [[4, 1.5], [3, 0.5], [1, 1]], [[0, 3]], [[0, 3]]],
		"chords": [[0], [0], [0], [0], [14], [14], [0], [0], [3], [3], [0], [0], [3], [3], [0], [0], [14], [14], [0], [0], [0], [14], [0], [0]]},
	"joy_to_the_world": {"home": 62, "minor": false, "beat": 0.66, "bar": 2, "seed": 73,
		"bars": [[[7, 1], [6, 0.75], [5, 0.25]], [[4, 1.5], [3, 0.5]], [[2, 1], [1, 1]], [[0, 1.5], [4, 0.5]],
			[[5, 1.5], [5, 0.5]], [[6, 1.5], [6, 0.5]], [[7, 1.5], [7, 0.5]],
			[[7, 0.5], [6, 0.5], [5, 0.5], [4, 0.5]], [[4, 0.75], [3, 0.25], [2, 0.5], [7, 0.5]],
			[[7, 0.5], [6, 0.5], [5, 0.5], [4, 0.5]], [[4, 0.75], [3, 0.25], [2, 0.5], [2, 0.5]],
			[[2, 0.5], [2, 0.5], [2, 0.5], [2, 0.25], [3, 0.25]], [[4, 1.5], [3, 0.25], [2, 0.25]],
			[[1, 0.5], [1, 0.5], [1, 0.5], [1, 0.25], [2, 0.25]], [[3, 1.5], [2, 0.25], [1, 0.25]],
			[[0, 0.5], [7, 1], [5, 0.5]], [[4, 0.75], [3, 0.25], [2, 0.5], [3, 0.5]], [[2, 1], [1, 1]], [[0, 2]]],
		"chords": [[0], [0], [0, 4], [0], [3], [4], [0], [0], [0], [0], [0], [0], [0], [4], [14], [0, 3], [0], [0, 14], [0]]},
	# S7-6. (A bar of null is a rest; a third number in a note: so many half steps higher; `last`: the last bar, the second time.)
	"jingle_bells": {"home": 65, "minor": false, "beat": 0.4, "bar": 4, "seed": 79,
		"bars": [[[-3, 1], [2, 1], [1, 1], [0, 1]], [[-3, 3], [-3, 0.5], [-3, 0.5]], [[-3, 1], [2, 1], [1, 1], [0, 1]], [[-2, 4]],
			[[-2, 1], [3, 1], [2, 1], [1, 1]], [[-1, 4]], [[4, 1], [4, 1], [3, 1], [1, 1]], [[2, 4]],
			[[-3, 1], [2, 1], [1, 1], [0, 1]], [[-3, 4]], [[-3, 1], [2, 1], [1, 1], [0, 1]], [[-2, 3], [-2, 1]],
			[[-2, 1], [3, 1], [2, 1], [1, 1]], [[4, 1], [4, 1], [4, 1], [4, 1]], [[5, 1], [4, 1], [3, 1], [1, 1]], [[0, 2], [4, 2]],
			[[2, 1], [2, 1], [2, 2]], [[2, 1], [2, 1], [2, 2]], [[2, 1], [4, 1], [0, 1.5], [1, 0.5]], [[2, 4]],
			[[3, 1], [3, 1], [3, 1.5], [3, 0.5]], [[3, 1], [2, 1], [2, 1], [2, 0.5], [2, 0.5]], [[2, 1], [1, 1], [1, 1], [2, 1]], [[1, 2], [4, 2]],
			[[2, 1], [2, 1], [2, 2]], [[2, 1], [2, 1], [2, 2]], [[2, 1], [4, 1], [0, 1.5], [1, 0.5]], [[2, 4]],
			[[3, 1], [3, 1], [3, 1.5], [3, 0.5]], [[3, 1], [2, 1], [2, 1], [2, 0.5], [2, 0.5]], [[4, 1], [4, 1], [3, 1], [1, 1]], [[0, 4]]],
		"chords": [[0, 0], [0, 0], [0, 0], [3, 3], [3, 1], [4, 4], [14, 14], [0, 0], [0, 0], [0, 0], [0, 0], [3, 3], [3, 1], [0, 4], [1, 14], [0, 4],
			[0, 0], [0, 0], [0, 0], [0, 0], [3, 3], [14, 0, 0, 0], [0, 4], [4, 14], [0, 0], [0, 0], [0, 0], [0, 0], [3, 3], [14, 0, 0, 0], [14, 14], [0, 0]]},
	"deck_the_halls": {"home": 65, "minor": false, "beat": 0.45, "bar": 4, "seed": 83,
		"bars": [[[4, 1.5], [3, 0.5], [2, 1], [1, 1]], [[0, 1], [1, 1], [2, 1], [0, 1]], [[1, 0.5], [2, 0.5], [3, 0.5], [1, 0.5], [2, 1.5], [1, 0.5]], [[0, 1], [-1, 1], [0, 2]],
			[[4, 1.5], [3, 0.5], [2, 1], [1, 1]], [[0, 1], [1, 1], [2, 1], [0, 1]], [[1, 0.5], [2, 0.5], [3, 0.5], [1, 0.5], [2, 1.5], [1, 0.5]], [[0, 1], [-1, 1], [0, 2]],
			[[1, 1.5], [2, 0.5], [3, 1], [1, 1]], [[2, 1.5], [3, 0.5], [4, 1], [1, 1]], [[2, 0.5], [3, 0.5, 1], [4, 1], [5, 0.5], [6, 0.5], [7, 1]], [[6, 1], [5, 1], [4, 2]],
			[[4, 1.5], [3, 0.5], [2, 1], [1, 1]], [[0, 1], [1, 1], [2, 1], [0, 1]], [[5, 0.5], [5, 0.5], [5, 0.5], [5, 0.5], [4, 1.5], [3, 0.5]], [[2, 1], [1, 1], [0, 2]]],
		"chords": [[0, 0], [0, 0], [4, 0], [0, 14, 0, 0], [0, 0], [0, 0], [4, 0], [0, 14, 0, 0], [14, 14], [0, 4], [0, 3], [4, 4], [0, 0], [0, 0], [3, 0], [0, 14, 0, 0]]},
	"the_first_noel": {"home": 62, "minor": false, "beat": 0.62, "bar": 3, "seed": 89,
		"bars": [[[null, 2], [2, 0.5], [1, 0.5]],
			[[0, 1.5], [1, 0.5], [2, 0.5], [3, 0.5]], [[4, 2], [5, 0.5], [6, 0.5]], [[7, 1], [6, 1], [5, 1]], [[4, 2], [5, 0.5], [6, 0.5]],
			[[7, 1], [6, 1], [5, 1]], [[4, 1], [5, 1], [6, 1]], [[7, 1], [4, 1], [3, 1]], [[2, 2], [2, 0.5], [1, 0.5]],
			[[0, 1.5], [1, 0.5], [2, 0.5], [3, 0.5]], [[4, 2], [5, 0.5], [6, 0.5]], [[7, 1], [6, 1], [5, 1]], [[4, 2], [5, 0.5], [6, 0.5]],
			[[7, 1], [6, 1], [5, 1]], [[4, 1], [5, 1], [6, 1]], [[7, 1], [4, 1], [3, 1]], [[2, 2], [2, 0.5], [1, 0.5]],
			[[0, 1.5], [1, 0.5], [2, 0.5], [3, 0.5]], [[4, 2], [7, 0.5], [6, 0.5]], [[5, 2], [5, 1]], [[4, 3]],
			[[7, 1], [6, 1], [5, 1]], [[4, 1], [5, 1], [6, 1]], [[7, 1], [4, 1], [3, 1]], [[2, 2], [2, 0.5], [1, 0.5]]],
		"last": [[2, 3]],
		"chords": [[0], [0], [0], [0, 4, 3], [0], [0, 4, 3], [0, 3, 4], [0, 0, 3], [0], [0], [0], [0, 4, 3], [0], [0, 4, 3], [0, 3, 4], [0, 0, 3], [0],
			[0], [0], [3], [0], [0, 4, 3], [0, 3, 4], [0, 0, 3], [0]]},
	"o_come_all_ye_faithful": {"home": 67, "minor": false, "beat": 0.56, "bar": 4, "seed": 97,
		"bars": [[[null, 3], [0, 1]], [[0, 2], [-3, 1], [0, 1]], [[1, 2], [-3, 2]], [[2, 1], [1, 1], [2, 1], [3, 1]], [[2, 2], [1, 1], [0, 1]],
			[[0, 2], [-1, 1], [-2, 1]], [[-1, 1], [0, 1], [1, 1], [2, 1]], [[-1, 2], [-2, 1.5], [-3, 0.5]], [[-3, 4]],
			[[4, 2], [3, 1], [2, 1]], [[3, 2], [2, 2]], [[1, 1], [2, 1], [0, 1], [1, 1]], [[-1, 1.5], [-2, 0.5], [-3, 1], [0, 1]],
			[[0, 1], [-1, 1], [0, 1], [1, 1]], [[0, 2], [-3, 1], [2, 1]], [[2, 1], [1, 1], [2, 1], [3, 1]], [[2, 2], [1, 1], [2, 1]],
			[[3, 1], [2, 1], [1, 1], [0, 1]], [[-1, 2], [0, 1], [3, 1]], [[2, 2], [1, 1.5], [0, 0.5]], [[0, 4]]],
		"chords": [[0, 0], [0, 0], [4, 4], [0, 4, 0, 3], [0, 4], [0, 4], [4, 4], [4, 1], [4, 4], [0, 0], [14, 0], [4, 0, 5, 4], [4, 4, 4, 0],
			[0, 4, 0, 4], [0, 0], [0, 4, 0, 3], [0, 4], [3, 0, 4, 0], [4, 3], [0, 14], [0, 0]]},
}
static var MAJOR: Array[int] = [0, 2, 4, 5, 7, 9, 11]
static var MINOR: Array[int] = [0, 2, 3, 5, 7, 8, 10]


## The notes of piece `id`: [[start (s), MIDI number, length (s), loudness 0..1], ...]. A-A'-B-A and a last chord.
static func compose(id: String) -> Array:
	if CAROLS.has(id):
		return _carol(id)
	var p: Dictionary = PIECES[id]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p.seed) * 7919
	var notes: Array = []
	var bar_s := float(p.beat) * int(p.bar)
	var tune_a := _tune(p, p.a, rng)
	var tune_b := _tune(p, p.b, rng)
	var t := 0.6
	var parts := [[p.a, tune_a, false], [p.a, tune_a, true], [p.b, tune_b, false], [p.a, tune_a, true]]
	for part_i in parts.size():
		var part: Array = parts[part_i]
		for i in (part[0] as Array).size():
			# The end of the last half slows down.
			var slow := 1.0 + (0.09 * maxi(0, i - 4) if part_i == parts.size() - 1 else 0.0)
			_left(p, part[0][i], t, float(p.beat) * slow, notes, rng)
			for n: Array in part[1][i]:
				var at: float = t + float(n[0]) * float(p.beat) * slow
				notes.append([at + rng.randf_range(0.0, 0.02), int(n[1]), float(n[2]) * float(p.beat) * slow * 1.1, 0.5 + rng.randf_range(-0.05, 0.06)])
				if part[2] and rng.randf() < 0.22 and float(n[2]) >= 1.0:  # the second time, a softly added third below
					notes.append([at + 0.03, _step_from(p, int(n[1]), -2), float(n[2]) * float(p.beat), 0.26])
			t += bar_s * slow
	for k in 4:  # the last chord, spread
		notes.append([t + k * 0.13, int(p.home) - 12 + [0, 7, 12, 15 if p.minor else 16][k], 5.0, 0.4])
	notes.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0] or (x[0] == y[0] and x[1] < y[1]))
	return notes


## The notes of carol `id`, as compose() gives them: the tune twice, the second time with a soft voice under it.
static func _carol(id: String) -> Array:
	var p: Dictionary = CAROLS[id]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p.seed) * 7919
	var notes: Array = []
	var t := 0.6
	for time in 2:
		for i in (p.bars as Array).size():
			var left: int = (p.bars as Array).size() - i
			var beat := float(p.beat) * (1.0 + (0.08 * maxi(0, 5 - left) if time == 1 else 0.0))  # it slows at the end
			var bar: Array = p.last if time == 1 and i == (p.bars as Array).size() - 1 and p.has("last") else p.bars[i]
			var chords: Array = p.chords[i]
			var part := float(p.bar) / chords.size()
			for k in chords.size():
				var ch := _chord(p, chords[k])
				var at := t + k * part * beat
				notes.append([at, ch[0] - 12 if ch[0] > 45 else ch[0], part * beat * 1.1, 0.34])
				for half in range(1, roundi(part * 2.0)):  # the chord, broken in halves of a beat
					notes.append([at + half * 0.5 * beat, ch[1 + (half - 1) % 2], beat * 1.2, 0.2 + rng.randf_range(-0.03, 0.03)])
			var on := t
			for n: Array in bar:
				var long := float(n[1]) * beat
				if n[0] == null:
					on += long
					continue
				var soft := rng.randf_range(0.0, 0.015)
				notes.append([on + soft, _scale(p, int(n[0])) + (int(n[2]) if n.size() > 2 else 0), long * 1.1, 0.52 + rng.randf_range(-0.04, 0.05)])
				if time == 1 and float(n[1]) >= 1.0:  # the nearest note of the chord a third or more under it
					var under := int(n[0]) - 2
					while posmod(under - int(chords[mini(chords.size() - 1, int((on - t) / beat / part + 0.01))]) % 10, 7) not in [0, 2, 4]:
						under -= 1
					notes.append([on + 0.03, _scale(p, under), long, 0.27])
				on += long
			t += float(p.bar) * beat
	for k in 4:
		notes.append([t + k * 0.13, int(p.home) - 12 + [0, 7, 12, 16][k], 5.0, 0.36])
	notes.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0] or (x[0] == y[0] and x[1] < y[1]))
	return notes


## The scale note `degree` steps above the home note (below for less than 0).
static func _scale(p: Dictionary, degree: int) -> int:
	var s := MINOR if p.minor else MAJOR
	return int(p.home) + s[posmod(degree, 7)] + 12 * floori(degree / 7.0)


static func _step_from(p: Dictionary, note: int, steps: int) -> int:
	for d in range(-14, 22):
		if _scale(p, d) == note:
			return _scale(p, d + steps)
	return note


## The notes of chord `c`, in the octave below the home note. A minor key's fifth chord takes its leading note.
static func _chord(p: Dictionary, c: int) -> Array[int]:
	var root := c % 10
	var out: Array[int] = []
	for k: int in ([0, 2, 4, 6] if c >= 10 else [0, 2, 4]):
		out.append(_scale(p, root + k) - 12)
	if p.minor and root == 4:
		out[1] += 1
	return out


## The left hand's bar over chord `c`.
static func _left(p: Dictionary, c: int, t: float, beat: float, notes: Array, rng: RandomNumberGenerator) -> void:
	var ch := _chord(p, c)
	var bass := ch[0] - 12 if ch[0] > 45 else ch[0]
	var bar := float(p.bar) * beat
	var soft := func() -> float: return 0.24 + rng.randf_range(-0.03, 0.03)
	notes.append([t, bass, bar * 1.05, 0.36])
	match str(p.figure):
		"broken":
			var order: Array[int] = [2, 1, 0, 1, 2, 1, 0]
			for k in int(p.bar) * 2 - 1:
				notes.append([t + (k + 1) * beat * 0.5, ch[order[(k + 1) % order.size()]], beat * 1.4, soft.call()])
		"waltz":
			for b: int in [1, 2]:
				for k in ch.size():
					notes.append([t + b * beat + k * 0.015, ch[k], beat * 0.9, soft.call() * 0.85])
		"chorale":
			for b: int in [0, 2]:
				for k in range(1, ch.size()):
					notes.append([t + b * beat + k * 0.02, ch[k], beat * 2.0, soft.call()])
		"bells":
			for k in int(p.bar):
				notes.append([t + (k + 0.5) * beat, ch[(k * 2 + 1) % ch.size()] + (12 if k == 1 else 0), beat * 2.0, soft.call()])
		"rocking":
			for b in int(p.bar):
				notes.append([t + (b + 0.5) * beat, ch[1 if b % 2 == 0 else 2], beat * 1.2, soft.call()])
				if b % 2 == 1:
					notes.append([t + (b + 0.5) * beat + 0.02, ch[-1], beat * 1.2, soft.call() * 0.8])


## A melody over `chords`: for each bar, [[beat, MIDI number, beats long], ...]. It walks by step from one
## chord note to the next, breathes, and says its first two bars again a little changed: that is what makes it a tune.
static func _tune(p: Dictionary, chords: Array, rng: RandomNumberGenerator) -> Array:
	var bars: Array = []
	var rhythms: Array = [[0.0, 2.0, 3.0], [0.0, 1.5, 2.0], [0.0, 1.0, 2.0], [0.0, 2.0]] if int(p.bar) == 4 else [[0.0, 2.0], [0.0, 1.0, 2.0], [0.0, 1.5, 2.0], [0.0]]
	var motif: Array = [rhythms[rng.randi() % rhythms.size()], rhythms[rng.randi() % rhythms.size()]]
	var turns: Array[int] = []
	for k in 6:
		turns.append([-2, -1, -1, 1, 1, 2][rng.randi() % 6])
	var at := 4 + rng.randi() % 4  # a scale step above home
	for i in chords.size():
		var root := int(chords[i]) % 10
		var rhythm: Array = motif[i % 2] if i % 4 != 3 else [0.0]  # every fourth bar rests on one note
		var bar: Array = []
		for k in rhythm.size():
			if k == 0:
				at = _nearest_chord_step(at, root)
			else:
				at += turns[(i % 2) * 3 + k - 1]
				if at > 11 or at < 1:
					at = clampi(at, 2, 10)
				if k == rhythm.size() - 1 and rhythm.size() > 2:
					at = _nearest_chord_step(at, root)
			var until: float = rhythm[k + 1] if k + 1 < rhythm.size() else float(p.bar)
			var note := _scale(p, at)
			if p.minor and root == 4 and posmod(at, 7) == 6:
				note += 1  # (the leading note, as in the chord under it)
			bar.append([rhythm[k], note, until - float(rhythm[k])])
		bars.append(bar)
	return bars


## The step nearest `at` that belongs to the chord on `root`.
static func _nearest_chord_step(at: int, root: int) -> int:
	for d: int in [0, 1, -1, 2, -2, 3]:
		if posmod(at + d - root, 7) in [0, 2, 4]:
			return at + d
	return at


# --- The piano ------------------------------------------------------------------------------------------

## How long piece `id` lasts, with its last notes dying away.
static func seconds(id: String) -> float:
	var notes := compose(id)
	return float(notes[-1][0]) + 7.5


## S10-1: the tune of the silent valley, as it is when only one small lamp burns: a few single notes. [when, key, long, loud].
static var VALLEY: Array[Array] = [[0.6, 69, 2.6, 0.42], [2.4, 74, 2.6, 0.5], [4.2, 76, 1.4, 0.46], [5.2, 78, 3.4, 0.54],
	[8.6, 76, 1.4, 0.44], [9.6, 74, 1.6, 0.46], [10.8, 71, 3.6, 0.46], [14.4, 69, 1.8, 0.4], [15.8, 74, 1.8, 0.48], [17.2, 78, 1.8, 0.52],
	[18.6, 81, 4.2, 0.56], [22.6, 78, 1.6, 0.44], [23.8, 76, 2.0, 0.44], [25.6, 74, 5.0, 0.48], [25.7, 62, 5.0, 0.3]]


## S11-4: what joins it as more lamps burn: the low part, the middle voices, and high answers.
static var VALLEY_MORE: Array[Array] = [
	[[0.6, 50, 3.6, 0.3], [4.2, 47, 4.2, 0.28], [4.2, 54, 4.2, 0.24], [8.6, 43, 2.2, 0.3], [10.8, 43, 3.6, 0.28], [10.8, 50, 3.6, 0.24], [14.4, 45, 4.0, 0.3], [14.4, 52, 4.0, 0.22],
		[18.6, 50, 4.0, 0.3], [18.6, 57, 4.0, 0.24], [22.6, 45, 2.8, 0.3], [25.6, 50, 5.0, 0.32]],
	[[1.5, 62, 2.0, 0.24], [3.3, 66, 1.6, 0.24], [5.9, 62, 1.6, 0.24], [7.1, 66, 1.4, 0.22], [9.1, 62, 1.4, 0.22], [11.8, 62, 1.6, 0.24], [12.9, 67, 1.4, 0.24], [15.1, 64, 1.4, 0.24],
		[16.5, 69, 1.2, 0.22], [19.5, 66, 1.6, 0.26], [20.7, 69, 1.6, 0.26], [23.2, 64, 1.4, 0.24], [24.6, 67, 1.0, 0.22], [25.6, 66, 5.0, 0.26]],
	[[6.6, 90, 1.6, 0.18], [7.3, 93, 1.4, 0.16], [12.2, 86, 1.6, 0.18], [13.2, 91, 1.4, 0.16], [20.0, 90, 1.4, 0.2], [20.6, 93, 1.4, 0.2], [21.2, 98, 2.2, 0.18], [25.6, 86, 4.0, 0.18]]]


## The notes of the valley's tune with the first `more` of those, in order.
static func valley_notes(more: int) -> Array:
	var out: Array = VALLEY.duplicate()
	for i in mini(more, VALLEY_MORE.size()):
		out.append_array(VALLEY_MORE[i])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out


## Piece `id` as sound: soft hammers, a warm room, a slow drift of the pitch and a breath of tape hiss.
static func make(id: String) -> AudioStreamWAV:
	return play(compose(id), int((CAROLS if CAROLS.has(id) else PIECES)[id].seed))


## `notes` ([when, key, long, loud], seconds) as sound; `p_seed`: for the hiss.
static func play(notes: Array, p_seed: int) -> AudioStreamWAV:
	var n := int((float(notes[-1][0]) + 7.5) * RATE)
	var dry := PackedFloat32Array()
	dry.resize(n)
	var tones := {}  # the same key is struck again and again: work each out once
	for note: Array in notes:
		var pitch := int(note[1])
		if not tones.has(pitch):
			tones[pitch] = _tone(pitch)
		var tone: PackedFloat32Array = tones[pitch]
		var from := int(float(note[0]) * RATE)
		var held := int((float(note[2]) + 0.35) * RATE)
		var fade := int(0.5 * RATE)
		var loud := float(note[3])
		for i in mini(mini(tone.size(), held + fade), n - from):
			dry[from + i] += tone[i] * loud * (1.0 if i < held else 1.0 - float(i - held) / fade)
	return _finish(dry, p_seed)


## One struck key: a few partials, the high ones gone first, and the soft thump of a felted hammer.
static func _tone(pitch: int) -> PackedFloat32Array:
	var f := 440.0 * pow(2.0, (pitch - 69) / 12.0)
	var long := clampf(4.6 - (pitch - 45) * 0.045, 1.8, 4.8)
	var out := PackedFloat32Array()
	out.resize(int(long * RATE))
	var partials: Array[float] = [1.0, 0.42, 0.17, 0.08, 0.035]
	for h in partials.size():
		var fh := f * (h + 1) * (1.0 + 0.0004 * (h + 1) * (h + 1))
		if fh > RATE * 0.4:
			break
		# A turning point instead of sin() for every sample: many times faster.
		var w := TAU * fh / RATE
		var step := Vector2(cos(w), sin(w)) * exp(-(1.0 + h * 1.25) / (long * 0.36) / RATE)
		var v := Vector2(partials[h], 0.0)
		for i in out.size():
			out[i] += v.y
			v = Vector2(v.x * step.x - v.y * step.y, v.x * step.y + v.y * step.x)
	var rng := RandomNumberGenerator.new()
	rng.seed = pitch
	var soft := 0.0
	var attack := int(0.012 * RATE)
	for i in mini(out.size(), int(0.06 * RATE)):
		soft = lerpf(soft, rng.randf_range(-1.0, 1.0), 0.09)
		if i < attack:
			out[i] *= float(i) / attack
		out[i] += soft * 0.16 * (1.0 - float(i) / (0.06 * RATE))
	var tail := int(0.3 * RATE)
	for i in tail:
		out[out.size() - 1 - i] *= float(i) / tail
	return out


# --- The choir ------------------------------------------------------------------------------------------

## How far apart three singers of one note are (as a share of its pitch), and how loud the partials of a voice are for "oo" and
## "ah": the middles (Hz), widths and strengths of what a mouth lets through.
static var SINGERS: Array[float] = [-0.0042, 0.0007, 0.0051]
static var OO: Array[Array] = [[330.0, 130.0, 1.0], [820.0, 160.0, 0.3], [2400.0, 300.0, 0.03]]
static var AH: Array[Array] = [[680.0, 190.0, 1.0], [1120.0, 220.0, 0.55], [2650.0, 350.0, 0.09]]
const WAVE := 1024


## What each voice of a choir sings of carol `id`: as compose(), but only the tune, the voice under it and a bass; the second
## voice and the bass come in the second time.
static func choir_notes(id: String) -> Array:
	var notes := _carol(id)
	var half: float = (float(notes[-1][0]) - 0.6) * 0.5
	var out: Array = []
	for n: Array in notes:
		if float(n[2]) >= 5.0:
			continue  # (the piano's last chord)
		var loud := float(n[3])
		if loud > 0.46:
			out.append([n[0], n[1], n[2], 0.5, 0])
		elif loud == 0.27:
			out.append([n[0], n[1], n[2], 0.34, 1])
		elif loud == 0.34 and float(n[0]) > half:
			out.append([n[0], int(n[1]) + (12 if int(n[1]) < 41 else 0), n[2], 0.4, 2])
	return out


## Carol `id` sung without words, over a soft piano.
static func make_choir(id: String) -> AudioStreamWAV:
	var notes := _carol(id)
	var n := int((float(notes[-1][0]) + 7.5) * RATE)
	var dry := PackedFloat32Array()
	dry.resize(n)
	var tones := {}
	for note: Array in notes:
		var pitch := int(note[1])
		if not tones.has(pitch):
			tones[pitch] = _tone(pitch)
		var tone: PackedFloat32Array = tones[pitch]
		var from := int(float(note[0]) * RATE)
		var held := mini(tone.size(), int((float(note[2]) + 0.35) * RATE))
		var loud := float(note[3]) * 0.3
		for i in mini(held, n - from):
			dry[from + i] += tone[i] * loud * minf(1.0, float(held - i) / (0.3 * RATE))
	var waves := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = int(CAROLS[id].seed)
	for note: Array in choir_notes(id):
		_sing(dry, note, waves, rng)
	return _finish(dry, int(CAROLS[id].seed))


## Three singers on one note: it swells, trembles a little once it is held, and opens from "oo" towards "ah".
static func _sing(dry: PackedFloat32Array, note: Array, waves: Dictionary, rng: RandomNumberGenerator) -> void:
	var pitch := int(note[1])
	var f := 440.0 * pow(2.0, (pitch - 69) / 12.0)
	if not waves.has(pitch):
		waves[pitch] = [_voice(f, OO), _voice(f, AH)]
	var oo: PackedFloat32Array = waves[pitch][0]
	var ah: PackedFloat32Array = waves[pitch][1]
	var from := int(float(note[0]) * RATE)
	var held := float(note[2]) * 0.96
	var long := mini(int((held + 0.22) * RATE), dry.size() - from)
	var open := rng.randf_range(0.35, 0.9)
	for detune in SINGERS:
		var at := rng.randf() * WAVE
		var late := rng.randf_range(0.0, 0.03)
		var shake := rng.randf() * TAU
		var rate := rng.randf_range(4.8, 5.6)
		var step := f * (1.0 + detune) * WAVE / RATE
		var bend := 1.0
		var loud := 0.0
		var mix := 0.0
		for i in long:
			if i % 32 == 0:
				var s := float(i) / RATE
				bend = 1.0 + 0.0055 * smoothstep(0.25, 0.8, s) * sin(shake + TAU * rate * s)
				loud = float(note[3]) * 0.34 * smoothstep(late, late + 0.11, s) * (1.0 - smoothstep(held - 0.04, held + 0.2, s)) * (0.8 + 0.2 * sin(PI * minf(s / held, 1.0)))
				mix = open * smoothstep(0.03, 0.3, s)
			at += step * bend
			if at >= WAVE:
				at -= WAVE
			var k := int(at)
			dry[from + i] += lerpf(oo[k], ah[k], mix) * loud


## One turn of a voice at `f` Hz whose mouth lets through `shape` (OO or AH), evenly loud.
static func _voice(f: float, shape: Array[Array]) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(WAVE)
	var h := 1
	var power := 0.0
	while f * h < 4500.0:
		var a := 0.0
		for m: Array in shape:
			a += float(m[2]) * exp(-pow((f * h - float(m[0])) / float(m[1]), 2.0) * 0.5)
		a = (a + (0.25 if h == 1 else 0.02)) / pow(h, 0.6)
		power += a * a * 0.5
		for i in WAVE:
			out[i] += a * sin(TAU * h * i / WAVE + h * h * 0.7)
		h += 1
	for i in WAVE:
		out[i] /= sqrt(power)
	return out


## The room round the piano, the wear of the tape, and an even loudness.
static func _finish(dry: PackedFloat32Array, p_seed: int) -> AudioStreamWAV:
	var n := dry.size()
	var wet := PackedFloat32Array()
	wet.resize(n)
	for delay: float in [0.0683, 0.0797, 0.0931]:  # a small, soft room: three echoes that feed themselves
		var line := PackedFloat32Array()
		var size := int(delay * RATE)
		line.resize(size)
		var low := 0.0
		var k := 0
		for i in n:
			var back := line[k]
			low += (back - low) * 0.42
			line[k] = dry[i] + low * 0.8
			wet[i] += back
			k = k + 1 if k + 1 < size else 0
	var rng := RandomNumberGenerator.new()
	rng.seed = p_seed
	var out := PackedFloat32Array()
	out.resize(n)
	var tone := 0.0
	var hiss := 0.0
	var peak := 0.001
	for i in n:
		# The tape runs a hair fast and slow: read from a place that drifts.
		var from := clampf(i - 30.0 - 14.0 * sin(TAU * 0.43 * i / RATE) - 5.0 * sin(TAU * 1.7 * i / RATE), 0.0, n - 2.0)
		var j := int(from)
		var x := lerpf(dry[j] + wet[j] * 0.17, dry[j + 1] + wet[j + 1] * 0.17, from - j)
		tone += (x - tone) * 0.5
		out[i] = tone
		peak = maxf(peak, absf(tone))
	var data := PackedByteArray()
	data.resize(n * 2)
	var gone := int(4.0 * RATE)
	for i in n:
		hiss = lerpf(hiss, rng.randf_range(-1.0, 1.0), 0.35)
		var edge := minf(minf(i / (0.5 * RATE), 1.0), float(n - 1 - i) / gone)
		data.encode_s16(i * 2, int(clampf((out[i] / peak * 0.72 + hiss * 0.0035) * minf(edge, 1.0), -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav
