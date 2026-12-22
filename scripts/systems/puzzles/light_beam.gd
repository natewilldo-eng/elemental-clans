class_name LightBeam
extends RefCounted
## S5-11: the way a beam of light takes between turning mirrors. Pure functions.
## A mirror is a flat glass that shines on both faces and stands in one of four ways (its step):
##   0 facing z, 1 slanted "/", 2 facing x, 3 slanted "\". Slanted, it sends light off to the side; facing the
##   light it sends it back; edge-on it lets it by.

const MOST := 64


## Which way (x or z, one block a step) light going `dir` goes on from a mirror at `step`.
static func reflect(dir: Vector3i, step: int) -> Vector3i:
	match posmod(step, 4):
		0:
			return Vector3i(dir.x, 0, -dir.z)
		1:
			return Vector3i(-dir.z, 0, -dir.x)
		2:
			return Vector3i(-dir.x, 0, dir.z)
	return Vector3i(dir.z, 0, dir.x)


## Follows the light from cell `from` going `dir`. `mirrors`: cell -> step. `blocked`: Callable(cell) -> bool, true
## where a block stands in the way. Returns {points: Array of Vector3i (where it starts, each mirror it turns
## at, where it ends), hit: true if it ends at `goal`}.
static func trace(from: Vector3i, dir: Vector3i, mirrors: Dictionary, goal: Vector3i, blocked: Callable) -> Dictionary:
	var points: Array[Vector3i] = [from]
	var at := from
	for i in MOST:
		if at == goal:
			points.append(at)
			return {"points": points, "hit": true}
		if blocked.call(at):
			break
		if mirrors.has(at):
			var next := reflect(dir, int(mirrors[at]))
			if next != dir:
				points.append(at)
			if next == -dir:
				return {"points": points, "hit": false}  # straight back the way it came
			dir = next
		at += dir
	points.append(at)
	return {"points": points, "hit": false}
