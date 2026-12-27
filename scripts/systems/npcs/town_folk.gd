class_name TownFolk
extends RefCounted
## S15-1 (docs/TOWNS.md): who comes to live in an old city that players have brought back to life, and what their day is like. Pure
## functions of what TownLook found and of who is there already. Main thread only, but for settle() and ways().
##
## Somebody of the town: {n: their number (their name and face follow from it), work: "shop", "garden" or a trade of
## people.json, bed: Vector3i or null, since: float (when their place was ready, in days), here: bool}.

const PATH := "res://data/npcs/town/town.json"
const MOST := 10
## People stand here in the square, from its middle.
const SPOTS: Array[Vector3i] = [Vector3i(5, 0, 5), Vector3i(-5, 0, 5), Vector3i(5, 0, -5), Vector3i(-5, 0, -5), Vector3i(7, 0, 0), Vector3i(-7, 0, 0), Vector3i(0, 0, 7), Vector3i(6, 0, 3), Vector3i(-6, 0, 3), Vector3i(-3, 0, 7)]

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JsonUtil.read_file(PATH)
		if d is Dictionary:
			_data = d
		else:
			push_error("TownFolk: cannot read %s" % PATH)
	return _data


## `folk` as they are once the town looks like `seen` (TownLook.survey): a shopkeeper for a shop, a gardener for a garden, somebody for
## every home. Nobody is ever sent away: whoever has lost their home gets another that is free, or waits at the square. The shopkeeper and
## the gardener sleep in what beds the neighbours have to spare.
static func settle(folk: Array, seen: Dictionary, now: float, trades: Array) -> Array:
	var out: Array = folk.duplicate(true)
	var free: Array = (seen.homes as Array).map(func(h: Dictionary) -> Vector3i: return h.bed)
	var spare: Array = (seen.get("spare", []) as Array).map(func(h: Dictionary) -> Vector3i: return h.bed)
	for p: Dictionary in out:
		if p.work in ["shop", "garden"]:
			if not p.bed in spare:
				p.bed = null
			spare.erase(p.bed)
		elif p.bed in free:
			free.erase(p.bed)
		elif p.bed in spare:
			spare.erase(p.bed)
		else:
			p.bed = null
	for p: Dictionary in out:
		if p.bed == null and not p.work in ["shop", "garden"] and not free.is_empty():
			p.bed = free.pop_front()
	for work: String in ["shop", "garden"]:
		if not (seen[work] as Dictionary).is_empty() and not out.any(func(p: Dictionary) -> bool: return p.work == work):
			out.append(_new(out, work, null, now))
	for work: String in ["shop", "garden"]:
		for p: Dictionary in out:
			if p.work == work and p.bed == null and not spare.is_empty():
				p.bed = spare.pop_front()
	for p: Dictionary in out:  # (what is left, for a neighbour who has lost theirs)
		if p.bed == null and not spare.is_empty():
			p.bed = spare.pop_front()
	for bed: Vector3i in free:
		if out.size() < MOST:
			var others := out.filter(func(p: Dictionary) -> bool: return not p.work in ["shop", "garden"]).size()
			out.append(_new(out, trades[others % trades.size()], bed, now))
	return out


static func _new(folk: Array, work: String, bed: Variant, now: float) -> Dictionary:
	var n := 0
	for p: Dictionary in folk:
		n = maxi(n, int(p.n) + 1)
	return {"n": n, "work": work, "bed": bed, "since": now, "here": false}


