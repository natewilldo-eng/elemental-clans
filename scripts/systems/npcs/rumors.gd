class_name Rumors
extends RefCounted
## S12-4: what village people have heard of the land round about: caves, hedge mazes and lighthouses nobody they are talking to has
## found. Pure functions of the seed; VillageSync has them told, and CompassSync remembers who heard what. What they say is in
## data/favors.json, "rumors".

## How far word travels (blocks), and how many places a village tells of.
const REACH := 900.0
const MOST := 5
## A walk is short up to here, and a fair one up to there.
const SHORT := 250.0
const FAIR := 550.0


## The places the people of a village at `center` tell of, the nearest first: [{id (as in Landmarks), kind, at: Vector2}]. Slow the first
## time (the caves): on a worker thread.
static func around(world_seed: int, center: Vector2) -> Array:
	var out: Array = []
	for c: Dictionary in Caves.near(world_seed, center, REACH):
		out.append({"id": c.id, "kind": "cave", "at": entrance(world_seed, c.id)})
	for m: Dictionary in Mazes.near(world_seed, center, REACH):
		out.append({"id": m.id, "kind": "maze", "at": entrance(world_seed, m.id)})
	for p: Dictionary in Regions.places_near(world_seed, center, REACH):
		if p.kind == Regions.LIGHTHOUSE and p.built:
			out.append({"id": p.id, "kind": "lighthouse", "at": Vector2(p.center)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return center.distance_squared_to(a.at) < center.distance_squared_to(b.at))
	return out.slice(0, MOST)


## Where to walk to for the place `id`: a cave's mouth or a maze's gate, else its middle; or Vector2.INF.
static func entrance(world_seed: int, id: String) -> Vector2:
	var c := Caves.by_id(world_seed, id)
	if not c.is_empty():
		return Vector2(c.mouth.x + 0.5, c.mouth.z + 0.5)
	var m := Mazes.by_id(world_seed, id)
	if not m.is_empty():
		return Vector2(m.gate.x + 0.5, m.gate.z + 0.5)
	var l := Landmarks.far(world_seed, id)
	return l.center if not l.is_empty() else Vector2.INF


## How the words of `r` (as around() has it) go, said by somebody at `from`; `roll` 0..1 picks which.
static func line(r: Dictionary, from: Vector2, roll: float) -> String:
	var lines: Array = Favors.data().rumors[r.kind]
	var way: Vector2 = r.at - from
	var far := "short" if way.length() < SHORT else "fair" if way.length() < FAIR else "long"
	return str(lines[mini(int(roll * lines.size()), lines.size() - 1)]).format({
		"way": Strings.t("rumor.far.%s" % far), "direction": Strings.t(CompassMath.direction_key(Vector3(way.x, 0, way.y)))})
