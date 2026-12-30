class_name PetBrain
extends RefCounted
## HOST ONLY. What the cat wants to do each moment, on top of PetStateMachine (health and the
## states that always lead back to FOLLOWING). Pure logic: the pet's body (PetBody) does the moving.
##
##   FOLLOWING   walks after its person (see decide's `leader`), running when far behind. Told to
##               stay, it sits and stays put, and is never counted as lost. If it cannot get anywhere
##               (stuck behind a wall), it hops to just behind its person. More than LOST_DISTANCE
##               from every player for LOST_AFTER seconds, it wanders off: LOST.
##   INJURED     (a long fall) lies down where it is. Comforting it (interact) heals it.
##   LOST        is away: not in the world. After PetStateMachine.spirit_return_seconds it comes home
##               as a spirit light and rests (RECOVERING), then follows again. Never permanent.
##   RECOVERING  rests where it is until healed, then follows.
##
## decide() returns {pose, target, speed, teleport, hidden}: see its comment.

const FOLLOW_DISTANCE := 3.5
const RUN_DISTANCE := 8.0
## A little faster than a walking player (5) and a sprinting one (8), so it keeps up on open ground.
const WALK_SPEED := 5.5
const RUN_SPEED := 9.0
const LOST_DISTANCE := 40.0
const LOST_AFTER := 6.0
## Seconds of trying to walk while hardly moving (STUCK_MOVE blocks) before it hops to its person.
const STUCK_AFTER := 4.0
const STUCK_MOVE := 1.0
## Falls longer than this hurt; each further block costs FALL_DAMAGE_PER_BLOCK.
const SAFE_FALL := 5.0
const FALL_DAMAGE_PER_BLOCK := 2.5
## Health one comfort gives.
const COMFORT_HEAL := 4.0
## A lost cat comes home after this long (the state machine's spirit return).
const SPIRIT_RETURN_SECONDS := 90.0
## Wild creatures: how far they roam from home, how close a player may come before they back away, and
## how near a player must be for them to stay out wandering (else they go home).
const WILD_ROAM := 7.0
const WILD_SHY_DISTANCE := 3.0
const WILD_CALM_DISTANCE := 32.0
## Fetch: how near the stick it must get, how near the thrower to drop it, and when it gives up.
## Going ahead: how far in front of a walking player, and how often (seconds) it comes back to check,
## for how long.
const AHEAD_DISTANCE := 3.5
const CHECK_BACK_EVERY := 9.0
const CHECK_BACK_FOR := 2.5
const FETCH_REACH := 0.8
const FETCH_DROP := 2.0
const FETCH_GIVE_UP := 15.0
## S5-8: from the water, if it cannot get back to the thrower in this long (a steep bank) it finds another way
## round: it turns up beside them.
const FETCH_WAY_ROUND := 5.0
## Beds: within this many blocks it hops the last bit in; walking longer than BED_WALK_FOR it hops anyway.
const BED_HOP := 1.3
const BED_WALK_FOR := 8.0
## S4-6: in water a pet swims for the shore (`shore`, nearest its person). In water this long in all
## (time out of it counts back down slowly, so it cannot paddle back and forth for ever), it hops out:
## to its person like any stuck pet, or home if nobody is about.
const WATER_HOP_AFTER := 8.0

## With other pets about (`company`), each keeps its own side of its person and does its own thing while
## they stand still: HABITS. It starts one when within FOLLOW_DISTANCE and drops it to follow again when
## they are SETTLE_LEAVE away. Pets closer than ELBOW_ROOM step apart.
const HABITS := ["close", "sniff", "watch", "trot"]
## What each temperament likes best (it does this about half the time, if no other pet is doing it).
const FAVOURITE := {"calm": "close", "curious": "sniff", "shy": "watch", "playful": "trot"}
const SETTLE_LEAVE := 5.5
const ELBOW_ROOM := 0.9
const STEP_APART_FOR := 2.0
const TRY_AGAIN_AFTER := 5.0  # (then it tries once more: somebody may have moved)
## S15-7: nor does it stand in the people of a village: this much room it leaves them.
const PEOPLE_ROOM := 0.8
const SPOT_WALK_FOR := 5.0

