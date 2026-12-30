class_name CombatSfx
extends RefCounted
## S22-2: the sounds of fighting with light and crystal, made in code: glass that rings, never anything that is hurt. warm() makes them
## ahead on a worker thread.

const KINDS: Array[String] = ["swing", "strong", "strike", "glance", "shatter", "block", "parry", "broken", "draw", "loose", "stick", "warn", "charge", "step", "rise", "boom", "gulp", "crack"]

static var _made: Dictionary = {}
static var _lock := Mutex.new()


static func pick(kind: String) -> AudioStreamWAV:
	_lock.lock()
	if not _made.has(kind):
		_made[kind] = _make(kind)
	var s: AudioStreamWAV = _made[kind]
	_lock.unlock()
	return s


static func warm() -> void:
	for kind in KINDS:
		pick(kind)
	pick("drums")


static func _make(kind: String) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	if kind == "drums":
		return _drums(rng)
	var long: float = {"shatter": 1.1, "parry": 1.4, "warn": 0.6, "charge": 0.8, "rise": 1.2, "draw": 0.8, "broken": 1.0, "boom": 1.3, "gulp": 3.0, "crack": 2.2}.get(kind, 0.45)
	var s := PackedFloat32Array()
	s.resize(int(long * EatingSfx.RATE))
	match kind:
		"swing":
			BlockSfx._swish(s, rng, 0.2, 1500.0, 1.4)
			BlockSfx._ring(s, 1320.0, 0.03, 16.0, 0.12)
		"strong":
			BlockSfx._swish(s, rng, 0.34, 900.0, 1.2)
			BlockSfx._ring(s, 880.0, 0.05, 8.0, 0.25)
			BlockSfx._ring(s, 1320.0, 0.05, 9.0, 0.15)
		"strike":
			BlockSfx._ring(s, 1760.0, 0.0, 14.0, 0.5)
			BlockSfx._scatter(s, rng, 7, 0.0, 0.16, 2500.0, 5200.0, 0.8)
		"glance":
			BlockSfx._ring(s, 2900.0, 0.0, 26.0, 0.35)
			BlockSfx._grain(s, rng, 0.0, 0.08, 700.0, 1.5, 40.0, 0.8)
		"shatter":
			for k in 5:
				BlockSfx._ring(s, 1100.0 + 520.0 * k, k * 0.035, 7.0 + k, 0.2)
			BlockSfx._scatter(s, rng, 34, 0.0, 0.7, 2400.0, 6800.0, 1.0)
		"block":
			BlockSfx._grain(s, rng, 0.0, 0.18, 260.0, 1.2, 22.0, 1.4)
			BlockSfx._ring(s, 660.0, 0.0, 11.0, 0.35)
		"parry":
			for note: float in [880.0, 1320.0, 1760.0]:
				BlockSfx._ring(s, note, 0.0, 4.0, 0.3)
			BlockSfx._grain(s, rng, 0.0, 0.1, 400.0, 1.2, 30.0, 0.9)
		"broken":
			BlockSfx._ring(s, 440.0, 0.0, 5.0, 0.3)
			BlockSfx._ring(s, 415.0, 0.05, 5.0, 0.3)
			BlockSfx._scatter(s, rng, 16, 0.0, 0.4, 1800.0, 4000.0, 0.7)
		"draw":
			for k in 9:
				BlockSfx._grain(s, rng, 0.05 + k * 0.075, 0.04, 380.0 + k * 34.0, 5.0, 60.0, 0.35 + k * 0.03)
		"loose":
			BlockSfx._ring(s, 196.0, 0.0, 15.0, 0.6)
			BlockSfx._swish(s, rng, 0.25, 2600.0, 1.6)
		"stick":
			BlockSfx._grain(s, rng, 0.0, 0.08, 520.0, 1.5, 45.0, 1.2)
			BlockSfx._ring(s, 1480.0, 0.02, 9.0, 0.2)
		"boom":  # it has come down
			for i in s.size():
				var t := float(i) / EatingSfx.RATE
				s[i] = sin(TAU * (46.0 * t + 1.6 * (1.0 - exp(-t * 18.0)))) * exp(-t * 4.5) * 1.3
			BlockSfx._grain(s, rng, 0.0, 0.3, 140.0, 0.8, 9.0, 1.3)
			BlockSfx._scatter(s, rng, 18, 0.05, 0.6, 1800.0, 4200.0, 0.35)
		"gulp":  # light running backwards into it
			for i in s.size():
				var t := float(i) / EatingSfx.RATE
				var u := float(i) / s.size()
				s[i] = (sin(TAU * (330.0 - 60.0 * u) * t) + 0.6 * sin(TAU * (495.0 - 90.0 * u) * t)) * (0.55 + 0.45 * sin(TAU * 5.0 * t)) * smoothstep(0.0, 0.15, u) * (1.0 - smoothstep(0.85, 1.0, u)) * 0.45
		"crack":
			for k in 7:
				BlockSfx._ring(s, 330.0 + 260.0 * k, k * 0.07, 3.0 + k, 0.2)
			BlockSfx._grain(s, rng, 0.0, 0.4, 180.0, 0.9, 8.0, 1.2)
			BlockSfx._scatter(s, rng, 60, 0.0, 1.5, 1900.0, 6800.0, 0.9)
		"step":
			BlockSfx._swish(s, rng, 0.22, 700.0, 0.9)
		"warn", "charge", "rise":  # something gathering: a tone that climbs
			var low: float = {"warn": 520.0, "charge": 160.0, "rise": 110.0}[kind]
			var high: float = {"warn": 1250.0, "charge": 420.0, "rise": 240.0}[kind]
			var phase := 0.0
			for i in s.size():
				var u := float(i) / s.size()
				phase += TAU * lerpf(low, high, u * u) / EatingSfx.RATE
				s[i] = (sin(phase) + 0.35 * sin(phase * 2.01) + 0.2 * sin(phase * 3.02)) * u * minf((1.0 - u) * 12.0, 1.0) * 0.6
	return EatingSfx._wav(s, 0.8)


## Low drums under a fight, as a loop of four beats.
static func _drums(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var beat := 0.44
	var n := int(beat * 4.0 * EatingSfx.RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for hit: Array in [[0.0, 58.0, 1.0], [0.75, 58.0, 0.5], [1.5, 74.0, 0.7], [2.0, 58.0, 0.95], [2.75, 87.0, 0.5], [3.25, 74.0, 0.6], [3.5, 74.0, 0.75]]:
		var at := int(float(hit[0]) * beat * EatingSfx.RATE)
		for i in int(0.5 * EatingSfx.RATE):
			var t := float(i) / EatingSfx.RATE
			var v := sin(TAU * float(hit[1]) * (t + 0.03 * (1.0 - exp(-t * 30.0)))) * exp(-t * 11.0) * minf(t * 400.0, 1.0)
			s[(at + i) % n] += (v + rng.randf_range(-0.06, 0.06) * exp(-t * 60.0)) * float(hit[2])
	var w := EatingSfx._wav(s, 0.7)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	return w
