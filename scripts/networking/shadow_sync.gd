class_name ShadowSync
extends Node
## Shadow creatures (S4-15). The HOST decides everything: where a gloomwisp appears (ShadowRules),
## how it drifts toward the nearest player, every nudge and every half heart it takes (HealthSync),
## and when it is driven off. Other peers only draw what the host sends (ShadowView).
##
## Gloomwisps ignore pets entirely (they only ever look at player bodies) and dazed players. They fade
## back into the dark when a player swings at them, when the Dawn Lens shines near them, when they
## drift into a light's reach, at dawn, after `lifetime`, or when the world is Peaceful.
##
##   C -> H   req_drive_off(id, forward)   a swing at gloomwisp `id`, looking along `forward`
##   H -> all shadows_now(list)            ~10 a second: [[id, position, alpha, fading, kind (ShadowRules.KINDS)], ...]
##   H -> C   shadow_nudge(impulse)        a gloomwisp reached you: you are nudged back
##
## Debug: /shadow (host, debug builds) brings one out of the dark ahead of you; /shadows counts them.

## On this peer: the gloomwisps to draw changed (shown).
signal shown_changed
## HOST. A swing by the player at `peer` has driven off a gloomwisp.
signal driven_off(peer: int)
## On this peer: this player was nudged back by a gloomwisp.
signal nudged(impulse: Vector3)

## How often (seconds) the host sends where they are.
const SEND_SECONDS := 0.1
## Most gloomwisps at once in the whole world.
const MAX_TOTAL := 12
## In the catacombs one appears at least this far from a player.
const HALLS_NEAR := 10.0

## One gloomwisp (host).
class Wisp:
	var id := 0
	var pos := Vector3.ZERO
	var age := 0.0
	## Seconds of fading left, or -1 while it is not fading.
	var fading := -1.0
	var hurt_wait := 0.0
	## S13-5: what it is (ShadowRules.KINDS); and for a flit how much longer it keeps away.
	var kind := ""
	var off := 0.0
	## S5-36: the catacombs it haunts (their id), or "": it came out on the land. And the height it keeps there.
	var halls := ""
	var level := 0.0

var rules: ShadowRules
var mist: DarkMist
var health: HealthSync
var is_host := true
## The light blocks and their ranges (BlockLights), or null.
var lights: LightChooser
var ranges: Dictionary = {}
var world_seed := 0

## HOST. The gloomwisps: id -> Wisp.
var wisps: Dictionary = {}
## On every peer: what to draw: id -> {pos: Vector3, alpha: float, fading: bool}.
var shown: Dictionary = {}

## Callable() -> float: the shared hour.
var hour: Callable
## HOST. Callable() -> Dictionary {peer: Node3D}: the players' bodies (never pets).
var bodies: Callable
## HOST. Callable(peer) -> Node3D.
var player_for: Callable
## Callable(x: int, z: int) -> float: ground height (TerrainGenerator by default).
var ground: Callable
## Optional Callable(peer, method: StringName, args: Array) used instead of RPCs (tests).
var transport: Callable
## Optional Callable(Vector3) that pushes the local player (on the host its own player).
var push_local: Callable
var local_peer := 1
var rng := RandomNumberGenerator.new()

var _next_id := 1
var _spawn_wait: Dictionary = {}  # peer -> seconds to the next try
var _since_send := 0.0
var _last_swing: Dictionary = {}  # peer -> msec


func setup(p_seed: int, p_rules: ShadowRules, p_mist: DarkMist, p_health: HealthSync, host_mode: int = -1) -> void:
	world_seed = p_seed
	rules = p_rules
	mist = p_mist
	health = p_health
	if host_mode >= 0:
		is_host = host_mode == 1
	elif is_inside_tree():
		is_host = not multiplayer.has_multiplayer_peer() or multiplayer.is_server()
	rng.randomize()


func _ready() -> void:
	if multiplayer.has_multiplayer_peer():
		local_peer = multiplayer.get_unique_id()


func _process(delta: float) -> void:
	if not is_host or rules == null:  # (null: not set up yet)
		return
	tick(delta)
	_since_send += delta
	if _since_send >= SEND_SECONDS:
		_since_send = 0.0
		broadcast()


# --- Host ---------------------------------------------------------------------------------------

func _hour() -> float:
	return float(hour.call()) if hour.is_valid() else 12.0


func _ground(x: float, z: float) -> float:
	if ground.is_valid():
		return float(ground.call(floori(x), floori(z)))
	return float(TerrainGenerator.height_at(world_seed, floori(x), floori(z)))


