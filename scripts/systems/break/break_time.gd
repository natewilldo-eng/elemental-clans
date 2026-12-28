class_name BreakTime
extends RefCounted
## Break time (S3-15): an optional limit on play, set by a parent and protected by a parent PIN.
## Off by default. Everything lives in user://parent.cfg on this computer only; nothing is sent
## anywhere. The PIN is kept only as a salted SHA-256 hash.
##
## While on, play time adds up (tick) across sessions. At the limit a break starts: for
## break_minutes the game shows the break screen, unless a parent ends it early with the PIN. If the
## parent set tasks ("tidy your room"), play then waits until the first is finished: a parent approves it
## with the PIN, or one of the task's unlock codes is typed in (each works once). That gives the task's
## own play time; when it runs out the next task comes up, and after the last a new round starts with a
## break. Each finished task earns one prize (rewards_waiting, handed out by RewardSync).
##
## S5-18: the host's settings hold for everyone in its game. ParentSync keeps a BreakTime for each guest
## (for_guest): the host's rules, the guest's own progress, saved here under the guest's player ID.
##
##   phase(now)          "play", "break" or "task"
##   tick(dt, now)       adds play time; returns the phase (and starts a break at the limit)
##   end_break(pin)      a parent ends the break early
##   approve_task(pin)   a parent approves the task: play goes on, one reward waits
##   enter(text)         either: the PIN, or a code of the task
##   check_pin(pin)      with a short lockout after too many wrong tries

const MIN_PIN_LENGTH := 4
const MAX_PIN_LENGTH := 8
const LIMIT_CHOICES := [15, 30, 45, 60, 90, 120, 180]
const BREAK_CHOICES := [5, 10, 15, 20, 30, 45, 60]
const MAX_TASK_LENGTH := 80
## Play a finished task can give (minutes; 0: the full time again), and the most tasks and codes kept.
const TASK_CHOICES := [0, 5, 10, 15, 20, 30, 45, 60, 90, 120]
const MAX_TASKS := 20
const MAX_CODES := 60
const MAX_PEOPLE := 64
const MIN_CODE_LENGTH := 3
const MAX_CODE_LENGTH := 24
## The settings a guest's clock takes from the host's (for_guest), and what is each player's own.
const RULES := ["enabled", "limit_minutes", "break_minutes", "tasks"]
const PROGRESS := {"played": 0.0, "allowed": 0, "task_next": 0, "break_until": 0, "task_waiting": false, "rewards_waiting": 0,
	"tasks_approved": 0, "chosen": []}
## After this many wrong PINs in a row, no PIN is accepted for LOCKOUT_SECONDS.
const MAX_WRONG := 5
const LOCKOUT_SECONDS := 60
const SECTION := "parent"

## Where it is kept; tests point it somewhere else.
static var path := "user://parent.cfg"

var enabled := false
var limit_minutes := 60
var break_minutes := 15
## The real-world tasks, in order: [{text, minutes: one of TASK_CHOICES, codes: [hashes of unlock codes], prize: "" (a surprise) or the prize a parent has chosen for it (RewardSync.choices, S18-8),
## for: [player IDs], empty for everyone}].
var tasks: Array = []
## Whose clock this is (a player ID): only the tasks that are for them come up (S6-12).
var player := ""
## Those of `tasks` that are for this player, in order; task_next counts in these.
var mine: Array:
	get:
		return tasks.filter(func(t: Dictionary) -> bool: return is_for(t, player))
## The names to choose from when a task is for somebody: {player ID: name}, of guests who have been here.
var people: Dictionary = {}
## The task that is up now or comes next ("" for none).
var task: String:
	get:
		var own := mine
		return str(own[task_next].text) if task_next < own.size() else ""
## Which task is next, and the minutes of play now allowed (0: limit_minutes).
var task_next := 0
var allowed := 0
## Play time since the last break, in seconds.
var played := 0.0
## Unix time the current break ends (0: not on a break).
var break_until := 0
## A break has ended and the task waits for a parent's approval.
var task_waiting := false
## Approved tasks whose cosmetic has not reached the player's pack yet.
var rewards_waiting := 0
## S18-8: the prize of each of those, the first one first ("": a surprise; also for any more than are listed here).
var chosen: Array = []
## How many tasks have been approved, ever.
var tasks_approved := 0

