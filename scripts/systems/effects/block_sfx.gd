class_name BlockSfx
extends RefCounted
## Short sound effects made in code (no audio files, so nothing to license): a block breaking, one being put down (and struck),
## and a soft thud when a player lands from a fall. S11-3: every kind of material has its own sound, and a few of each, a little
## different, so that digging is not the same noise over and over.
##
##   BlockEffects.sound(self, at, BlockSfx.pick("break", block_id))
##
## kinds: "break", "place", "land"; and chime() for a ruin rebuilt.

const VARIANTS := 4
const MATERIALS := ["earth", "stone", "wood", "glass", "sand", "snow", "leaf", "cloth"]
## What a block sounds like, by the tool that digs it (data/digging.json).
const BY_TOOL := {"pick": "stone", "axe": "wood", "shovel": "earth"}
## The others, and exceptions, by a part of their item's name.
const BY_NAME := {"sand": "sand", "snow": "snow", "ice": "glass", "glass": "glass", "lamp": "glass", "lantern": "glass", "light": "glass", "candle": "glass",
	"star": "glass", "rug": "cloth", "cat_bed": "cloth", "pet_bed": "cloth", "stocking": "cloth", "present": "cloth", "bowl": "wood"}

static var _cache: Dictionary = {}
static var _last: Dictionary = {}
static var _materials: Dictionary = {}  # block id -> its material
static var _items: Dictionary = {}  # block id -> item id


## One of the sounds for `kind` on block `block_id`, never the same twice running.
static func pick(kind: String, block_id: int = 0) -> AudioStreamWAV:
	var group := _group(kind, block_id)
	var nth := randi() % VARIANTS
	if nth == int(_last.get(group, -1)):
		nth = (nth + 1 + randi() % (VARIANTS - 1)) % VARIANTS
	_last[group] = nth
	return stream(kind, block_id, nth)


## Sound `nth` for `kind` on block `block_id` (ignored for "land").
static func stream(kind: String, block_id: int = 0, nth: int = 0) -> AudioStreamWAV:
	var key := "%s:%d" % [_group(kind, block_id), nth]
	if not _cache.has(key):
		_cache[key] = _make(kind, material_of(block_id), hash(key))
	return _cache[key]


static func _group(kind: String, block_id: int) -> String:
	return kind if kind == "land" else "%s:%s" % [kind, material_of(block_id)]


## What block `block_id` sounds like: one of MATERIALS.
static func material_of(block_id: int) -> String:
	if not _materials.has(block_id):
		_materials[block_id] = _look_up(block_id)
	return _materials[block_id]


static func _look_up(block_id: int) -> String:
	if _items.is_empty():
		var all: Dictionary = JsonUtil.read_file("res://data/items.json").items
		for item: String in all:
			if (all[item] as Dictionary).has("block_id"):
				_items[int(all[item].block_id)] = item
		_items["dig"] = JsonUtil.read_file("res://data/digging.json").blocks
	var id := BlockLibrary.item_block(block_id)
	if BlockLibrary.is_door_top(block_id):
		id = BlockLibrary.DOOR
	elif block_id == BlockLibrary.BED_HEAD:
		id = BlockLibrary.BED
	var name := str(_items.get(id, ""))
	for part: String in BY_NAME:
		if name.contains(part):
			return BY_NAME[part]
	var dig: Variant = (_items.dig as Dictionary).get(name)
	if dig is Array:
		return BY_TOOL.get(str(dig[1]), "leaf")
	return "earth"


