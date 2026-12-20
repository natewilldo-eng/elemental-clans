class_name BreakTime
extends RefCounted
## Break time (S3-15): an optional limit on play, set by a parent and protected by a parent PIN.
## Off by default. Everything lives in user://parent.cfg on this computer only; nothing is sent
## anywhere. The PIN is kept only as a salted SHA-256 hash.
##
## While on, play time adds up (tick) across sessions. At the limit a break starts: for
## break_minutes the game shows the break screen, unless a parent ends it early with the PIN. If the
## parent set a task ("tidy your room"), play then waits until a parent approves it with the PIN;
## each approval earns one special cosmetic (rewards_waiting, handed out in the world by RewardSync).
##
##   phase(now)          "play", "break" or "task"
##   tick(dt, now)       adds play time; returns the phase (and starts a break at the limit)
##   end_break(pin)      a parent ends the break early
##   approve_task(pin)   a parent approves the task: play goes on, one reward waits
##   check_pin(pin)      with a short lockout after too many wrong tries

const MIN_PIN_LENGTH := 4
const MAX_PIN_LENGTH := 8
const LIMIT_CHOICES := [15, 30, 45, 60, 90, 120, 180]
const BREAK_CHOICES := [5, 10, 15, 20, 30, 45, 60]
const MAX_TASK_LENGTH := 80
## After this many wrong PINs in a row, no PIN is accepted for LOCKOUT_SECONDS.
const MAX_WRONG := 5
const LOCKOUT_SECONDS := 60
const SECTION := "parent"

## Where it is kept; tests point it somewhere else.
static var path := "user://parent.cfg"

var enabled := false
var limit_minutes := 60
var break_minutes := 15
## The real-world task to do after a break ("" for none).
var task := ""
## Play time since the last break, in seconds.
var played := 0.0
## Unix time the current break ends (0: not on a break).
var break_until := 0
## A break has ended and the task waits for a parent's approval.
var task_waiting := false
## Approved tasks whose cosmetic has not reached the player's pack yet.
var rewards_waiting := 0
## How many tasks have been approved, ever.
var tasks_approved := 0

var _salt := ""
var _pin_hash := ""
var _wrong := 0
var _locked_until := 0


## True once a parent PIN has been chosen.
func has_pin() -> bool:
	return _pin_hash != ""


## Chooses a new PIN: `pin` must be MIN_PIN_LENGTH..MAX_PIN_LENGTH digits. Returns "" or an error
## ("pin_digits"). Changing an existing PIN needs the old one (`old`).
func set_pin(pin: String, old: String = "", now: int = -1) -> String:
	if has_pin() and not check_pin(old, now):
		return "wrong_pin"
	if not is_valid_pin(pin):
		return "pin_digits"
	_salt = Crypto.new().generate_random_bytes(16).hex_encode()
	_pin_hash = hash_pin(pin, _salt)
	_wrong = 0
	return ""


## True for MIN_PIN_LENGTH..MAX_PIN_LENGTH digits.
static func is_valid_pin(pin: String) -> bool:
	return pin.length() >= MIN_PIN_LENGTH and pin.length() <= MAX_PIN_LENGTH and pin.is_valid_int() and not pin.contains("-") and not pin.contains("+")


static func hash_pin(pin: String, salt: String) -> String:
	return (salt + ":" + pin).sha256_text()


## Whether `pin` is the parent PIN. After MAX_WRONG wrong tries in a row, every try fails for
## LOCKOUT_SECONDS (see locked_for).
func check_pin(pin: String, now: int = -1) -> bool:
	if now < 0:
		now = int(Time.get_unix_time_from_system())
	if not has_pin() or now < _locked_until:
		return false
	if hash_pin(pin, _salt) == _pin_hash:
		_wrong = 0
		return true
	_wrong += 1
	if _wrong >= MAX_WRONG:
		_wrong = 0
		_locked_until = now + LOCKOUT_SECONDS
	return false


## Seconds until a PIN can be tried again (0: now).
func locked_for(now: int = -1) -> int:
	if now < 0:
		now = int(Time.get_unix_time_from_system())
	return maxi(_locked_until - now, 0)


