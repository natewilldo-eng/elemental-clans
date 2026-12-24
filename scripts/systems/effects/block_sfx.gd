class_name BlockSfx
extends RefCounted
## Short sound effects made in code (no audio files, so nothing to license): a crunch when a block
## breaks, a thump when one is placed, and a soft thud when a player lands from a fall.
## Each block material sounds a little different. Streams are generated once and cached.
##
## kinds: "break", "place", "land"; and chime() for a ruin rebuilt.

const MIX_RATE := 22050

static var _cache: Dictionary = {}


## The sound for `kind` on block `block_id` (ignored for "land").
static func stream(kind: String, block_id: int = 0) -> AudioStreamWAV:
	var key := "%s:%d" % [kind, block_id if kind != "land" else 0]
	if not _cache.has(key):
		_cache[key] = _make(kind, block_id)
	return _cache[key]


## 0 soft earth (grass, dirt), 1 stone, 2 wood, 3 glass.
static func material_of(block_id: int) -> int:
	match block_id:
		TerrainGenerator.STONE, TerrainGenerator.ROAD:
			return 1
		BlockLibrary.PLANKS:
			return 2
		BlockLibrary.GLASS:
			return 3
	return 0


static func _make(kind: String, block_id: int) -> AudioStreamWAV:
	var mat := material_of(block_id)
	var length := 0.2
	var decay := 22.0     # how fast it fades (higher = shorter)
	var noise_amt := 0.8  # crunch
	var smooth := 0.6     # low-pass amount: higher = more muffled
	var tone_hz := 0.0    # a ringing tone on top (wood, glass)
	var tone_amt := 0.0
	var thump := 0.0      # low sine "body"
	match kind:
		"place":
			length = 0.12; decay = 38.0; noise_amt = 0.35; thump = 0.7
		"land":
			length = 0.25; decay = 18.0; noise_amt = 0.45; smooth = 0.85; thump = 0.9
	if kind != "land":
		match mat:
			1: smooth = 0.25; noise_amt *= 1.1                      # stone: bright, gritty
			2: smooth = 0.5; tone_hz = 320.0; tone_amt = 0.35        # wood: hollow knock
			3: smooth = 0.1; tone_hz = 2400.0; tone_amt = 0.45; decay *= 0.6  # glass: ring
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind) ^ (mat * 7919)
	var n := int(length * MIX_RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var lp := 0.0
	for i in range(n):
		var t := float(i) / MIX_RATE
		var env := exp(-decay * t) * minf(1.0, t * 800.0)  # fast attack, no click
		lp = lerpf(rng.randf_range(-1.0, 1.0), lp, smooth)
		var s := lp * noise_amt
		if thump > 0.0:
			s += sin(TAU * 110.0 * t * (1.0 - t * 2.0)) * thump  # pitch falls a little
		if tone_amt > 0.0:
			s += sin(TAU * tone_hz * t) * tone_amt
		var v := int(clampf(s * env * 0.6, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav


## S7-22: a bite of something to eat: a few quick crunches; or, for a `drink`, a gulp.
static func bite(drink: bool) -> AudioStreamWAV:
	var key := "gulp" if drink else "munch"
	if _cache.has(key):
		return _cache[key]
	var n := int((0.2 if drink else 0.22) * MIX_RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var lp := 0.0
	var phase := 0.0
	for i in range(n):
		var t := float(i) / MIX_RATE
		var s := 0.0
		if drink:
			phase += TAU * lerpf(150.0, 420.0, pow(t / 0.2, 2.0)) / MIX_RATE  # the pitch runs up as it goes down
			s = sin(phase) * sin(PI * t / 0.2) * 0.7
		else:
			lp = lerpf(rng.randf_range(-1.0, 1.0), lp, 0.45)
			for k in 3:
				var u := t - k * 0.055
				if u >= 0.0:
					s += lp * exp(-55.0 * u) * minf(1.0, u * 900.0) * (1.0 - k * 0.22)
			s += sin(TAU * 130.0 * t) * exp(-30.0 * t) * minf(1.0, t * 400.0) * 0.3
			s *= minf(1.0, (0.22 - t) * 60.0)  # (it ends in silence)
		data.encode_s16(i * 2, int(clampf(s * 0.7, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	_cache[key] = wav
	return wav


## A soft rising three-note chime, for something finished together (S4-11: a ruin rebuilt).
static func chime() -> AudioStreamWAV:
	if _cache.has("chime"):
		return _cache.chime
	var notes: Array[float] = [523.25, 659.25, 783.99]  # three notes, a little apart
	var n := int(1.8 * MIX_RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var t := float(i) / MIX_RATE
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
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	_cache["chime"] = wav
	return wav