## Emitted when something a player should hear about happens: "injured", "lost", "spirit_return",
## "recovering" (healed enough to get up), "recovered" (following again).
signal event(kind: String)

var machine: PetStateMachine
## Where the cat rests after coming back: its bed, or the spawn meadow.
var home := Vector3.ZERO
## Told to stay.
var sitting := false
## S3-14: where it lies in the cat bed it has chosen (PetSync picks it and lets it go), or null.
var bed_spot: Variant = null
## S23-1: the middle of where it lives while it is not taken along (Vector3), or null: it follows nobody, and is never lost.
var yard: Variant = null
## S6-5: somewhere it goes for a moment of its own accord (a bowl of food; PetCareSync), or null.
var errand: Variant = null
const ERRAND_FOR := 12.0
var _errand_for := 0.0
## "beside" (keeps near the player it follows) or "ahead" (trots on ahead of them and checks back
## now and then: a dog). PetSpecies.follow_style.
var follow_style := "beside"
## Wild: somewhere it would rather wander near than its home (a lantern at night), or null.
var lure: Variant = null
## Wild (S3-6): where a wild creature lives, or null for a pet. A wild creature wanders near this
## spot, keeps WILD_SHY_DISTANCE from players, walks back when nobody is near, and is never lost.
var wild_home: Variant = null
## Walking and running speeds (its species'; a cat's by default).
var walk_speed := WALK_SPEED
var run_speed := RUN_SPEED
## S4-6, set by PetSync before each decide(): whether the body is in water, a dry spot to swim to
## (Vector3) or null, and a Callable(pos: Vector3) -> bool telling where water is (wild creatures do
## not wander into it).
var in_water := false
var shore: Variant = null
var water_at: Callable
## S5-8: a swimmer (PetSpecies.swims) follows its person through water; it still hops out in the end.
var swims := false
const SWIMMER_HOP_AFTER := 30.0
var _water_for := 0.0
## Set by PetSync before each decide(): the other pets near by, as {pos: Vector3, habit: String ("" if
## it follows someone else)}; which way from its person its own place is (radians); its temperament; and
## a Callable(pos: Vector3) -> bool telling whether it can stand there (no wall, water or long drop).
var company: Array = []
## S15-7: where people who live here stand near by (Vector3).
var people: Array = []
var side := 0.0
var temperament := "curious"
var stands_at: Callable
## What it is doing by its person now (HABITS), or "" while it follows.
var habit := ""
var _habit_left := 0.0
var _spot: Variant = null
var _spot_for := 0.0
var _pause := 0.0
var _apart_for := 0.0

var _far_for := 0.0
var _stuck_for := 0.0
var _stuck_from := Vector3.INF
var _returning := false
var _wander_to: Variant = null
var _leader_last: Variant = null
var _lead_dir := Vector3.ZERO
var _check_in := 0.0
var _wander_wait := 0.0
var _sits := false
var _romps := false
var _wander_for := 0.0  # seconds spent on the current wander target (gives up if it cannot get there)
var _rng := RandomNumberGenerator.new()
var _fetch_to: Variant = null  # where the stick landed (wild fetch), or null
var _fetch_wet := false  # it landed in water: only there can it be picked up
var _fetch_back := false  # got the stick, bringing it back
var _fetch_for := 0.0
var _back_for := 0.0
var _bed_walk_for := 0.0


func _init(p_machine: PetStateMachine = null) -> void:
	machine = p_machine if p_machine != null else PetStateMachine.new()
	machine.spirit_return_seconds = SPIRIT_RETURN_SECONDS
	machine.state_changed.connect(_on_state_changed)
	# A lost cat comes home; an injured one just gets up where it lay ("recovering" says so).
	machine.spirit_returned.connect(func(from_lost: bool) -> void:
		if from_lost:
			_returning = true
			event.emit("spirit_return"))