## Codes that have been used (hashes), so an open settings window cannot bring one back.
var spent: Array = []
## HOST. The progress of each guest: {player ID: PROGRESS}.
var guests: Dictionary = {}
## A guest's clock: the host's settings, and whose it is.
var _rules: BreakTime
var _guest := ""

var _salt := ""
var _pin_hash := ""
var _wrong := 0
var _locked_until := 0


## True once a parent PIN has been chosen.
func has_pin() -> bool:
	return pin_hash() != ""


func pin_hash() -> String:
	return _rules._pin_hash if _rules != null else _pin_hash


func salt() -> String:
	return _rules._salt if _rules != null else _salt


## HOST. The clock of the guest with player ID `id`, under the settings `rules`.
static func for_guest(rules: BreakTime, id: String) -> BreakTime:
	var b := BreakTime.new()
	b._rules = rules
	b._guest = id
	b.player = id
	b.take_progress(rules.guests.get(id))
	b.follow_rules()
	return b


## A guest's clock takes the host's settings again (they may have changed).
func follow_rules() -> void:
	for key: String in RULES:
		set(key, _rules.get(key))
	_fit_tasks()
	if not enabled:
		_start_over()


## Whether task `t` is for the player with ID `id`.
static func is_for(t: Dictionary, id: String) -> bool:
	var who: Array = t.get("for", [])
	return who.is_empty() or who.has(id)


## HOST. Somebody is here who could be given a task of their own. Returns true if that is news.
func note_person(id: String, p_name: String) -> bool:
	if id == "" or p_name == "" or people.get(id) == p_name or (not people.has(id) and people.size() >= MAX_PEOPLE):
		return false
	people[id] = p_name
	return true


## HOST. Nobody goes by `id` any more (unless a task is still for them).
func forget_person(id: String) -> void:
	for t: Dictionary in tasks:
		if (t.get("for", []) as Array).has(id):
			return
	people.erase(id)


func progress() -> Dictionary:
	var out := {}
	for key: String in PROGRESS:
		out[key] = get(key)
	out.chosen = chosen.duplicate()
	return out


## Takes saved progress; anything missing or odd starts from nothing.
func take_progress(d: Variant) -> void:
	for key: String in PROGRESS:
		var v: Variant = d.get(key) if d is Dictionary else null
		var usual: Variant = PROGRESS[key]
		if usual is Array:
			set(key, (v as Array).filter(func(p: Variant) -> bool: return p is String).map(clean_prize).slice(0, 99) if v is Array else [])
		elif usual is bool:
			set(key, v is bool and v)
		elif usual is float:
			set(key, maxf(float(v), -36000.0) if v is float or v is int else 0.0)
		else:
			set(key, maxi(int(v), 0) if v is float or v is int else 0)
	rewards_waiting = mini(rewards_waiting, 99)
	chosen = chosen.slice(0, rewards_waiting)


func _start_over() -> void:
	played = 0.0
	allowed = 0
	task_next = 0
	break_until = 0
	task_waiting = false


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
	if hash_pin(pin, salt()) == pin_hash():
		_wrong = 0
		return true
	_count_wrong(now)
	return false


func _count_wrong(now: int) -> void:
	_wrong += 1
	if _wrong >= MAX_WRONG:
		_wrong = 0
		_locked_until = now + LOCKOUT_SECONDS


## What was typed on the break screen: the parent PIN (ends the break, or approves the task) or, while a
## task waits, one of its unlock codes. Returns "", "wrong" or "locked".
func enter(text: String, now: int = -1) -> String:
	return _enter(hash_pin(text, salt()) == pin_hash(), hash_code(text, salt()), now)


