class_name PlaceGoals
extends RefCounted
## S11-1: what there is left to do where a player stands: an old building to mend, a bridge to finish, lamps to light, a light
## puzzle. Read from what StructureSync and PuzzleSync know, the same on every peer; nothing is sent and nothing is saved.
## GoalCard shows it.

## How far outside a building one still counts as standing at it.
const MARGIN := 3
const BELOW := 3
const LAMP_NEAR := 26.0
const MIRROR_NEAR := 11.0
const SONG_NEAR := 9.0
const BRIDGE_NEAR := 12.0


## What is unfinished around `at`: {title, lines: [{text, done}]}, or {} if there is nothing. `puzzles` may be null.
static func at(at_point: Vector3, structures: StructureSync, puzzles: PuzzleSync) -> Dictionary:
	var title := ""
	var lines: Array[Dictionary] = []
	for key: String in structures.repairs:
		var r: Dictionary = structures.repairs[key]
		if not r.done and (r.get("counts", {}) as Dictionary).size() > 0 and _inside(at_point, r.origin, r.size):
			title = "goal.title.%s" % str(r.kind).get_file()
			lines.append_array(repair_lines(r))
			break
	for key: String in structures.rebuilds:
		var b: Dictionary = structures.rebuilds[key]
		if title == "" and not b.done and structures.rebuild_center(key).distance_to(at_point) <= BRIDGE_NEAR + (b.cells as Array).size() * 0.2:
			title = "goal.title.bridge"
			var left := structures.rebuild_left(key)
			lines.append(_line("goal.deck", left, left == 0))
	if puzzles != null:
		var key := _puzzle_near(at_point, puzzles)
		if key != "":
			title = "goal.title.light" if title == "" else title
			var stones: Array = puzzles.puzzles[key].stones
			lines.append({"text": Strings.t("goal.light_one" if stones.size() == 1 else "goal.light_many",
				{"lit": (puzzles.light_of(key).lit as Array).size(), "all": stones.size()}), "done": false})
	if puzzles != null and title == "":
		for key: String in puzzles.songs:
			if not puzzles.is_solved(key) and (Vector3(puzzles.songs[key].post) + Vector3(0.5, 0, 0.5)).distance_to(at_point) <= SONG_NEAR:
				title = "goal.title.song"
				lines.append({"text": Strings.t("goal.song", {"right": int(puzzles.sung.get(key, 0)), "all": StoneSong.LENGTH}), "done": false})
				break
	if title == "":
		var lamps := _lamps_near(at_point, structures)
		if lamps.x > 0 and lamps.x < lamps.y:  # (not before the first burns: finding out is part of it)
			title = "goal.title.lamps"
			lines.append({"text": Strings.t("goal.lamps", {"lit": lamps.x, "all": lamps.y}), "done": false})
	return {"title": Strings.t(title), "lines": lines} if title != "" else {}


## A line for each thing building `r` (StructureSync.repairs) needs, with how much of it is left.
static func repair_lines(r: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var square: bool = r.marker.get("what") == "square"
	for part: String in (RepairCheck.SQUARE_PARTS if square else RepairCheck.PARTS):
		if part == "roof" and r.marker.get("roof") == false:
			continue
		var done := not part in (r.missing as Array)
		if part == "light":
			var all := int(r.counts.get("lights_needed", 1))
			out.append({"text": Strings.t("goal.lights", {"lit": mini(int(r.counts.get("lights", 0)), all), "all": all}), "done": done})
		else:
			out.append(_line("goal.%s" % part, int(r.counts.get(part, 0)), done))
	return out


static func _line(words: String, left: int, done: bool) -> Dictionary:
	if done:
		return {"text": Strings.t(words), "done": true}
	return {"text": Strings.t("goal.left_one" if left == 1 else "goal.left", {"what": Strings.t(words), "left": left}), "done": false}


static func _inside(p: Vector3, origin: Vector3i, size: Vector3i) -> bool:
	return AABB(Vector3(origin) - Vector3(MARGIN, BELOW, MARGIN),
		Vector3(size) + Vector3(MARGIN * 2, BELOW + RepairCheck.ROOF_REACH, MARGIN * 2)).has_point(p)


static func _puzzle_near(p: Vector3, puzzles: PuzzleSync) -> String:
	for key: String in puzzles.puzzles:
		if puzzles.is_solved(key):
			continue
		for m: Vector3i in puzzles.puzzles[key].mirrors:
			if (Vector3(m) + Vector3(0.5, 0.5, 0.5)).distance_to(p) <= MIRROR_NEAR:
				return key
	return ""


## The old lamp stands of the halls around `p`: x burn, of y.
static func _lamps_near(p: Vector3, structures: StructureSync) -> Vector2i:
	var place := ""
	var best := LAMP_NEAR
	for key: String in structures.lamps:
		var lamp: Dictionary = structures.lamps[key]
		var d := Vector3(lamp.cell).distance_to(p)
		if lamp.has("small") and not lamp.marker.get("story", false) and d < best and absf(lamp.cell.y - p.y) < 5.0:
			best = d
			place = key.get_base_dir() + "/"
	if place == "":
		return Vector2i.ZERO
	var all := structures.lamps.keys().filter(func(k: String) -> bool: return k.begins_with(place)).size()
	return Vector2i(all - structures.lamps_dark(place), all)