func _beds() -> Array:
	return health.beds.values() if health != null else []


func _peaceful() -> bool:
	return health != null and health.peaceful


func _dazed(peer: int) -> bool:
	return health != null and (health.daze_left.has(peer) or health.is_resting(peer))


## HOST. Brings a gloomwisp out of the dark at `pos`. Returns its id.
func spawn(pos: Vector3, kind := "") -> int:
	var w := Wisp.new()
	w.kind = kind
	w.id = _next_id
	_next_id += 1
	w.pos = pos
	wisps[w.id] = w
	return w.id


## HOST. Whether anybody of `all` (peer -> body) looks towards `at`.
func _seen(all: Dictionary, at: Vector3) -> bool:
	all = all.duplicate()
	for peer: int in all.keys():
		if is_instance_valid(all[peer]) and DeepWays.gloom(world_seed, (all[peer] as Node3D).global_position) > 0.5:
			all.erase(peer)  # S28-1: they are of the night above
	for peer: int in all:
		var b: Node3D = all[peer]
		if b != null and is_instance_valid(b) and ShadowRules.looked_at(b.global_position, -b.global_basis.z, at):
			return true
	return false


## HOST. Starts gloomwisp `id` fading back into the dark. Returns false if it was already going.
func drive_off(id: int) -> bool:
	var w: Wisp = wisps.get(id)
	if w == null or w.fading >= 0.0:
		return false
	w.fading = rules.num("fade_seconds")
	return true


## HOST. A swing by `sender` along `forward`: drives off gloomwisp `id` if the swing reaches it.
func handle_drive_off(sender: int, id: Variant, forward: Variant, now_msec: int = -1) -> bool:
	if not (id is int) or not (forward is Vector3) or not (forward as Vector3).is_finite() or (forward as Vector3).length() < 0.01:
		return false
	var now := Time.get_ticks_msec() if now_msec < 0 else now_msec
	if now - int(_last_swing.get(sender, -100000)) < 250:
		return false
	_last_swing[sender] = now
	var body: Node3D = player_for.call(sender) if player_for.is_valid() else null
	var w: Wisp = wisps.get(id)
	if body == null or w == null or w.fading >= 0.0:
		return false
	if not rules.swing_reaches(body.global_position + Vector3(0, 1.6, 0), forward, w.pos):
		return false
	if not drive_off(id):
		return false
	driven_off.emit(sender)
	return true


## HOST. S22-2: an arrow of light on its way from `from` to `to`: drives off the first gloomwisp it meets.
func arrow_strikes(from: Vector3, to: Vector3, by: int) -> bool:
	for w: Wisp in wisps.values():
		if w.fading < 0.0 and Geometry3D.get_closest_point_to_segment(w.pos, from, to).distance_to(w.pos) < 1.2 and drive_off(w.id):
			driven_off.emit(by)
			return true
	return false


## HOST. The Dawn Lens shone from `eye`: every gloomwisp within lens_reach fades.
func lens_shone(eye: Vector3) -> int:
	var n := 0
	for w: Wisp in wisps.values():
		if w.pos.distance_to(eye) <= rules.num("lens_reach") and drive_off(w.id):
			n += 1
	return n


## HOST. Where a new gloomwisp may come out of the dark near a player at `at`, or Vector3.INF.
func spawn_point_near(at: Vector3) -> Vector3:
	var h := _hour()
	if Bellhaven.near(world_seed, at) or Hoarfell.near(world_seed, at) or Sandhallow.near(world_seed, at) or not rules.in_the_dark(at, lights, ranges):
		return Vector3.INF  # a player in the light is safe
	for attempt in 6:
		var a := rng.randf() * TAU
		var r := rng.randf_range(rules.num("spawn_near"), rules.num("spawn_far"))
		var x := at.x + cos(a) * r
		var z := at.z + sin(a) * r
		var p := Vector3(x, _ground(x, z) + 1.3, z)
		if rules.may_appear(p, h, lights, ranges, _beds()):
			return p
	return Vector3.INF


## HOST. S5-36: a dark spot in the halls `p` (Catacombs) for a new gloomwisp near a player at `at`, or Vector3.INF.
func spawn_point_in(p: Dictionary, at: Vector3) -> Vector3:
	var open: Array[Vector3i] = p.open
	if open.is_empty() or not rules.in_the_dark(at, lights, ranges):
		return Vector3.INF
	for attempt in 12:
		var spot := Vector3(open[rng.randi() % open.size()]) + Vector3(0.5, 1.3, 0.5)
		var d := spot.distance_to(at)
		if d >= HALLS_NEAR and d <= rules.num("spawn_far") and rules.in_the_dark(spot, lights, ranges):
			return spot
	return Vector3.INF


