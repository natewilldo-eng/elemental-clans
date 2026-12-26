class_name PlaceSounds
extends Node
## S5-10: what a place sounds like: waves by the sea, birdsong by day where there are trees, and wind in
## the leaves of Ruinwood. Made in code on a worker thread (no files); each player hears their own.

const WAVES := "waves"
const BIRDS := "birds"
const LEAVES := "leaves"
const MIX_RATE := 22050
## Loudest volume (linear) of each.
static var VOLUME: Dictionary = {WAVES: 0.42, BIRDS: 0.3, LEAVES: 0.32}
static var SECONDS: Dictionary = {WAVES: 14.0, BIRDS: 26.0, LEAVES: 9.0}
## How far inland and out to sea waves are heard (blocks), and how fast sounds come and go.
const INLAND := 55.0
const OFFSHORE := 90.0
const FOLLOW := 0.35

var world_seed := 0
var day_night: DayNight
## Callable() -> Vector3 or null: the local player.
var player_position: Callable
## S10-1: 0..1: how much of it all is heard (the silent valley).
var quiet := 1.0

var _players: Dictionary = {}  # sound -> AudioStreamPlayer
var _levels: Dictionary = {}
var _targets: Dictionary = {}
var _since := 1.0
var _task := -1

static var _streams: Dictionary = {}


func setup(p_seed: int, p_day_night: DayNight) -> void:
	world_seed = p_seed
	day_night = p_day_night
	for s: String in [WAVES, BIRDS, LEAVES]:
		var p := AudioStreamPlayer.new()
		p.name = s.capitalize()
		add_child(p)
		_players[s] = p
		_levels[s] = 0.0
		_targets[s] = 0.0


func _ready() -> void:
	if _streams.is_empty():
		_task = WorkerThreadPool.add_task(PlaceSounds.make_all.bind(_streams), false, "sounds")


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Makes every sound into `into` (a second or so: done on a worker thread).
static func make_all(into: Dictionary) -> void:
	var made := {WAVES: _make_waves(), BIRDS: _make_birds(), LEAVES: _make_leaves()}
	into.merge(made)


## How loud waves are `out` blocks out to sea (below 0: inland) at height `y`.
static func waves_at(out: float, y: float) -> float:
	var near := 1.0 - smoothstep(0.0, INLAND, -out) if out < 0.0 else 1.0 - 0.6 * smoothstep(20.0, OFFSHORE, out)
	return near * (1.0 - 0.8 * smoothstep(TerrainGenerator.SEA_LEVEL + 10.0, TerrainGenerator.SEA_LEVEL + 45.0, y))


## How loud birds are at hour `h`: a chorus at dawn, quieter through the day, none after dusk. `woods`:
## how much this is a place for them (0..1). They hush in the rain.
static func birds_at(h: float, woods: float, rain: float) -> float:
	var day := smoothstep(5.0, 6.0, h) * (1.0 - smoothstep(18.3, 19.4, h))
	var chorus := 1.0 - 0.5 * smoothstep(8.0, 10.5, h)
	return day * chorus * woods * (1.0 - 0.85 * rain)


## How loud each sound is for someone at `at` ({waves, birds, leaves}), at hour `h` with `rain`.
static func levels_at(p_seed: int, at: Vector3, h: float, rain: float) -> Dictionary:
	var x := floori(at.x)
	var z := floori(at.z)
	var coast := TerrainGenerator.coast_weight(p_seed, x, z)
	var ruin := TerrainGenerator.ruinwood_weight(p_seed, x, z)
	var high := TerrainGenerator.highland_weight(p_seed, x, z)
	# Under the ground there is nothing to hear.
	var ground := float(maxi(TerrainGenerator.height_at(p_seed, x, z), TerrainGenerator.SEA_LEVEL))
	var open := smoothstep(ground - 7.0, ground - 1.0, at.y)
	var out := TerrainGenerator.out_to_sea(p_seed, x, z)
	return {WAVES: waves_at(out, at.y) * open if out > -INLAND else 0.0,
		BIRDS: birds_at(h, clampf(1.0 - 0.8 * coast - 0.75 * high, 0.0, 1.0), rain) * open,
		LEAVES: ruin * open * 0.9}


func _process(delta: float) -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if day_night == null or _streams.is_empty():
		return
	_since += delta
	if _since >= 0.3:
		_since = 0.0
		var at: Variant = player_position.call() if player_position.is_valid() else null
		if at is Vector3:
			_targets = levels_at(world_seed, at, day_night.clock.hour, day_night.rain_amount)
	for s: String in _players:
		var p: AudioStreamPlayer = _players[s]
		_levels[s] = move_toward(float(_levels[s]), float(_targets[s]), FOLLOW * delta)
		var level: float = float(_levels[s]) * quiet
		if level <= 0.002:
			if p.playing:
				p.stop()
			continue
		if not p.playing:
			p.stream = _streams[s]
			p.play()
		p.volume_db = linear_to_db(level * float(VOLUME[s]))