## The same from another PC, which sends no PIN: `proof` is prove(hash_pin(typed, salt), nonce), `code` is
## hash_code(typed, salt).
func enter_proof(proof: String, nonce: String, code: String, now: int = -1) -> String:
	return _enter(nonce != "" and proof == prove(pin_hash(), nonce), code, now)


static func prove(pin_hashed: String, nonce: String) -> String:
	return (nonce + ":" + pin_hashed).sha256_text()


## An unlock code as it is kept: capitals, spaces and dashes do not matter. "" if it is no code.
static func hash_code(code: String, p_salt: String) -> String:
	var plain := code.to_upper().replace(" ", "").replace("-", "")
	if plain.length() < MIN_CODE_LENGTH or plain.length() > MAX_CODE_LENGTH:
		return ""
	return (p_salt + ":code:" + plain).sha256_text()


func _enter(pin_ok: bool, code: String, now: int) -> String:
	if now < 0:
		now = int(Time.get_unix_time_from_system())
	if now < _locked_until:
		return "locked"
	var ph := phase(now)
	if pin_ok and has_pin() and ph != "play":
		_wrong = 0
		if ph == "break":
			break_until = 0
		else:
			finish_task()
		return ""
	var own := mine
	if ph == "task" and code != "" and task_next < own.size() and (own[task_next].codes as Array).has(code):
		(own[task_next].codes as Array).erase(code)  # each works once
		(_rules if _rules != null else self).spent.append(code)
		_wrong = 0
		finish_task()
		return ""
	_count_wrong(now)
	return "wrong" if now >= _locked_until else "locked"


## The waiting task is done: its play time, a prize, and the next task is up after that.
func finish_task() -> void:
	if not task_waiting:
		return
	task_waiting = false
	break_until = 0
	played = 0.0
	var own := mine
	allowed = int(own[task_next].minutes) if task_next < own.size() else 0
	while chosen.size() < rewards_waiting:
		chosen.append("")
	chosen.append(str(own[task_next].get("prize", "")) if task_next < own.size() else "")
	task_next = (task_next + 1) % maxi(own.size(), 1)
	rewards_waiting += 1
	tasks_approved += 1


## A parent ends a break, or gives `minutes` more play (parent settings, already opened with the PIN).
func parent_end_break() -> void:
	break_until = 0


func give_minutes(minutes: int) -> void:
	played -= minutes * 60.0  # (below 0: time in hand)


## Seconds of play left before the next stop.
func play_left() -> int:
	return maxi(int((allowed if allowed > 0 else limit_minutes) * 60.0 - played), 0)


## Seconds until a PIN can be tried again (0: now).
func locked_for(now: int = -1) -> int:
	if now < 0:
		now = int(Time.get_unix_time_from_system())
	return maxi(_locked_until - now, 0)


## Sets the limit (needs the PIN). `limit` and `brk` are minutes (snapped to the choices); `p_tasks` is
## the list of tasks ([{text, minutes, codes, for}], see clean_tasks) or the text of a single one. Returns "" or
## "wrong_pin".
func configure(pin: String, on: bool, limit: int, brk: int, p_tasks: Variant, now: int = -1) -> String:
	if not check_pin(pin, now):
		return "wrong_pin"
	enabled = on
	limit_minutes = _snap(limit, LIMIT_CHOICES)
	break_minutes = _snap(brk, BREAK_CHOICES)
	tasks = clean_tasks(p_tasks)
	for t: Dictionary in tasks:
		t.codes = (t.codes as Array).filter(func(c: String) -> bool: return not spent.has(c))
	_fit_tasks()
	if not on:
		_start_over()
	return ""