## Sets the limit (needs the PIN). `limit` and `brk` are minutes (snapped to the choices); `p_task`
## is trimmed to MAX_TASK_LENGTH. Returns "" or "wrong_pin".
func configure(pin: String, on: bool, limit: int, brk: int, p_task: String, now: int = -1) -> String:
	if not check_pin(pin, now):
		return "wrong_pin"
	enabled = on
	limit_minutes = _snap(limit, LIMIT_CHOICES)
	break_minutes = _snap(brk, BREAK_CHOICES)
	task = p_task.strip_edges().left(MAX_TASK_LENGTH)
	if not on:
		played = 0.0
		break_until = 0
		task_waiting = false
	return ""


## "play", "break" (until break_until) or "task" (waiting for a parent's approval).
func phase(now: int = -1) -> String:
	if now < 0:
		now = int(Time.get_unix_time_from_system())
	if not enabled:
		return "play"
	if break_until > now:
		return "break"
	if task_waiting:
		return "task"
	return "play"


## Seconds left in the break (0 when not on one).
func break_left(now: int = -1) -> int:
	if now < 0:
		now = int(Time.get_unix_time_from_system())
	return maxi(break_until - now, 0) if enabled else 0


## Adds `dt` seconds of play (only while playing) and returns the phase; at the limit a break starts.
func tick(dt: float, now: int = -1) -> String:
	if now < 0:
		now = int(Time.get_unix_time_from_system())
	var ph := phase(now)
	if ph != "play":
		return ph
	if not enabled:
		return "play"  # off: nothing is counted
	if break_until != 0:
		break_until = 0  # the break is over
	played += dt
	if played >= limit_minutes * 60.0:
		start_break(now)
		return "break"
	return "play"


## Starts a break now (the limit was reached).
func start_break(now: int) -> void:
	played = 0.0
	break_until = now + break_minutes * 60
	task_waiting = task != ""


## A parent ends the break early. Returns true if `pin` was right (the task, if any, still waits).
func end_break(pin: String, now: int = -1) -> bool:
	if not check_pin(pin, now):
		return false
	break_until = 0
	return true


## A parent approves the task. Returns true if `pin` was right and a task was waiting; then one
## reward waits for the player (rewards_waiting). The break must be over (or ended) first.
func approve_task(pin: String, now: int = -1) -> bool:
	if not task_waiting or phase(now) == "break":
		return false
	if not check_pin(pin, now):
		return false
	task_waiting = false
	rewards_waiting += 1
	tasks_approved += 1
	return true


## A reward reached the player's pack.
func reward_given() -> void:
	rewards_waiting = maxi(rewards_waiting - 1, 0)


# --- Saving -------------------------------------------------------------------------------------

func save() -> void:
	var cfg := ConfigFile.new()
	for key in ["enabled", "limit_minutes", "break_minutes", "task", "played", "break_until",
			"task_waiting", "rewards_waiting", "tasks_approved", "_salt", "_pin_hash", "_locked_until"]:
		cfg.set_value(SECTION, key.trim_prefix("_"), get(key))
	cfg.save(path)


## This computer's settings (defaults if there are none or they cannot be read).
static func load_saved() -> BreakTime:
	var b := BreakTime.new()
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return b
	var v := func(key: String, fallback: Variant) -> Variant:
		var x: Variant = cfg.get_value(SECTION, key, fallback)
		return x if typeof(x) == typeof(fallback) else fallback
	b._salt = v.call("salt", "")
	b._pin_hash = v.call("pin_hash", "")
	b.enabled = v.call("enabled", false) and b.has_pin()
	b.limit_minutes = _snap(int(v.call("limit_minutes", 60)), LIMIT_CHOICES)
	b.break_minutes = _snap(int(v.call("break_minutes", 15)), BREAK_CHOICES)
	b.task = str(v.call("task", "")).left(MAX_TASK_LENGTH)
	b.played = maxf(float(v.call("played", 0.0)), 0.0)
	b.break_until = maxi(int(v.call("break_until", 0)), 0)
	b.task_waiting = v.call("task_waiting", false)
	b.rewards_waiting = clampi(int(v.call("rewards_waiting", 0)), 0, 99)
	b.tasks_approved = maxi(int(v.call("tasks_approved", 0)), 0)
	b._locked_until = maxi(int(v.call("locked_until", 0)), 0)
	return b


static func _snap(value: int, choices: Array) -> int:
	var best: int = choices[0]
	for c: int in choices:
		if absi(c - value) < absi(best - value):
			best = c
	return best
