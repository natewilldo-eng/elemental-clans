class_name WindSound
extends AudioStreamPlayer
## Wind high up (S4-7): a soft, gusting rush that fades in as the local player climbs above the
## hills and is loudest on the peaks. Made in code (no audio file, nothing to license). Local only:
## every player hears their own wind.

## Silent at or below this height; full at FULL_HEIGHT.
const QUIET_HEIGHT := 50.0
const FULL_HEIGHT := 92.0
## Loudest volume (linear) and how fast it follows the player's height (per second).
const MAX_VOLUME := 0.55
const FOLLOW := 0.5
const MIX_RATE := 22050
const LOOP_SECONDS := 8.0

## Callable() -> Vector3: where the local player is (set by the world). Unset: silent.
var player_position: Callable
## S10-1: 0..1: how much of it is heard (the silent valley).
var quiet := 1.0
var _level := 0.0

static var _stream: AudioStreamWAV


func _ready() -> void:
	stream = make_stream()
	volume_db = linear_to_db(0.0001)
	bus = &"Master"


func _process(delta: float) -> void:
	var target := 0.0
	if player_position.is_valid():
		target = level_for_height((player_position.call() as Vector3).y) * quiet
	_level = move_toward(_level, target, FOLLOW * delta)
	if _level <= 0.001:
		if playing:
			stop()
		return
	if not playing:
		play()
	volume_db = linear_to_db(_level * MAX_VOLUME)


## How loud the wind is (0..1) for a player standing at height `y`.
static func level_for_height(y: float) -> float:
	return smoothstep(QUIET_HEIGHT, FULL_HEIGHT, y)


## The looping wind: low-passed noise whose loudness and brightness drift in slow gusts. The end is
## blended into the start so the loop has no seam.
static func make_stream() -> AudioStreamWAV:
	if _stream != null:
		return _stream
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var n := int(LOOP_SECONDS * MIX_RATE)
	var fade := MIX_RATE  # one second blended over the seam
	var raw := PackedFloat32Array()
	raw.resize(n + fade)
	var lp := 0.0
	var lp2 := 0.0
	for i in range(n + fade):
		var t := float(i) / MIX_RATE
		var gust := 0.55 + 0.25 * sin(TAU * t / LOOP_SECONDS * 2.0) + 0.2 * sin(TAU * t / LOOP_SECONDS * 3.0 + 1.3)
		var bright := 0.94 - 0.05 * gust  # gusts are a little brighter
		lp = lerpf(rng.randf_range(-1.0, 1.0), lp, bright)
		lp2 = lerpf(lp, lp2, 0.6)
		raw[i] = lp2 * gust * 3.0
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var s := raw[i]
		if i < fade:  # blend the extra tail into the head
			var k := float(i) / fade
			s = lerpf(raw[n + i], raw[i], k)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	_stream = wav
	return wav