## HOST. Advances everything by `delta` seconds.
func tick(delta: float) -> void:
	if health != null:
		rules.over = Difficulty.wisps(health.level)
	var h := _hour()
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	var night := DarkMist.night_amount(h)
	var under := {}  # peer -> the halls they are down in, or {}
	for peer: int in all:
		var body: Node3D = all[peer]
		under[peer] = Catacombs.at(world_seed, body.global_position) if body != null and is_instance_valid(body) else {}
		if (under[peer] as Dictionary).is_empty() and body != null and is_instance_valid(body):
			under[peer] = Caves.at(world_seed, body.global_position)  # S8-2
	# Fading, and reasons to fade.
	for w: Wisp in wisps.values():
		w.age += delta
		if w.fading >= 0.0:
			w.fading -= delta
			if w.fading <= 0.0:
				wisps.erase(w.id)
			continue
		if _peaceful() or (night < 0.5 and w.halls == "") or w.age > rules.num("lifetime") \
				or DarkMist.light_clear(w.pos, lights, ranges, 0.01) <= 0.0:  # inside a light's reach
			drive_off(w.id)
	# Drift toward the nearest player (never a pet, never someone dazed), and nudge them.
	for w: Wisp in wisps.values():
		if w.fading >= 0.0:
			continue
		w.hurt_wait = maxf(w.hurt_wait - delta, 0.0)
		var best: Node3D = null
		var best_peer := 0
		var best_d := rules.num("follow_reach")
		for peer: int in all:
			var b: Node3D = all[peer]
			if b == null or not is_instance_valid(b) or _dazed(peer) or str(under[peer].get("id", "")) != w.halls:
				continue
			var dd := b.global_position.distance_to(w.pos)
			if dd < best_d:
				best_d = dd
				best = b
				best_peer = peer
		var target_y := _ground(w.pos.x, w.pos.z) + 1.3 if w.halls == "" else w.level
		if best != null:
			var chest := best.global_position + Vector3(0, 1.1, 0)
			w.off = maxf(w.off - delta, 0.0)
			if w.kind == ShadowRules.STILLSHADE and _seen(all, w.pos):
				pass  # (as long as somebody looks at it, it is only a shape in the dark)
			elif w.off > 0.0:
				w.pos += Vector3(w.pos.x - chest.x, 0, w.pos.z - chest.z).normalized() * rules.num_of(w.kind, "speed") * delta
			elif chest.distance_to(w.pos) <= rules.num_of(w.kind, "reach"):
				if w.hurt_wait <= 0.0:
					w.hurt_wait = rules.num_of(w.kind, "hurt_cooldown")
					if w.kind == ShadowRules.FLIT:
						w.off = ShadowRules.FLITS_OFF
					_nudge(best_peer, rules.nudge(w.pos, best.global_position) * rules.num_of(w.kind, "push") / maxf(rules.num("push"), 0.01))
					if health != null:
						health.hurt(best_peer, int(rules.num("hurt_points")), "shadow")
			else:
				var step := Vector3(chest.x - w.pos.x, 0, chest.z - w.pos.z)
				w.pos += step.normalized() * minf(rules.num_of(w.kind, "speed") * delta, step.length())
				if w.kind == ShadowRules.FLIT:
					w.pos += step.normalized().cross(Vector3.UP) * sin(w.age * 5.0 + w.id * 2.1) * ShadowRules.DARTS * delta
				target_y = maxf(target_y, chest.y - 0.2)
		w.pos.y = move_toward(w.pos.y, target_y, delta * 3.0)
	# New ones near players in the dark.
	if _peaceful():
		_spawn_wait.clear()
		return
	for peer: int in all:
		var b: Node3D = all[peer]
		var halls: Dictionary = under[peer]
		if halls.is_empty() and night < ShadowRules.DEEP_NIGHT:
			_spawn_wait.erase(peer)
			continue
		if b == null or not is_instance_valid(b) or _dazed(peer):
			continue
		var wait := float(_spawn_wait.get(peer, rules.num("spawn_every"))) - delta
		if wait > 0.0:
			_spawn_wait[peer] = wait
			continue
		_spawn_wait[peer] = rules.num("spawn_every")
		if near_count(b.global_position) >= (int(rules.num("per_player")) if halls.is_empty() else 1) or wisps.size() >= MAX_TOTAL:
			continue
		var near_mist := mist != null and mist.density(b.global_position, h, lights, ranges) > 0.15
		if rng.randf() >= rules.num("chance_near_mist" if near_mist else "chance"):
			continue
		var p := spawn_point_near(b.global_position) if halls.is_empty() else spawn_point_in(halls, b.global_position)
		if p != Vector3.INF:
			var kind := ""
			if halls.is_empty():
				var still := wisps.values().any(func(o: Wisp) -> bool: return o.kind == ShadowRules.STILLSHADE and o.pos.distance_to(b.global_position) < rules.num("follow_reach"))
				kind = rules.pick(rng.randf(), near_count(b.global_position), still)
			for i in maxi(int(rules.num_of(kind, "count")), 1):
				var w: Wisp = wisps[spawn(p + Vector3(i * 1.3, 0, i % 2 * 1.3), kind)]
				w.halls = str(halls.get("id", ""))
				w.level = p.y