## One step of `dt` seconds. `pos`: where the cat is. `players`: every player's position. `leader`:
## the position of the player it follows (the host, or whoever last asked it to stay or come), or
## null to follow the nearest player. It is only lost when every player is far away.
## Returns:
##   pose      "walk", "idle", "sit", "lie" (injured or resting), or "away" (lost: not shown)
##   target    where to walk (Vector3), or null to stand still
##   speed     walking speed (blocks per second)
##   teleport  a position to appear at now (coming home, or catching up), or null
##   place     (beds only) a position to hop to now, without the spirit glow; absent otherwise
func decide(pos: Vector3, players: Array, dt: float, leader: Variant = null) -> Dictionary:
	machine.tick(dt)
	var out := {"pose": "idle", "target": null, "speed": 0.0, "teleport": null}
	if _returning:
		_returning = false
		out.teleport = home
	if in_water and machine.state != PetStateMachine.State.LOST:
		_water_for += dt
		if _water_for >= (SWIMMER_HOP_AFTER if swims else WATER_HOP_AFTER):
			_water_for = 0.0
			_reset_follow()
			out.teleport = _dry_spot(pos, players, leader)
			out.pose = "lie" if machine.state != PetStateMachine.State.FOLLOWING else "idle"
			return out
		if machine.state == PetStateMachine.State.FOLLOWING and _fetch_to == null and not (swims and wild_home == null and yard == null and not sitting):
			var goal: Variant = shore if shore is Vector3 else yard if yard is Vector3 else (leader if leader is Vector3 else _nearest(pos, players))
			if goal is Vector3:
				out.pose = "walk"
				out.target = goal
				out.speed = walk_speed
				return out
	else:
		_water_for = maxf(_water_for - dt * 0.25, 0.0)
	match machine.state:
		PetStateMachine.State.LOST:
			out.pose = "away"
			return out
		PetStateMachine.State.INJURED, PetStateMachine.State.RECOVERING:
			out.pose = "lie"
			_reset_follow()
			return out
	if _fetch_to is Vector3 and wild_home == null:  # S6-5: a game with its people
		return _decide_fetch(pos, dt, out, leader)
	if errand is Vector3 and wild_home == null:
		_errand_for += dt
		if _errand_for < ERRAND_FOR:
			_reset_follow()
			if _flat_distance(pos, errand) > 0.6:
				out.merge({"pose": "walk", "target": errand, "speed": walk_speed}, true)
			return out
		errand = null  # (it cannot get there)
	if bed_spot is Vector3:
		return _decide_bed(pos, dt, out)
	_bed_walk_for = 0.0
	if yard is Vector3 and _flat_distance(pos, yard) > PetYard.LEASH:
		_wander_to = null
		out.teleport = yard
		return out
	var apart: Variant = _step_apart(pos, dt)
	if sitting:
		out.pose = "sit"
		_reset_follow()
		habit = ""
		if apart is Vector3:
			out.merge({"pose": "walk", "target": apart, "speed": walk_speed * 0.5}, true)
		return out
	if yard is Vector3:
		_reset_follow()
		habit = ""
		_decide_yard(pos, dt, out, leader)
		if apart is Vector3 and out.target == null:
			out.merge({"pose": "walk", "target": apart, "speed": walk_speed * 0.5}, true)
		return out
	if wild_home is Vector3:
		var order := _decide_wild(pos, players, dt, out, leader)
		if apart is Vector3 and order.target == null and order.teleport == null:
			order.merge({"pose": "walk", "target": apart, "speed": walk_speed * 0.5}, true)
		return order
	var nearest: Variant = _nearest(pos, players)
	if nearest == null:
		if apart is Vector3:
			out.merge({"pose": "walk", "target": apart, "speed": walk_speed * 0.5}, true)
		return out
	var target: Vector3 = leader if leader is Vector3 else nearest
	var person := target
	if follow_style == "ahead":
		target = _ahead_of(target, dt)
	var d := _flat_distance(pos, target)
	if _flat_distance(pos, nearest) > LOST_DISTANCE:
		_far_for += dt
		if _far_for >= LOST_AFTER:
			_reset_follow()
			machine.mark_lost()
			out.pose = "away"
		return out
	_far_for = 0.0
	if not company.is_empty():
		var near := _flat_distance(pos, person)
		if near <= (SETTLE_LEAVE if habit != "" else FOLLOW_DISTANCE) and absf(pos.y - person.y) < 4.0:
			_reset_follow()
			return _decide_habit(pos, person, dt, out, apart)
	habit = ""
	if d <= FOLLOW_DISTANCE:
		_reset_follow()
		if apart is Vector3:
			out.merge({"pose": "walk", "target": apart, "speed": walk_speed * 0.5}, true)
		return out
	if _stuck_from == Vector3.INF or pos.distance_to(_stuck_from) > STUCK_MOVE:
		_stuck_from = pos
		_stuck_for = 0.0
	else:
		_stuck_for += dt
	if _stuck_for >= STUCK_AFTER and d > FOLLOW_DISTANCE + 2.0:
		var back := (pos - target)
		back.y = 0.0
		back = back.normalized() * 1.5 if back.length() > 0.01 else Vector3(0, 0, 1.5)
		out.teleport = target + back + Vector3(0, 0.5, 0)
		_reset_follow()
		return out
	out.pose = "walk"
	out.target = target
	if not company.is_empty():  # each to its own side, and round one another
		out.target = target + _side_way() * 1.6
	if apart is Vector3:
		out.target = apart
	out.speed = run_speed if d > RUN_DISTANCE else walk_speed
	return out


