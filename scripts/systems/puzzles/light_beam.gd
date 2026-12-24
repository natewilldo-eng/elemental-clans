class_name LightBeam
extends RefCounted
## S5-11: the way a beam of light takes between turning mirrors. Pure functions.
## A mirror is a flat glass that shines on both faces and stands in one of four ways (its step):
##   0 facing z, 1 slanted "/", 2 facing x, 3 slanted "\". Slanted, it sends light off to the side; facing the
##   light it sends it back; edge-on it lets it by.

## S7-11: a prism is glass that never turns: whatever comes in goes off to both its sides.

## So many cells in all, whatever happens.
const MOST := 400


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


## Follows the light from cell `from` going `dir`. `mirrors`: cell -> step; `prisms`: cells; `goals`: the stones, where
## light ends. `blocked`: Callable(cell) -> bool, true where a block stands in the way. Returns {lines: [[cell, cell], ..]
## (each straight stretch), lit: the goals it reaches, hit: true if those are all of them}.
static func shine(from: Vector3i, dir: Vector3i, mirrors: Dictionary, prisms: Array, goals: Array, blocked: Callable) -> Dictionary:
	var lines: Array = []
	var lit: Array[Vector3i] = []
	var todo: Array = [[from, dir]]
	var been := {}  # [cell, way]: light that comes round again goes nowhere new
	var left := MOST
	while not todo.is_empty() and left > 0:
		var one: Array = todo.pop_front()
		var start: Vector3i = one[0]
		var way: Vector3i = one[1]
		var at := start
		while left > 0:
			left -= 1
			if at in goals:
				if not at in lit:
					lit.append(at)
				break
			if blocked.call(at) or been.has([at, way]):
				break
			been[[at, way]] = true
			if at != start or at == from:
				if at in prisms:
					todo.append([at, Vector3i(way.z, 0, way.x)])
					todo.append([at, Vector3i(-way.z, 0, -way.x)])
					break
				if mirrors.has(at):
					var next := reflect(way, int(mirrors[at]))
					if next == -way:
						break  # straight back the way it came
					if next != way:
						todo.append([at, next])
						break
			at += way
		lines.append([start, at])
	return {"lines": lines, "lit": lit, "hit": not goals.is_empty() and lit.size() == goals.size()}


## How the mirrors (cells, in order) are to stand so that every goal has light: their steps, or [] if they never can.
static func solution(from: Vector3i, dir: Vector3i, mirrors: Array, prisms: Array, goals: Array) -> Array:
	var none := func(_c: Vector3i) -> bool: return false
	for n in 1 << (2 * mirrors.size()):
		var steps: Array = []
		var now := {}
		for i in mirrors.size():
			steps.append((n >> (2 * i)) & 3)
			now[mirrors[i]] = steps[i]
		if shine(from, dir, now, prisms, goals, none).hit:
			return steps
	return []