## HOST. Gloomwisps (not fading) within `reach` of `at` (0: follow_reach).
func near_count(at: Vector3, reach := 0.0) -> int:
	if reach <= 0.0:
		reach = rules.num("follow_reach")
	var n := 0
	for w: Wisp in wisps.values():
		if w.fading < 0.0 and w.pos.distance_to(at) < reach:
			n += 1
	return n


func _nudge(peer: int, impulse: Vector3) -> void:
	if peer == local_peer and not transport.is_valid():
		receive_nudge(impulse)
	else:
		_send(peer, &"shadow_nudge", [impulse])


## HOST. What every peer should draw, and sends it.
func broadcast() -> void:
	var list: Array = []
	var fade := maxf(rules.num("fade_seconds"), 0.01)
	for w: Wisp in wisps.values():
		var a := minf(w.age, 1.0)
		if w.fading >= 0.0:
			a = minf(a, w.fading / fade)
		list.append([w.id, w.pos, a, w.fading >= 0.0, ShadowRules.KINDS.find(w.kind)])
	receive_shown(list)
	if not transport.is_valid() and multiplayer.has_multiplayer_peer():
		for peer in multiplayer.get_peers():
			_send(peer, &"shadows_now", [list])
	elif transport.is_valid():
		_send(0, &"shadows_now", [list])


# --- Every peer ---------------------------------------------------------------------------------

## This peer's player swings at gloomwisp `id` looking along `forward`.
func request_drive_off(id: int, forward: Vector3) -> void:
	if is_host:
		handle_drive_off(local_peer, id, forward)
	else:
		_send(1, &"req_drive_off", [id, forward])


## The nearest gloomwisp a swing from `eye` along `forward` would reach (from what is shown), or -1.
func swing_target(eye: Vector3, forward: Vector3) -> int:
	var best := -1
	var best_d := INF
	for id: int in shown:
		var s: Dictionary = shown[id]
		if s.fading:
			continue
		var p: Vector3 = s.pos
		if rules.swing_reaches(eye, forward, p) and p.distance_to(eye) < best_d:
			best_d = p.distance_to(eye)
			best = id
	return best


func receive_shown(list: Variant) -> void:
	if not list is Array:
		return
	var out := {}
	for e: Variant in list:
		if e is Array and e.size() == 5 and e[0] is int and e[1] is Vector3 and (e[1] as Vector3).is_finite() \
				and (e[2] is float or e[2] is int) and e[3] is bool and e[4] is int and e[4] >= 0 and e[4] < ShadowRules.KINDS.size():
			out[e[0]] = {"pos": e[1], "alpha": clampf(float(e[2]), 0.0, 1.0), "fading": e[3], "kind": ShadowRules.KINDS[e[4]]}
	shown = out
	shown_changed.emit()


func receive_nudge(impulse: Vector3) -> void:
	if not impulse.is_finite() or impulse.length() > 20.0:
		return
	if push_local.is_valid():
		push_local.call(impulse)
	nudged.emit(impulse)


# --- RPCs ---------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func req_drive_off(id: Variant, forward: Variant) -> void:
	if is_host:
		handle_drive_off(multiplayer.get_remote_sender_id(), id, forward)


@rpc("authority", "call_remote", "unreliable_ordered")
func shadows_now(list: Variant) -> void:
	receive_shown(list)


@rpc("authority", "call_remote", "reliable")
func shadow_nudge(impulse: Vector3) -> void:
	receive_nudge(impulse)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
