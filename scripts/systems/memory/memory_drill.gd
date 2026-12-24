class_name MemoryDrill
extends RefCounted
## S5-41: learning verses by heart. Each player has a small set of verses that keeps coming back: whichever
## memory stone they stop at shows the one they practised longest ago, each time with more of its words
## gone (MemoryChallenge.parts_at), until they know it from memory. Then it is theirs, and a new one takes
## its place. Pure functions, so that the host and the player's own PC work out the same round.
##
## A set is a list, the next one first, of {id: verse ID, step: 0..STEPS - 1, charm: keepsake given}.

const SET_SIZE := 6
## Right answers from meeting a verse to knowing it.
const STEPS := 5
## In the first steps the whole verse is there to read before trying.
const READ_FIRST := 2
## How many verses someone knows before those of each level join their set.
const LEVEL_AFTER := {1: 0, 2: 6, 3: 18}
## One word in this many may be wrong at first (and then put right) without practising that step again.
const SLIP_SHARE := 6


## What a stone whose own verse is `own_id` asks of a player with this `learning` set who knows `known`:
## {id, step, learning: the set with every place filled}. A stone's own verse goes first when there is a
## place for it. Someone who knows them all is asked for the stone's own, from memory.
static func round_at(learning: Array, known: Array, own_id: String) -> Dictionary:
	var set_now := clean(learning, known)
	if set_now.size() < SET_SIZE:
		var taken := {}
		for e: Dictionary in set_now:
			taken[e.id] = true
		var fresh: Array = MemoryChallenge.all().filter(func(c: MemoryChallenge) -> bool: return not taken.has(c.id) and not known.has(c.id))
		for c: MemoryChallenge in fresh:
			# (One with a keepsake of its own may always be started where it stands.)
			if c.id == own_id and (known.size() >= int(LEVEL_AFTER[c.level]) or c.charm != ""):
				set_now.push_front(_entry(c.id))
				fresh.erase(c)
				break
		# The rest from easy to hard, in the same mixed order for everyone: a family learns them together.
		fresh.sort_custom(func(a: MemoryChallenge, b: MemoryChallenge) -> bool:
			return a.level < b.level if a.level != b.level else hash(a.id) < hash(b.id))
		for c: MemoryChallenge in fresh.slice(0, SET_SIZE - set_now.size()):
			set_now.append(_entry(c.id))
	if set_now.is_empty():
		return {"id": own_id, "step": STEPS - 1, "learning": set_now}
	return {"id": set_now[0].id, "step": set_now[0].step, "learning": set_now}


## Whether a right answer moves its verse a step on: not after looking at the words again (`helped`, in the
## steps without them), nor with many of its `gaps` words `wrong` at the first try.
static func moves_on(step: int, gaps: int, wrong: int, helped: bool) -> bool:
	return wrong * SLIP_SHARE <= gaps and not (helped and step >= READ_FIRST)


## S6-29: how many stones someone with this has solved at the least, for worlds from before that was counted.
static func solved_at_least(known: Array, learning: Array) -> int:
	return learning.reduce(func(n: int, e: Dictionary) -> int: return n + int(e.step), known.size())


## `v` (from a save or the network) as a set: real verses, each once, none that is `known` already.
static func clean(v: Variant, known: Array = []) -> Array:
	var out: Array = []
	if not v is Array:
		return out
	var seen := {}
	for e: Variant in v:
		if out.size() >= SET_SIZE:
			break
		if not e is Dictionary or not e.get("id") is String or seen.has(e.id) or known.has(e.id) or MemoryChallenge.find(e.id) == null:
			continue
		seen[e.id] = true
		out.append({"id": e.id, "step": clampi(JsonUtil.int_or(e.get("step"), 0), 0, STEPS - 1), "charm": e.get("charm") is bool and e.charm})
	return out


static func _entry(id: String) -> Dictionary:
	return {"id": id, "step": 0, "charm": false}