static func _make(kind: String, mat: String, from: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = from
	if kind == "land":
		var soft := EatingSfx._noise(rng, 0.25, 260.0, 0.7, func(t: float) -> float: return _tap(t, 20.0))
		EatingSfx._add(soft, _low(rng, 0.16, 95.0, 24.0), 0.0, 0.9)
		return EatingSfx._wav(soft, 0.5)
	var breaks := kind == "break"
	var s := PackedFloat32Array()
	s.resize(int((0.34 if breaks else 0.18) * EatingSfx.RATE))
	match mat:
		"stone":  # a dull clack, then small pieces falling
			_grain(s, rng, 0.0, 0.07, rng.randf_range(620.0, 800.0), 1.6, 60.0, 0.8)
			EatingSfx._add(s, _low(rng, 0.12, rng.randf_range(135.0, 165.0), 34.0), 0.0, 0.6)
			if breaks:
				_scatter(s, rng, 6, 0.04, 0.26, 900.0, 1900.0, 0.4)
		"wood":  # a hollow knock, and when it gives, a few cracks
			var hz := rng.randf_range(250.0, 310.0)
			_grain(s, rng, 0.0, 0.12, hz, 5.0, 32.0, 0.9)
			_grain(s, rng, 0.0, 0.06, hz * 2.4, 4.0, 60.0, 0.35)
			EatingSfx._add(s, _low(rng, 0.1, 120.0, 40.0), 0.0, 0.35)
			if breaks:
				_scatter(s, rng, 4, 0.03, 0.16, 700.0, 1300.0, 0.4)
		"glass":  # a clear, small ring; broken, some more of them
			_ring(s, rng.randf_range(1500.0, 1750.0), 0.0, 26.0, 0.5)
			EatingSfx._add(s, _low(rng, 0.07, 210.0, 50.0), 0.0, 0.5)
			if breaks:
				for i in 5:
					_ring(s, rng.randf_range(1800.0, 3000.0), rng.randf_range(0.02, 0.18), 30.0, rng.randf_range(0.12, 0.3))
		"sand":
			_swish(s, rng, 0.2 if breaks else 0.13, 1250.0, 0.6)
			EatingSfx._add(s, _low(rng, 0.1, 100.0, 40.0), 0.0, 0.3)
		"snow":  # it creaks a little as it is pressed
			_swish(s, rng, 0.2 if breaks else 0.14, 620.0, 1.2)
			_scatter(s, rng, 7, 0.01, 0.13, 500.0, 900.0, 0.5)
		"leaf":
			_swish(s, rng, 0.24 if breaks else 0.14, 1700.0, 0.7)
			_scatter(s, rng, 5, 0.02, 0.18, 1100.0, 2200.0, 0.4)
		"cloth":
			_swish(s, rng, 0.2 if breaks else 0.14, 420.0, 0.7)
		_:  # earth: a soft crumble
			_grain(s, rng, 0.0, 0.14, 330.0, 0.8, 28.0, 0.8)
			EatingSfx._add(s, _low(rng, 0.1, 105.0, 36.0), 0.0, 0.5)
			if breaks:
				_scatter(s, rng, 7, 0.02, 0.2, 450.0, 950.0, 0.45)
	var loud := 0.5 if mat in ["stone", "wood", "earth"] else 0.32 if mat == "glass" else 0.26
	return EatingSfx._wav(s, loud * (1.0 if breaks else 0.85))


## Quick to begin (without a click), then dying away.
static func _tap(t: float, fade: float) -> float:
	return minf(1.0, t * 500.0) * exp(-fade * t)


## A short burst of noise round `hz`.
static func _grain(s: PackedFloat32Array, rng: RandomNumberGenerator, at: float, long: float, hz: float, q: float, fade: float, loud: float) -> void:
	EatingSfx._add(s, EatingSfx._noise(rng, long, hz, q, func(t: float) -> float: return _tap(t, fade) * minf(1.0, (long - t) * 200.0)), at, loud)


## `n` small pieces between `first` and `last` seconds, fainter as they go.
static func _scatter(s: PackedFloat32Array, rng: RandomNumberGenerator, n: int, first: float, last: float, low: float, high: float, loud: float) -> void:
	for i in n:
		var at := rng.randf_range(first, last)
		_grain(s, rng, at, 0.03, rng.randf_range(low, high), 2.0, 130.0, loud * rng.randf_range(0.4, 1.0) * (1.0 - at / last * 0.6))


## A rustle that swells and goes.
static func _swish(s: PackedFloat32Array, rng: RandomNumberGenerator, long: float, hz: float, q: float) -> void:
	EatingSfx._add(s, EatingSfx._noise(rng, long, hz * rng.randf_range(0.9, 1.1), q, func(t: float) -> float: return EatingSfx._hump(t, 0.0, long)), 0.0, 1.0)


## A low thump whose pitch falls a little.
static func _low(rng: RandomNumberGenerator, long: float, hz: float, fade: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(long * EatingSfx.RATE))
	var f := hz * rng.randf_range(0.94, 1.06)
	for i in out.size():
		var t := float(i) / EatingSfx.RATE
		out[i] = sin(TAU * f * t * (1.0 - t)) * _tap(t, fade) * minf(1.0, (long - t) * 200.0)
	return out


static func _ring(s: PackedFloat32Array, hz: float, at: float, fade: float, loud: float) -> void:
	for i in range(int(at * EatingSfx.RATE), s.size()):
		var t := float(i) / EatingSfx.RATE - at
		s[i] += (sin(TAU * hz * t) + 0.3 * sin(TAU * hz * 2.76 * t) * exp(-20.0 * t)) * _tap(t, fade) * loud


## A soft rising three-note chime, for something finished together (S4-11: a ruin rebuilt).
static func chime() -> AudioStreamWAV:
	if not _cache.has("chime"):
		_cache["chime"] = make_chime()
	return _cache.chime


## Any thread: it takes about 100 ms, so whoever needs it soon has it made ahead (BannerCard, S18-1).
static func make_chime() -> AudioStreamWAV:
	var notes: Array[float] = [523.25, 659.25, 783.99]  # three notes, a little apart
	var n := int(1.8 * EatingSfx.RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var t := float(i) / EatingSfx.RATE
		var s := 0.0
		for k in notes.size():
			var u := t - k * 0.18
			if u < 0.0:
				continue
			var env := exp(-2.6 * u) * minf(1.0, u * 200.0)
			s += (sin(TAU * notes[k] * u) + 0.25 * sin(TAU * notes[k] * 2.0 * u)) * env
		data.encode_s16(i * 2, int(clampf(s * 0.25, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = EatingSfx.RATE
	wav.stereo = false
	wav.data = data
	return wav
