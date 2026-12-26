class_name Booklet
extends RefCounted
## S6-1: what a player's progress booklet holds, and the level it adds up to (data/booklet.json). Pure functions,
## the same on the host and on every guest.
##
## A record: {sets: {fact: Array[String]}, counts: {fact: int}}
##   sets    things that count once each: SETS
##   counts  things that count every time: COUNTS
## Experience, badges and the level are never saved: they are worked out from the record, so they always agree with
## it, and nothing (being dazed, losing things) can take them away.

const SETS: Array[String] = ["places", "kinds", "friends", "verses", "chests", "mended", "mends", "puzzles", "folk", "made", "trails", "favors", "dawn", "cloudbells", "grown"]
const COUNTS: Array[String] = ["dug", "placed", "wisps", "enchanted", "harvested"]
## Numbers kept beside them that are worth nothing (S6-3): points spent on enchantments, and how many times of
## enchanting in a row have not brought the gift.
## S6-17: and how much of each SHARED set was there before this player first came: they see it, but it is not their doing.
const LEDGER: Array[String] = ["spent", "without_gift", "before_mended", "before_puzzles", "before_folk"]
## Sets that everyone in a world gets together.
const SHARED: Array[String] = ["mended", "puzzles", "folk"]
const MAX_IN_SET := 1024
const MAX_KEY := 96
const MAX_COUNT := 100000000

static var _data: Dictionary = {}


## data/booklet.json.
static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JsonUtil.read_file("res://data/booklet.json")
		if d is Dictionary:
			_data = d
		else:
			push_error("Booklet: cannot read data/booklet.json")
	return _data


## A record with nothing in it.
static func empty() -> Dictionary:
	var r := {"sets": {}, "counts": {}}
	for s in SETS:
		r.sets[s] = []
	for c in COUNTS + LEDGER:
		r.counts[c] = 0
	return r


## `d` as a sound record: anything malformed or unknown is left out.
static func clean(d: Variant) -> Dictionary:
	var r := empty()
	if not d is Dictionary:
		return r
	if d.get("sets") is Dictionary:
		for s in SETS:
			var list: Variant = d.sets.get(s)
			if list is Array:
				for k: Variant in list:
					add(r, s, k)
	if d.get("counts") is Dictionary:
		for c in COUNTS + LEDGER:
			r.counts[c] = clampi(JsonUtil.int_or(d.counts.get(c), 0), 0, MAX_COUNT)
	return r


## Writes `key` down in set `fact` of `record`. False if it was there already, or cannot be.
static func add(record: Dictionary, fact: String, key: Variant) -> bool:
	if not key is String or key == "" or (key as String).length() > MAX_KEY:
		return false
	var list: Array = record.sets[fact]
	if list.has(key) or list.size() >= MAX_IN_SET:
		return false
	list.append(key)
	return true


## How far `record` is with `fact` (a set's size, or a count).
static func amount(record: Dictionary, fact: String) -> int:
	return (record.sets[fact] as Array).size() if record.sets.has(fact) else int(record.counts.get(fact, 0))


## How much of `fact` earns this player experience and badges: all but what was there before they came.
static func earned(record: Dictionary, fact: String) -> int:
	return maxi(amount(record, fact) - int(record.counts.get("before_" + fact, 0)), 0)


## The ids of the badges `record` has reached, in the order of the data.
static func badges(record: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for b: Dictionary in data().badges:
		if earned(record, b.fact) >= int(b.at):
			out.append(b.id)
	return out


## All the experience `record` is worth.
static func xp(record: Dictionary) -> int:
	var sum := 0.0
	var worth: Dictionary = data().xp
	for fact: String in worth:
		sum += earned(record, fact) * float(worth[fact])
	return int(sum) + badges(record).size() * int(data().badge_xp)


## The experience needed to reach `level` from nothing.
static func xp_for(level: int) -> int:
	var n := level - 1
	return n * int(data().levels.first) + int(data().levels.more) * n * (n - 1) / 2


## The level that `points` of experience make (from 1).
static func level_at(points: int) -> int:
	var l := 1
	while l < int(data().levels.max) and points >= xp_for(l + 1):
		l += 1
	return l


static func level(record: Dictionary) -> int:
	return level_at(xp(record))


## The points `record` has left for enchanting: one for each level reached, less those spent.
static func points(record: Dictionary) -> int:
	return maxi(level(record) - 1 - int(record.counts.get("spent", 0)), 0)


## What someone of `at_level` is called.
static func title(at_level: int) -> String:
	var n := 0
	for from: Variant in data().titles:
		if at_level >= int(from):
			n += 1
	return Strings.t("booklet.title.%d" % maxi(n, 1))


## The kind something mended counts as (a long bridge is a bridge).
static func kind_of(kind: String) -> String:
	return str(data().aliases.get(kind, kind))
