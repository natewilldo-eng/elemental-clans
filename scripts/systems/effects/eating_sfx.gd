class_name EatingSfx
extends RefCounted
## S8-6: the sounds of eating, made in code (nothing to license): a bite, a chew with the mouth closed, a sip and a swallow.
## There are a few of each, a little different, and never the same one twice running.

const KINDS := ["bite", "chew", "sip", "swallow"]
const VARIANTS := 4
const RATE := 22050

static var _made: Dictionary = {}
static var _last: Dictionary = {}


## A sound for `how` (KINDS), of food that is "crisp" or "soft" to bite on.
static func pick(how: String, feel: String) -> AudioStreamWAV:
	var kind := "%s:%s" % [how, feel if how == "bite" or how == "chew" else ""]
	var nth := randi() % VARIANTS
	if nth == int(_last.get(kind, -1)):
		nth = (nth + 1 + randi() % (VARIANTS - 1)) % VARIANTS
	_last[kind] = nth
	var key := "%s:%d" % [kind, nth]
	if not _made.has(key):
		_made[key] = _make(how, feel == "crisp", hash(key))
	return _made[key]


static func _make(how: String, crisp: bool, from: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = from
	match how:
		"bite":
			# Teeth going through: a soft press, and for a crust a scatter of small cracks, thick at first and then fewer.
			var s := _noise(rng, 0.2, 420.0, 0.8, func(t: float) -> float: return _hump(t, 0.0, 0.16))
			if crisp:
				var at := 0.008
				while at < 0.15:
					_add(s, _noise(rng, 0.02, rng.randf_range(900.0, 2300.0), 2.0, func(t: float) -> float: return minf(1.0, t * 1500.0) * exp(-260.0 * t)),
						at, rng.randf_range(0.35, 1.0) * (1.0 - at * 4.0))
					at += rng.randf_range(0.006, 0.026)
			else:
				_add(s, _noise(rng, 0.09, 850.0, 1.0, func(t: float) -> float: return _hump(t, 0.0, 0.08)), 0.02, 0.45)
			return _wav(s, 0.6 if crisp else 0.42)
		"chew":
			# The same behind closed lips: low and dull, a press and a smaller one as the jaw lets go.
			var s := _noise(rng, 0.26, rng.randf_range(260.0, 340.0), 0.9, func(t: float) -> float: return _hump(t, 0.0, 0.13) + _hump(t, 0.13, 0.12) * 0.45)
			if crisp:
				for i in 4:
					_add(s, _noise(rng, 0.02, rng.randf_range(500.0, 900.0), 1.5, func(t: float) -> float: return minf(1.0, t * 800.0) * exp(-220.0 * t)),
						rng.randf_range(0.01, 0.12), rng.randf_range(0.2, 0.45))
			return _wav(s, 0.32)
		"sip":
			var wobble := rng.randf_range(17.0, 23.0)
			return _wav(_noise(rng, 0.32, rng.randf_range(1300.0, 1700.0), 1.6,
				func(t: float) -> float: return _hump(t, 0.0, 0.31) * (0.75 + 0.25 * sin(TAU * wobble * t))), 0.24)
	# A swallow: one low, round "glup".
	var out := PackedFloat32Array()
	out.resize(int(0.17 * RATE))
	var phase := 0.0
	var low := rng.randf_range(105.0, 130.0)
	for i in out.size():
		var t := float(i) / RATE
		phase += TAU * (low + 130.0 * pow(t / 0.17, 2.0)) / RATE
		out[i] = (sin(phase) + 0.25 * sin(phase * 2.0)) * _hump(t, 0.0, 0.165)
	return _wav(out, 0.3)


## Up and down again without an edge, from `start` for `long` seconds.
static func _hump(t: float, start: float, long: float) -> float:
	var u := (t - start) / long
	return pow(sin(PI * sqrt(u)), 2.0) if u > 0.0 and u < 1.0 else 0.0


## Noise round `hz` (the higher `q`, the narrower), shaped by `shape`(seconds).
static func _noise(rng: RandomNumberGenerator, seconds: float, hz: float, q: float, shape: Callable) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(seconds * RATE))
	var w := TAU * hz / RATE
	var alpha := sin(w) / (2.0 * q)
	var b := alpha / (1.0 + alpha)
	var a1 := -2.0 * cos(w) / (1.0 + alpha)
	var a2 := (1.0 - alpha) / (1.0 + alpha)
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	var peak := 0.0001
	for i in out.size():
		var x := rng.randf_range(-1.0, 1.0)
		var y := b * (x - x2) - a1 * y1 - a2 * y2
		x2 = x1
		x1 = x
		y2 = y1
		y1 = y
		out[i] = y * float(shape.call(float(i) / RATE))
		peak = maxf(peak, absf(out[i]))
	for i in out.size():
		out[i] /= peak
	return out


static func _add(to: PackedFloat32Array, what: PackedFloat32Array, at: float, loud: float) -> void:
	var from := int(at * RATE)
	for i in mini(what.size(), to.size() - from):
		to[from + i] += what[i] * loud


static func _wav(s: PackedFloat32Array, loud: float) -> AudioStreamWAV:
	var peak := 0.0001
	for v in s:
		peak = maxf(peak, absf(v))
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i in s.size():
		var ends := minf(1.0, (s.size() - 1 - i) / 60.0)
		data.encode_s16(i * 2, int(s[i] / peak * loud * ends * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	return wav