func _side_way() -> Vector3:
	return Vector3(cos(side), 0, sin(side))


## Where to step to get out of another pet's way, or null if there is room (or it has tried long enough:
## in a tight corner they make do).
func _step_apart(pos: Vector3, dt: float) -> Variant:
	var push := Vector3.ZERO
	for c: Dictionary in company:
		push += _push_from(pos, c.pos, ELBOW_ROOM)
	for at: Vector3 in people:
		push += _push_from(pos, at, PEOPLE_ROOM)
	if push.length() < 0.01:
		_apart_for = maxf(_apart_for - dt * 0.5, 0.0)
		return null
	_apart_for += dt
	if _apart_for > STEP_APART_FOR + TRY_AGAIN_AFTER:
		_apart_for = 0.0
	if _apart_for > STEP_APART_FOR:
		return null
	for turn: float in [0.0, 0.8, -0.8, 1.6, -1.6]:
		var to := pos + push.normalized().rotated(Vector3.UP, turn) * 1.2
		if _can_stand(to):
			return to
	return null


func _push_from(pos: Vector3, other: Vector3, room: float) -> Vector3:
	var gap := pos - other
	if absf(gap.y) > 1.2:
		return Vector3.ZERO
	gap.y = 0.0
	if gap.length() >= room:
		return Vector3.ZERO
	return gap.normalized() if gap.length() > 0.05 else _side_way()


func _can_stand(at: Vector3) -> bool:
	return not stands_at.is_valid() or stands_at.call(at)


## By its person, with other pets about: its own habit for a while, then another that nobody else has.
##   close  sits at its own side of them        sniff  noses about, stopping here and there
##   watch  stands a little way off, then sits  trot   goes round them at a trot, with rests
func _decide_habit(pos: Vector3, person: Vector3, dt: float, out: Dictionary, apart: Variant) -> Dictionary:
	_habit_left -= dt
	if habit == "" or _habit_left <= 0.0:
		habit = _pick_habit(habit)
		_habit_left = _rng.randf_range(10.0, 22.0)
		_spot = null
		_pause = _rng.randf_range(0.0, 1.0)
	if apart is Vector3:
		_spot = null
		out.merge({"pose": "walk", "target": apart, "speed": walk_speed * 0.6}, true)
		return out
	var rests := habit == "close" or habit == "watch"
	if rests and _spot is Vector3 and _flat_distance(_spot, person) > FOLLOW_DISTANCE + 0.5:
		_spot = null  # they moved on a little
	if _spot == null:
		_pause -= dt
		if _pause > 0.0:
			return out
		_spot = _pick_spot(pos, person)
		_spot_for = 0.0
	if _spot_for < SPOT_WALK_FOR and _flat_distance(pos, _spot) > 0.5:
		_spot_for += dt
		out.merge({"pose": "walk", "target": _spot, "speed": walk_speed * (0.8 if habit == "trot" else 0.45)}, true)
		return out
	if rests:
		_spot_for += dt
		if habit == "close" or _spot_for > SPOT_WALK_FOR + 4.0:
			out.pose = "sit"
		_spot_for = maxf(_spot_for, SPOT_WALK_FOR)  # (there now: stays)
		return out
	_spot = null
	_pause = _rng.randf_range(1.0, 3.5) if habit == "sniff" or _rng.randf() < 0.2 else 0.0
	return out


