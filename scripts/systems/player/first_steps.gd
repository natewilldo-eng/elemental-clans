class_name FirstSteps
extends RefCounted
## S6-14: the few things a new player is told about, one at a time (data/first_steps.json), and when each is done. Pure
## functions; FirstStepsCard shows them. Only hints: nothing waits for them, and nothing is given for them.

const PATH := "res://data/first_steps.json"
## Where a player is with them (GameSettings.FIRST_STEPS): the number of a step, or one of these.
const UNDECIDED := -1
const DONE := 1000
## Somebody who has made this many things, or has a friend, needs no first steps.
const KNOWS_HOW := 3

static var _steps: Array = []


static func steps() -> Array:
	if _steps.is_empty():
		var d: Variant = JsonUtil.read_file(PATH)
		if d is Dictionary and d.get("steps") is Array:
			_steps = d.steps
		else:
			push_error("FirstSteps: cannot read %s" % PATH)
	return _steps


## Whether `step` is done. `record`: the player's booklet; `walked`: metres since they came in; `pack`: their
## inventory; `opened`: names of the panels they have opened (name -> true).
static func is_done(step: Dictionary, record: Dictionary, walked: float, pack: Inventory, opened: Dictionary) -> bool:
	if step.has("walked"):
		return walked >= float(step.walked)
	if step.has("holds"):
		for i in pack.slot_count():
			if str(pack.slot(i).get("item", "")).ends_with(step.holds):
				return true
		return false
	if step.has("opened"):
		return opened.has(step.opened)
	if step.has("any"):
		return (step.any as Array).any(func(k: String) -> bool: return (record.sets[step.fact] as Array).has(k))
	return Booklet.amount(record, step.fact) >= int(step.at)


## Where somebody with booklet `record` begins: at the first step, or past them all if they have played before.
static func start(record: Dictionary) -> int:
	return DONE if Booklet.amount(record, "made") >= KNOWS_HOW or Booklet.amount(record, "friends") > 0 else 0