## A usable list of tasks from `raw`: texts trimmed, empty ones left out, minutes from TASK_CHOICES.
static func clean_tasks(raw: Variant) -> Array:
	if raw is String:
		raw = [{"text": raw}]
	var out: Array = []
	if not raw is Array:
		return out
	for t: Variant in raw:
		if not t is Dictionary or out.size() >= MAX_TASKS:
			continue
		var text := str(t.get("text", "")).strip_edges().left(MAX_TASK_LENGTH)
		if text == "":
			continue
		var codes: Array = []
		if t.get("codes") is Array:
			codes = (t.codes as Array).filter(func(c: Variant) -> bool: return c is String and c.length() == 64).slice(0, MAX_CODES)
		var who: Array = []
		if t.get("for") is Array:
			for id: Variant in t.get("for"):
				if id is String and id != "" and id.length() <= 64 and not who.has(id) and who.size() < MAX_PEOPLE:
					who.append(id)
		out.append({"for": who, "text": text, "minutes": _snap(JsonUtil.int_or(t.get("minutes"), 0), TASK_CHOICES), "codes": codes, "prize": clean_prize(t.get("prize"))})
	return out


## The tasks may have become fewer.
func _fit_tasks() -> void:
	var own := mine
	if task_next >= own.size():
		task_next = 0
	if own.is_empty():
		task_waiting = false


## Hashes for the codes in `typed` (split at commas, semicolons and new lines) that are long enough. A used
## one the parent types in again works again.
func hash_codes(typed: String) -> Array:
	var out: Array = []
	for part in typed.replace(";", ",").replace("\n", ",").split(",", false):
		var h := hash_code(part, salt())
		if h != "" and not out.has(h):
			out.append(h)
			spent.erase(h)
	return out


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
	if played >= (allowed if allowed > 0 else limit_minutes) * 60.0:
		if task_next > 0 and task_next < mine.size():  # a task's time ran out: straight to the next one
			played = 0.0
			task_waiting = true
			return "task"
		start_break(now)
		return "break"
	return "play"


## Starts a break now (the limit was reached).
func start_break(now: int) -> void:
	played = 0.0
	allowed = 0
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
	finish_task()
	return true


## A reward reached the player's pack.
func reward_given() -> void:
	rewards_waiting = maxi(rewards_waiting - 1, 0)
	chosen.pop_front()


## The prize chosen for the reward that waits, or "" for a surprise.
func next_prize() -> String:
	return "" if chosen.is_empty() else str(chosen[0])


## A prize as a task keeps it: a short plain word.
static func clean_prize(v: Variant) -> String:
	return v if v is String and (v as String).length() <= 48 else ""


# --- Saving -------------------------------------------------------------------------------------

func save() -> void:
	if _rules != null:  # a guest's: with the host's settings
		_rules.guests[_guest] = progress()
		_rules.save()
		return
	var cfg := ConfigFile.new()
	for key: String in PROGRESS.keys() + ["enabled", "limit_minutes", "break_minutes", "tasks", "guests", "people", "spent", "_salt", "_pin_hash", "_locked_until"]:
		cfg.set_value(SECTION, key.trim_prefix("_"), get(key))
	cfg.save(path)


## This computer's settings, for the player `p_player` (their ID) on it (defaults if there are none or they cannot be read).
static func load_saved(p_player: String = "") -> BreakTime:
	var b := BreakTime.new()
	b.player = p_player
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
	# (Until S5-18 there was one task, kept as "task".)
	b.tasks = clean_tasks(cfg.get_value(SECTION, "tasks", str(v.call("task", ""))))
	var own := {}
	for key: String in PROGRESS:
		own[key] = cfg.get_value(SECTION, key, PROGRESS[key])
	b.take_progress(own)
	b._fit_tasks()
	b.spent = (v.call("spent", []) as Array).filter(func(c: Variant) -> bool: return c is String).slice(-500)
	var others: Variant = cfg.get_value(SECTION, "guests", {})
	if others is Dictionary:
		for id: Variant in others:
			if id is String and others[id] is Dictionary:
				b.guests[id] = others[id]
	var names: Dictionary = v.call("people", {})
	for id: Variant in names:
		if id is String and names[id] is String:
			b.note_person(id, names[id])
	b._locked_until = maxi(int(v.call("locked_until", 0)), 0)
	return b


static func _snap(value: int, choices: Array) -> int:
	var best: int = choices[0]
	for c: int in choices:
		if absi(c - value) < absi(best - value):
			best = c
	return best