func _pick_habit(last: String) -> String:
	var free: Array = HABITS.filter(func(h: String) -> bool:
		return h != last and not company.any(func(c: Dictionary) -> bool: return c.habit == h))
	if free.is_empty():
		free = HABITS.filter(func(h: String) -> bool: return h != last)
	var best: String = FAVOURITE.get(temperament, "close")
	return best if best in free and _rng.randf() < 0.5 else free[_rng.randi() % free.size()]


func _pick_spot(pos: Vector3, person: Vector3) -> Vector3:
	for attempt in 6:
		var a := side + _rng.randf_range(-0.4, 0.4) * attempt
		var r := 1.7
		match habit:
			"watch":
				r = 3.0
			"sniff":
				a = _rng.randf() * TAU
				r = _rng.randf_range(1.8, 4.2)
			"trot":  # the next bit of the way round
				a = atan2(pos.z - person.z, pos.x - person.x) + 0.8 + 0.2 * attempt
				r = 2.6
		var to := person + Vector3(cos(a), 0, sin(a)) * r
		to.y = pos.y
		if _can_stand(to):
			return to
	return pos


## Going to its bed (bed_spot) and curling up there: walks over, then hops in ("curl" pose).
func _decide_bed(pos: Vector3, dt: float, out: Dictionary) -> Dictionary:
	_reset_follow()
	var spot: Vector3 = bed_spot
	var d := _flat_distance(pos, spot)
	if d <= BED_HOP or _bed_walk_for >= BED_WALK_FOR:
		out.pose = "curl"
		if d > 0.15 or absf(pos.y - spot.y) > 0.4:
			out.place = spot
		return out
	_bed_walk_for += dt
	out.pose = "walk"
	out.target = spot
	out.speed = walk_speed
	return out


## A wild creature's step (see wild_home): back away from a player who comes too close, wander
## near home while players are about, and walk home when nobody is. Never lost.
func _decide_wild(pos: Vector3, players: Array, dt: float, out: Dictionary, leader: Variant = null) -> Dictionary:
	var home_at: Vector3 = lure if lure is Vector3 else wild_home
	if _fetch_to is Vector3:
		return _decide_fetch(pos, dt, out, leader)
	var nearest: Variant = _nearest(pos, players)
	var from_home := _flat_distance(pos, home_at)
	if nearest is Vector3 and _flat_distance(pos, nearest) < WILD_SHY_DISTANCE:
		var away := pos - (nearest as Vector3)
		away.y = 0.0
		away = away.normalized() if away.length() > 0.01 else Vector3(1, 0, 0)
		var to := pos + away * 3.0
		if _flat_distance(to, home_at) > WILD_ROAM + 4.0:
			to = pos + (home_at - pos).cross(Vector3.UP).normalized() * 3.0  # sidestep, not further off
		out.pose = "walk"
		out.target = to
		out.speed = walk_speed
		_wander_to = null
		return out
	if nearest == null or _flat_distance(pos, nearest) > WILD_CALM_DISTANCE or from_home > WILD_ROAM + 2.0:
		_wander_to = null
		if from_home > 1.0:
			out.pose = "walk"
			out.target = home_at
			out.speed = walk_speed
		return out
	if _wander_to == null:
		_wander_wait -= dt
		if _wander_wait > 0.0:
			return out  # resting a moment
		_wander_for = 0.0
		var a := _rng.randf() * TAU
		_wander_to = home_at + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(1.0, WILD_ROAM)
		if water_at.is_valid() and water_at.call(_wander_to):
			_wander_to = null  # not into the water: rest and pick again
			_wander_wait = _rng.randf_range(1.0, 3.0)
			return out
	_wander_for += dt
	if _flat_distance(pos, _wander_to) < 0.6 or _wander_for > 10.0:
		_wander_to = null
		_wander_wait = _rng.randf_range(2.0, 6.0)
		return out
	out.pose = "walk"
	out.target = _wander_to
	out.speed = walk_speed * 0.5
	return out