## The day of `p` in the town `look` has seen as `seen`: legs as NpcRoute's, [[hour, [feet, ...]], ...]. Any thread.
static func ways(look: TownLook, seen: Dictionary, p: Dictionary) -> Array:
	var spots: Array[Vector3i] = [Vector3i(5, 0, 5), Vector3i(-5, 0, 5), Vector3i(5, 0, -5), Vector3i(-5, 0, -5), Vector3i(7, 0, 0), Vector3i(-7, 0, 0), Vector3i(0, 0, 7), Vector3i(6, 0, 3), Vector3i(-6, 0, 3), Vector3i(-3, 0, 7)]
	var square: Variant = look.near(look.middle + spots[int(p.n) % spots.size()])
	if square == null:
		square = look.near(look.middle, 12)
	var home: Variant = null
	for h: Dictionary in (seen.homes as Array) + (seen.get("spare", []) as Array):
		if h.bed == p.bed:
			home = h.cell
	var work: Variant = null
	if p.work in ["shop", "garden"]:
		work = seen[p.work].get("cell")
	else:  # a neighbour goes and sees what there is to see
		var sights: Array = ["bridge", "garden", "shop"].filter(func(w: String) -> bool: return not (seen[w] as Dictionary).is_empty())
		if not sights.is_empty():
			work = look.apart(seen[sights[int(p.n) % sights.size()]].cell, 2 + int(p.n) % 3)
	if p.work in ["shop", "garden"] and home != null and work != null and look.way(work, home).is_empty():
		home = null  # (no way there: work comes first)
	if p.work == "shop" and work != null and home == null:
		home = work  # (they live over the shop, or under the counter)
	var stops: Array = []  # [hour, where]
	for s: Array in [[7.0 + 0.25 * (int(p.n) % 4), work], [12.0, square], [13.5 + 0.25 * (int(p.n) % 3), work], [17.5, square], [20.0, home if home != null else square]]:
		if s[1] != null:
			stops.append(s)
	if stops.is_empty():
		return []
	var legs: Array = []
	var at: Vector3i = stops[-1][1]
	var known := {}
	for s: Array in stops:
		if s[1] == at:
			continue
		var there := [at, s[1]]
		var path: Array[Vector3] = []
		if known.has([s[1], at]):
			path.assign(known[[s[1], at]])
			path.reverse()
		else:
			path = look.way(at, s[1])
			known[there] = path
		if path.size() < 2:
			continue  # (there is no way there: they stay)
		legs.append([s[0], path])
		at = s[1]
	if legs.size() < 2 or at != stops[-1][1]:
		var still: Vector3i = home if home != null else square if square != null else stops[0][1]
		legs = [[0.0, [look.feet(still), look.feet(still)] as Array[Vector3]]]
	if p.work == "shop" and work != null:  # half a step to the counter, so that they look at who comes in
		var here := look.feet(work)
		var lean := here + Vector3(seen.shop.get("face", Vector3i.ZERO)) * 0.15
		for leg: Array in legs:
			var path: Array[Vector3] = []
			path.assign(leg[1])
			if lean != here and path[0] == here:
				path.push_front(lean)
			if lean != here and path[-1] == here:
				path.append(lean)
			leg[1] = path
	return legs


## Legs as `ways` gives them, as somebody's day; null if they are not right (a guest's come from the network).
static func route(legs: Variant) -> NpcRoute:
	if not legs is Array or (legs as Array).size() > 8:
		return null
	var raw: Array = []
	for leg: Variant in legs:
		if not leg is Array or (leg as Array).size() != 2 or not leg[0] is float or not is_finite(leg[0]) or not leg[1] is Array or (leg[1] as Array).size() > 600:
			return null
		var path: Array = []
		for v: Variant in leg[1]:
			if not v is Vector3 or not (v as Vector3).is_finite():
				return null
			path.append([v.x, v.y, v.z])
		raw.append({"leave": leg[0], "path": path})
	return NpcRoute.from_marker({"route": raw})


## Person number `n` of the town whose square is at `center`, who does `work`; `called`: what the town is called; `seen`: what stands there
## ("bridge", "garden", "shop", "square").
static func person(world_seed: int, id: String, center: Vector2i, n: int, work: String, called: String, seen: Array) -> Dictionary:
	var d := data()
	var p := {"id": "town_%s" % id, "center": center, "biome": "ruinwood"}
	var taken: Array[String] = []
	var names: Array[String] = []
	for before in n:  # (nobody is called as another is, nor just like them)
		names.append(VillagePeople._untaken(VillagePeople.data().given, taken, world_seed, center, (before + 1) * 40))
		VillagePeople._untaken(VillagePeople.manners().keys(), taken, world_seed, center, (before + 1) * 40 + 9)
	var out := VillagePeople.person(world_seed, p, n, work, taken, [], called, d)
	VillagePeople.among(out, names)
	for what: String in d.seen:
		if what in seen:
			(out.fallback_lines.chat as Array).append_array(d.seen[what].lines)
			(out.knowledge as Array).append(d.seen[what].told)
	return out