## Waves rolling in: each a swell of low, soft noise that breaks, hisses and draws back.
static func _make_waves() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var n := int(SECONDS[WAVES] * MIX_RATE)
	var fade := MIX_RATE
	var raw := PackedFloat32Array()
	raw.resize(n + fade)
	var soft := 0.0
	var deep := 0.0
	for i in n + fade:
		var t := fposmod(float(i) / n, 1.0)
		var white := rng.randf_range(-1.0, 1.0)
		# Two waves in the loop, not quite alike.
		var u := fposmod(t * 2.0 + 0.06 * sin(TAU * t), 1.0)
		var swell := smoothstep(0.0, 0.34, u) * (1.0 - smoothstep(0.36, 0.95, u))
		var hiss := smoothstep(0.28, 0.42, u) * (1.0 - smoothstep(0.45, 1.0, u))
		soft = lerpf(white, soft, 0.9 - 0.25 * hiss)
		deep = lerpf(white, deep, 0.988)
		raw[i] = deep * (1.0 + 2.4 * swell) + (soft - deep) * (0.04 + 0.4 * hiss)
	return _loop(raw, n, fade)


## Birdsong: a few kinds of small calls, each a run of whistled notes, now near and now far, with quiet between.
static func _make_birds() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var n := int(SECONDS[BIRDS] * MIX_RATE)
	var raw := PackedFloat32Array()
	raw.resize(n)
	var t := 0.4
	while t < SECONDS[BIRDS] - 2.6:
		var kind := rng.randi_range(0, 3)
		var loud := rng.randf_range(0.12, 0.6)
		var base := rng.randf_range(2300.0, 3600.0)
		var at := t
		for note in ([3, 5, 2, 7][kind] as int):
			match kind:
				0:  # two falling notes and a turn up
					_whistle(raw, at, 0.16, base * (1.25 - 0.14 * note), base * (1.05 - 0.1 * note + (0.35 if note == 2 else 0.0)), loud)
					at += 0.22
				1:  # a run of short chips
					_whistle(raw, at, 0.055, base * 1.35, base * 0.95, loud * 0.8)
					at += 0.115
				2:  # a long, sliding whistle
					_whistle(raw, at, 0.42, base * 0.72, base * (0.95 if note == 0 else 0.6), loud * 0.8)
					at += 0.5
				_:  # a trill
					_whistle(raw, at, 0.07, base * (1.1 if note % 2 == 0 else 1.32), base * 1.2, loud * 0.6)
					at += 0.085
		t += rng.randf_range(0.5, 2.3)
	return _loop(raw, n, 0)


## Adds one whistled note to `raw`: from pitch `a` to `b` (Hz) over `seconds`.
static func _whistle(raw: PackedFloat32Array, at: float, seconds: float, a: float, b: float, loud: float) -> void:
	var from := int(at * MIX_RATE)
	var count := int(seconds * MIX_RATE)
	var turn := 0.0
	for i in count:
		var u := float(i) / count
		turn += TAU * lerpf(a, b, u) / MIX_RATE
		if from + i < raw.size():
			raw[from + i] += sin(turn + 0.3 * sin(turn * 0.02)) * sin(PI * u) * loud * 0.5


## Wind in many leaves: a high, dry rustle that comes and goes in slow gusts.
static func _make_leaves() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	var n := int(SECONDS[LEAVES] * MIX_RATE)
	var fade := MIX_RATE
	var raw := PackedFloat32Array()
	raw.resize(n + fade)
	var soft := 0.0
	var deep := 0.0
	for i in n + fade:
		var t := float(i) / n
		var gust := 0.45 + 0.3 * sin(TAU * t) + 0.18 * sin(TAU * t * 3.0 + 0.8)
		var white := rng.randf_range(-1.0, 1.0)
		soft = lerpf(white, soft, 0.62)
		deep = lerpf(white, deep, 0.93)
		raw[i] = (soft - deep) * gust * 0.7 + deep * gust * 0.5
	return _loop(raw, n, fade)


## A looping sound from `raw`, its extra `fade` samples blended over the seam.
static func _loop(raw: PackedFloat32Array, n: int, fade: int) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var s := raw[i] if i >= fade else lerpf(raw[n + i], raw[i], float(i) / fade)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = n
	return wav