## A day at home (`yard`): it potters about, romps after another, looks in on its person (`leader`) if they are there, and
## rests a good while in between.
func _decide_yard(pos: Vector3, dt: float, out: Dictionary, leader: Variant) -> void:
	if _wander_to == null:
		_wander_wait -= dt
		if _wander_wait > 0.0:
			out.pose = "sit" if _sits else "idle"
			return
		_wander_for = 0.0
		_romps = false
		var to := (yard as Vector3) + Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * _rng.randf_range(1.5, PetYard.ROAM)
		var what := _rng.randf()
		if leader is Vector3 and what < 0.3 and _flat_distance(leader, yard) < PetYard.ROAM + 4.0:
			to = (leader as Vector3) + Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * 1.8
		elif what > 0.75 and not company.is_empty():
			var other: Vector3 = company[_rng.randi() % company.size()].pos
			if _flat_distance(other, yard) < PetYard.ROAM + 2.0:
				to = other + Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * 1.4
				_romps = true
		to.y = pos.y
		if water_at.is_valid() and water_at.call(to) or not _can_stand(to):
			_wander_wait = _rng.randf_range(0.5, 1.5)
			return
		_wander_to = to
	_wander_for += dt
	if _flat_distance(pos, _wander_to) < 0.6 or _wander_for > 7.0:
		_wander_to = null
		_wander_wait = _rng.randf_range(4.0, 16.0)
		_sits = _rng.randf() < 0.5
		return
	out.merge({"pose": "walk", "target": _wander_to, "speed": run_speed * 0.7 if _romps else walk_speed * 0.5}, true)


## Where a pet that has been in water too long hops to: just behind its person (decide's `leader`, or
## the nearest player), or a wild creature's home, or its own home if nobody is about. All dry.
func _dry_spot(pos: Vector3, players: Array, leader: Variant) -> Vector3:
	if wild_home is Vector3:
		return (wild_home as Vector3) + Vector3(0, 0.5, 0)
	if yard is Vector3:
		return (yard as Vector3) + Vector3(0, 0.5, 0)
	var target: Variant = leader if leader is Vector3 else _nearest(pos, players)
	if target == null:
		return home + Vector3(0, 0.5, 0)
	var back := pos - (target as Vector3)
	back.y = 0.0
	back = back.normalized() * 1.5 if back.length() > 0.01 else Vector3(0, 0, 1.5)
	var spot := (target as Vector3) + back + Vector3(0, 0.5, 0)
	if water_at.is_valid() and water_at.call(spot):
		return home + Vector3(0, 0.5, 0)  # its person is in the water too: home is always dry
	return spot


## Where an "ahead" pet heads when following a player at `leader`: a little in front of them while
## they walk, except for a moment every CHECK_BACK_EVERY seconds when it comes back to them.
func _ahead_of(leader: Vector3, dt: float) -> Vector3:
	if _leader_last is Vector3 and dt > 0.0:
		var v := (leader - (_leader_last as Vector3)) / dt
		v.y = 0.0
		_lead_dir = _lead_dir.lerp(v, clampf(dt * 3.0, 0.0, 1.0))
	_leader_last = leader
	_check_in += dt
	if _check_in >= CHECK_BACK_EVERY:
		if _check_in >= CHECK_BACK_EVERY + CHECK_BACK_FOR:
			_check_in = 0.0
		return leader  # checking back on you
	if _lead_dir.length() < 1.5:
		return leader
	return leader + _lead_dir.normalized() * AHEAD_DISTANCE


## Wild fetch: the stick landed at `at`. It runs there, then back to the thrower (decide()'s `leader`),
## and emits "fetched" on dropping it, or "fetch_gave_up" after FETCH_GIVE_UP seconds.
func start_fetch(at: Vector3, wet := false) -> void:
	_fetch_to = at
	_fetch_wet = wet
	_back_for = 0.0
	_fetch_back = false
	_fetch_for = 0.0


## Where the stick or ball it is after landed (zero if none).
func fetch_target() -> Vector3:
	return _fetch_to if _fetch_to is Vector3 else Vector3.ZERO


func start_errand(at: Vector3) -> void:
	errand = at
	_errand_for = 0.0


func stop_fetch() -> void:
	_fetch_to = null
	_fetch_back = false


func is_fetching() -> bool:
	return _fetch_to is Vector3


func _decide_fetch(pos: Vector3, dt: float, out: Dictionary, leader: Variant) -> Dictionary:
	_fetch_for += dt
	if _fetch_for > FETCH_GIVE_UP or (_fetch_back and not leader is Vector3):
		stop_fetch()
		event.emit("fetch_gave_up")
		return out
	if not _fetch_back and _flat_distance(pos, _fetch_to) <= FETCH_REACH and (in_water or not _fetch_wet):
		_fetch_back = true
	var to: Vector3 = leader if _fetch_back else _fetch_to
	if _fetch_back and _flat_distance(pos, to) <= FETCH_DROP:
		stop_fetch()
		event.emit("fetched")
		return out
	if _fetch_back:
		_back_for += dt
		if _fetch_wet and _back_for >= FETCH_WAY_ROUND:
			_back_for = 0.0
			var side_on := (pos - to) * Vector3(1, 0, 1)
			out.place = to + side_on.normalized() * minf(side_on.length(), 0.9) + Vector3(0, 0.3, 0)
			return out
	out.pose = "walk"
	out.target = to
	out.speed = run_speed
	return out


## The cat landed after falling `height` blocks.
func on_landed(height: float) -> void:
	if height > SAFE_FALL:
		machine.apply_damage((height - SAFE_FALL) * FALL_DAMAGE_PER_BLOCK)


## A player pressed E on the cat. Returns what happened: "stay", "follow", "comfort", or "" (nothing:
## it is away).
func interact() -> String:
	match machine.state:
		PetStateMachine.State.INJURED, PetStateMachine.State.RECOVERING:
			machine.heal(COMFORT_HEAL)
			return "comfort"
		PetStateMachine.State.FOLLOWING:
			sitting = not sitting
			return "stay" if sitting else "follow"
	return ""


## The cat's state as a lower-case name ("following", "injured", "lost", "recovering"; "home": well, and living at home).
func state_name() -> String:
	if yard is Vector3 and machine.state == PetStateMachine.State.FOLLOWING:
		return "home"
	return PetStateMachine.state_name(machine.state)


func _on_state_changed(old_state: int, new_state: int) -> void:
	match new_state:
		PetStateMachine.State.INJURED:
			sitting = false
			event.emit("injured")
		PetStateMachine.State.LOST:
			sitting = false
			event.emit("lost")
		PetStateMachine.State.RECOVERING:
			if old_state == PetStateMachine.State.INJURED:
				event.emit("recovering")
		PetStateMachine.State.FOLLOWING:
			event.emit("recovered")


func _reset_follow() -> void:
	_far_for = 0.0
	_stuck_for = 0.0
	_stuck_from = Vector3.INF


static func _nearest(pos: Vector3, players: Array) -> Variant:
	var best: Variant = null
	var best_d := INF
	for p: Vector3 in players:
		var d := _flat_distance(pos, p)
		if d < best_d:
			best_d = d
			best = p
	return best


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
