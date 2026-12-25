class_name PetShape
extends RefCounted
## S5-7: the parts a creature is drawn with, built in code from its PetSpecies (data/pets): a body, a
## head, a pair of eyes, two ears, four legs with knees and a tail in segments. Every part is one mesh of
## bevelled boxes with its colours in the vertices, so a creature is few draws, and creatures of the same
## kind and coat share their meshes. PetAnimator moves the parts; PetBody owns them.

## Body proportions for each PetSpecies.build (blocks, before species.size): body box and its centre,
## head box and where it sits standing, leg length and width, the hips' x and z (front, back),
## muzzle box, where the tail starts, and the collision box height.
const BUILDS := {
	"slim": {"body": Vector3(0.26, 0.2, 0.46), "body_y": 0.26, "head": Vector3(0.22, 0.18, 0.18), "head_at": Vector3(0, 0.36, -0.27),
		"leg": 0.17, "leg_w": 0.07, "hip_x": 0.08, "hip_z": Vector2(-0.17, 0.19), "muzzle": Vector3(0.1, 0.06, 0.04),
		"tail_at": Vector3(0, 0.32, 0.25), "height": 0.42},
	"round": {"body": Vector3(0.34, 0.28, 0.38), "body_y": 0.24, "head": Vector3(0.24, 0.2, 0.18), "head_at": Vector3(0, 0.36, -0.23),
		"leg": 0.1, "leg_w": 0.08, "hip_x": 0.1, "hip_z": Vector2(-0.12, 0.12), "muzzle": Vector3(0.08, 0.04, 0.03),
		"tail_at": Vector3(0, 0.28, 0.2), "height": 0.44},
	"compact": {"body": Vector3(0.2, 0.2, 0.32), "body_y": 0.21, "head": Vector3(0.18, 0.16, 0.17), "head_at": Vector3(0, 0.34, -0.19),
		"leg": 0.11, "leg_w": 0.06, "hip_x": 0.06, "hip_z": Vector2(-0.11, 0.12), "muzzle": Vector3(0.08, 0.05, 0.04),
		"tail_at": Vector3(0, 0.24, 0.17), "height": 0.4},
	"sturdy": {"body": Vector3(0.3, 0.24, 0.56), "body_y": 0.35, "head": Vector3(0.22, 0.2, 0.2), "head_at": Vector3(0, 0.5, -0.34),
		"leg": 0.24, "leg_w": 0.08, "hip_x": 0.1, "hip_z": Vector2(-0.2, 0.22), "muzzle": Vector3(0.12, 0.09, 0.12),
		"tail_at": Vector3(0, 0.43, 0.3), "height": 0.6},
	# S5-8: a long, low shore creature; a sea bird (its front legs are its wings); a fat, soft moth.
	"sleek": {"body": Vector3(0.25, 0.19, 0.62), "body_y": 0.2, "head": Vector3(0.21, 0.16, 0.19), "head_at": Vector3(0, 0.3, -0.37),
		"leg": 0.12, "leg_w": 0.075, "hip_x": 0.09, "hip_z": Vector2(-0.2, 0.23), "muzzle": Vector3(0.13, 0.07, 0.06),
		"tail_at": Vector3(0, 0.21, 0.33), "height": 0.4},
	"bird": {"body": Vector3(0.21, 0.2, 0.33), "body_y": 0.29, "head": Vector3(0.16, 0.15, 0.17), "head_at": Vector3(0, 0.49, -0.18),
		"leg": 0.19, "leg_w": 0.04, "hip_x": 0.055, "hip_z": Vector2(0.03, 0.03), "muzzle": Vector3(0.05, 0.05, 0.11),
		"tail_at": Vector3(0, 0.3, 0.19), "height": 0.55, "wing_at": Vector3(0.1, 0.36, -0.08)},
	"moth": {"body": Vector3(0.15, 0.15, 0.3), "body_y": 0.26, "head": Vector3(0.16, 0.14, 0.13), "head_at": Vector3(0, 0.31, -0.2),
		"leg": 0.13, "leg_w": 0.028, "hip_x": 0.05, "hip_z": Vector2(-0.09, 0.03), "muzzle": Vector3(0.05, 0.03, 0.03),
		"tail_at": Vector3(0, 0.26, 0.17), "height": 0.45, "wing_at": Vector3(0.05, 0.33, -0.08)},
	# S8-8: stout and low, with a digger's shoulders.
	"digger": {"body": Vector3(0.32, 0.23, 0.44), "body_y": 0.21, "head": Vector3(0.2, 0.16, 0.2), "head_at": Vector3(0, 0.25, -0.3),
		"leg": 0.1, "leg_w": 0.085, "hip_x": 0.11, "hip_z": Vector2(-0.15, 0.14), "muzzle": Vector3(0.1, 0.07, 0.11),
		"tail_at": Vector3(0, 0.2, 0.23), "height": 0.4},
}
## How much of a box's shortest side its bevel takes.
const BEVEL := 0.28
## How long each segment of a tail is, and how many it has.
const TAILS := {"long": {"count": 3, "length": 0.12}, "bushy": {"count": 3, "length": 0.11},
	"short": {"count": 1, "length": 0.12}, "puff": {"count": 1, "length": 0.07},
	"rudder": {"count": 2, "length": 0.15}, "fan": {"count": 1, "length": 0.14}}

## The looks made so far: hash -> WeakRef of a Look, which lasts as long as some creature wears it.
static var _made := {}


## The meshes of one look, shared by every creature that has it.
class Look extends RefCounted:
	var body: ArrayMesh
	var head: ArrayMesh
	var eyes: ArrayMesh
	var ears: Array[ArrayMesh] = []       # left, right
	var ear_at: Array[Vector3] = []       # where each joins the head
	var thighs: Array[ArrayMesh] = []     # front, back
	var shins: Array[ArrayMesh] = []      # front, back (with the paw)
	var tail: Array[ArrayMesh] = []       # from the rump out
	var wings: Array[ArrayMesh] = []      # left, right (and for a moth the hind pair: left, right)


## This species' proportions (BUILDS).
static func build_of(species: PetSpecies) -> Dictionary:
	return BUILDS.get(species.build, BUILDS.slim)


## How long one tail segment of `species` is.
static func tail_length(species: PetSpecies) -> float:
	return float((TAILS.get(species.tail, TAILS.long) as Dictionary).length)


## The look of `species` in coat `coat`. Keep the result for as long as its meshes are used.
static func look(species: PetSpecies, coat: int) -> Look:
	var c := species.coat(coat)
	var key := hash([species.build, species.ears, species.tail, species.snout, species.feet, species.mane, species.wings,
		species.nose, species.horn_color, species.has_crystals, species.crystals, c.fur, c.chest, c.eyes])
	var kept: WeakRef = _made.get(key)
	var old: Look = kept.get_ref() if kept != null else null
	if old != null:
		return old
	var l := _make(species, c.fur, c.chest, c.eyes)
	_made[key] = weakref(l)
	return l


static func _make(species: PetSpecies, fur: Color, chest: Color, eyes: Color) -> Look:
	var l := Look.new()
	var b := build_of(species)
	l.body = mesh(_body(species, b, fur, chest))
	l.head = mesh(_head(species, b, fur, chest))
	var head: Vector3 = b.head
	var ex := head.x * 0.25
	l.eyes = mesh([
		box(Vector3(0.042, 0.046, 0.02), Vector3(-ex, 0, 0), eyes), box(Vector3(0.042, 0.046, 0.02), Vector3(ex, 0, 0), eyes),
		# A glint, high on the same side of both: it is what makes them look alive.
		box(Vector3(0.013, 0.013, 0.006), Vector3(-ex + 0.009, 0.01, -0.011), Color.WHITE),
		box(Vector3(0.013, 0.013, 0.006), Vector3(ex + 0.009, 0.01, -0.011), Color.WHITE)])
	for side: float in [-1.0, 1.0]:
		var ear := _ear(species, side, head, fur, chest)
		l.ears.append(mesh(ear.boxes))
		l.ear_at.append(ear.at)
	var leg: float = b.leg
	var w: float = b.leg_w
	var half := leg / 2.0
	for back: bool in [false, true]:
		var tw := w * (1.45 if back else 1.12)
		l.thighs.append(mesh([box(Vector3(tw * 0.85, half + 0.05, tw), Vector3(0, -half / 2.0 + 0.02, 0), fur)]))
		l.shins.append(mesh(_shin(species.feet, half, w, back, fur, chest)))
	l.tail = _tail(species.tail, fur, chest)
	if species.wings != "":
		for hind: bool in ([false, true] if species.wings == "moth" else [false]):
			for side: float in [-1.0, 1.0]:
				l.wings.append(mesh(_wing(species.wings, side, hind, fur, chest, species.horn_color)))
	return l


## One wing, stretched out sideways from where it joins the body.
static func _wing(kind: String, side: float, hind: bool, fur: Color, chest: Color, mark: Color) -> Array:
	if kind == "moth":
		if hind:
			return [box(Vector3(0.2, 0.014, 0.2), Vector3(side * 0.1, 0, 0.09), fur.lightened(0.12), Vector3(0, side * 0.5, 0)),
				box(Vector3(0.07, 0.018, 0.07), Vector3(side * 0.14, 0.002, 0.13), mark, Vector3(0, 0.785, 0))]
		return [box(Vector3(0.3, 0.016, 0.2), Vector3(side * 0.15, 0, -0.02), fur, Vector3(0, side * 0.3, 0)),
			box(Vector3(0.16, 0.017, 0.16), Vector3(side * 0.28, 0, -0.07), chest, Vector3(0, side * 0.5, 0)),
			box(Vector3(0.085, 0.022, 0.085), Vector3(side * 0.2, 0.002, -0.04), mark, Vector3(0, 0.785, 0))]
	return [box(Vector3(0.24, 0.035, 0.19), Vector3(side * 0.12, 0, 0.01), fur),
		box(Vector3(0.2, 0.026, 0.15), Vector3(side * 0.31, 0, 0.02), fur.darkened(0.08), Vector3(0, side * -0.18, 0)),
		box(Vector3(0.13, 0.02, 0.09), Vector3(side * 0.44, 0, 0.045), mark, Vector3(0, side * -0.35, 0)),
		box(Vector3(0.3, 0.018, 0.06), Vector3(side * 0.2, -0.006, 0.12), chest, Vector3(0, side * -0.1, 0))]


static func _body(species: PetSpecies, b: Dictionary, fur: Color, chest: Color) -> Array:
	var s: Vector3 = b.body
	var out := [
		box(Vector3(s.x * 0.96, s.y * 0.94, s.z), Vector3.ZERO, fur),
		box(Vector3(s.x * 1.08, s.y * 1.08, s.z * 0.46), Vector3(0, 0.0, s.z * 0.24), fur),          # haunches
		box(Vector3(s.x * 1.02, s.y * 1.04, s.z * 0.4), Vector3(0, 0.008, -s.z * 0.27), fur),        # shoulders
		box(Vector3(s.x * 0.66, 0.05, s.z * 0.8), Vector3(0, -s.y * 0.47, 0), chest),                # belly
		box(Vector3(s.x * 0.7, s.y * 0.72, 0.07), Vector3(0, -s.y * 0.06, -s.z * 0.48), chest),      # chest
		# The neck, up to the head.
		box(Vector3(s.x * 0.56, s.y * 0.8, s.z * 0.3), Vector3(0, s.y * 0.38, -s.z * 0.42), fur, Vector3(-0.35, 0, 0))]
	if species.mane:
		# A fluffy ruff over the shoulders and up the neck, in tufts.
		out.append(box(Vector3(s.x * 1.2, s.y * 1.1, s.z * 0.3), Vector3(0, 0.03, -s.z * 0.3), chest))
		out.append(box(Vector3(s.x * 0.92, s.y * 0.9, s.z * 0.22), Vector3(0, s.y * 0.42, -s.z * 0.38), chest, Vector3(-0.35, 0, 0)))
		for i in 3:
			out.append(box(Vector3(s.x * 0.34, 0.08, 0.1), Vector3(0, s.y * 0.6 - i * 0.012, -s.z * 0.22 + i * 0.11), chest, Vector3(0.35, 0, 0)))
	if species.has_crystals:
		for c: Array in [[Vector3(0, 0.58, -0.2), 0.13, 0.25], [Vector3(-0.22, 0.52, 0.02), 0.1, 0.1], [Vector3(0.2, 0.55, 0.12), 0.15, -0.15], [Vector3(-0.08, 0.56, 0.3), 0.11, -0.35]]:
			out.append(box(Vector3(0.05, c[1], 0.05), (c[0] as Vector3) * s + Vector3(0, float(c[1]) * 0.3, 0), species.crystals, Vector3(c[2], 0.6, -(c[0] as Vector3).x * 1.6)))
	if species.build == "round":
		# Moss on its back, in soft lumps.
		for at: Vector3 in [Vector3(0, 0.5, -0.12), Vector3(-0.2, 0.47, 0.12), Vector3(0.21, 0.48, 0.08), Vector3(0.02, 0.5, 0.3)]:
			out.append(box(Vector3(s.x * 0.44, 0.08, s.z * 0.34), at * s + Vector3(0, 0.02, 0), chest))
	return out


static func _head(species: PetSpecies, b: Dictionary, fur: Color, chest: Color) -> Array:
	var h: Vector3 = b.head
	var m: Vector3 = b.muzzle
	var out := [
		box(h, Vector3.ZERO, fur),
		box(Vector3(h.x * 1.1, h.y * 0.52, h.z * 0.62), Vector3(0, -h.y * 0.17, 0.0), fur)]  # cheeks
	var y := -h.y * 0.22
	var front := -h.z / 2.0
	match species.snout:
		"long":
			# A dog's: a long muzzle with a dark lip line and a jaw under it.
			out.append(box(Vector3(m.x, m.y * 0.75, m.z + 0.03), Vector3(0, y + 0.012, front - m.z / 2.0 + 0.012), chest))
			out.append(box(Vector3(m.x * 0.8, m.y * 0.4, m.z), Vector3(0, y - m.y * 0.36, front - m.z / 2.0 + 0.025), chest))
			out.append(box(Vector3(0.05, 0.04, 0.035), Vector3(0, y + m.y * 0.38, front - m.z), species.nose))
		"narrow":
			# A goat's: long and narrowing, with a little beard.
			out.append(box(Vector3(m.x * 0.95, m.y * 0.95, m.z * 0.75), Vector3(0, y + 0.01, front - m.z * 0.3), fur))
			out.append(box(Vector3(m.x * 0.74, m.y * 0.74, m.z * 0.6), Vector3(0, y, front - m.z * 0.68), chest))
			out.append(box(Vector3(0.045, 0.022, 0.02), Vector3(0, y + m.y * 0.22, front - m.z * 0.98), species.nose))
			out.append(box(Vector3(0.04, 0.09, 0.035), Vector3(0, y - m.y * 0.72, front - m.z * 0.45), chest, Vector3(0.2, 0, 0)))
		"soft":
			# A hopper's: two round cheeks at the front and a tiny nose.
			for side: float in [-1.0, 1.0]:
				out.append(box(Vector3(m.x * 0.62, m.y * 1.2, 0.05), Vector3(side * m.x * 0.27, y, front - 0.012), chest))
			out.append(box(Vector3(0.028, 0.02, 0.02), Vector3(0, y + m.y * 0.55, front - 0.035), species.nose))
		"button":
			# A moss puff's: hardly any, a round button of a nose in a pale face.
			out.append(box(Vector3(h.x * 0.62, h.y * 0.4, 0.03), Vector3(0, y + 0.012, front - 0.005), chest))
			out.append(box(Vector3(0.05, 0.036, 0.03), Vector3(0, y + 0.03, front - 0.022), species.nose))
		"whiskers":
			# A shore creature's: a broad pale muzzle with long whiskers.
			out.append(box(Vector3(m.x * 1.1, m.y, m.z + 0.02), Vector3(0, y, front - m.z / 2.0 + 0.02), chest))
			out.append(box(Vector3(0.055, 0.032, 0.025), Vector3(0, y + m.y * 0.42, front - m.z + 0.004), species.nose))
			for side: float in [-1.0, 1.0]:
				for i in 2:
					out.append(box(Vector3(0.12, 0.007, 0.007), Vector3(side * (m.x * 0.5 + 0.05), y - 0.008 + i * 0.026, front - m.z * 0.55), Color.WHITE, Vector3(0, side * 0.3, side * (i * 0.32 - 0.12))))
		"beak":
			# A sea bird's: straight, hooked at the tip.
			out.append(box(Vector3(m.x, m.y * 0.8, m.z), Vector3(0, y + 0.02, front - m.z / 2.0 + 0.015), species.nose))
			out.append(box(Vector3(m.x * 0.7, m.y * 0.9, 0.03), Vector3(0, y + 0.008, front - m.z + 0.012), species.nose.darkened(0.15)))
			out.append(box(Vector3(h.x * 0.9, h.y * 0.4, 0.03), Vector3(0, y - 0.01, front + 0.01), chest))
		"fuzzy":
			# A moth's: a soft ruff and no more.
			out.append(box(Vector3(h.x * 0.9, h.y * 0.42, 0.05), Vector3(0, -h.y * 0.34, front + 0.012), chest))
		_:
			# A cat's: short and pale, a small nose over it.
			out.append(box(Vector3(m.x, m.y, m.z + 0.03), Vector3(0, y, front - m.z / 2.0 + 0.02), chest))
			out.append(box(Vector3(m.x * 0.6, 0.03, 0.04), Vector3(0, y - m.y * 0.55, front - 0.004), chest))
			out.append(box(Vector3(0.032, 0.024, 0.02), Vector3(0, y + m.y * 0.44, front - m.z + 0.003), species.nose))
	if species.ears == "antlers":
		# S7-0: a reindeer's: up and out, with three points each.
		for side: float in [-1.0, 1.0]:
			var at := Vector3(side * h.x * 0.27, h.y / 2.0, 0.03)
			var c := species.horn_color
			out.append(box(Vector3(0.026, 0.14, 0.026), at + Vector3(side * 0.025, 0.06, 0.01), c, Vector3(0.25, 0, side * -0.4)))
			out.append(box(Vector3(0.024, 0.15, 0.024), at + Vector3(side * 0.07, 0.18, 0.03), c, Vector3(0.1, 0, side * -0.25)))
			out.append(box(Vector3(0.02, 0.09, 0.02), at + Vector3(side * 0.035, 0.1, -0.03), c, Vector3(-0.9, 0, 0)))
			out.append(box(Vector3(0.02, 0.09, 0.02), at + Vector3(side * 0.115, 0.17, 0.02), c, Vector3(0, 0, side * -0.95)))
			out.append(box(Vector3(0.02, 0.08, 0.02), at + Vector3(side * 0.05, 0.25, 0.03), c, Vector3(0, 0, side * 0.5)))
	if species.ears == "horns":
		# Short horns curving back.
		for side: float in [-1.0, 1.0]:
			var at := Vector3(side * h.x * 0.29, h.y / 2.0, 0.01)
			out.append(box(Vector3(0.042, 0.09, 0.042), at + Vector3(0, 0.03, 0.01), species.horn_color, Vector3(0.45, 0, 0)))
			out.append(box(Vector3(0.036, 0.08, 0.036), at + Vector3(0, 0.085, 0.045), species.horn_color, Vector3(0.95, 0, 0)))
			out.append(box(Vector3(0.026, 0.06, 0.026), at + Vector3(0, 0.112, 0.095), species.horn_color, Vector3(1.45, 0, 0)))
	return out


## One ear: {boxes (about where it joins the head), at (that place, from the head's middle)}.
static func _ear(species: PetSpecies, side: float, head: Vector3, fur: Color, chest: Color) -> Dictionary:
	var top := head.y / 2.0
	var x := side * head.x * 0.25
	var inner := chest.lerp(species.nose, 0.45)
	match species.ears:
		"floppy":
			# Folded over at the top and hanging down beside the head.
			return {"at": Vector3(x * 1.9, top - 0.02, 0.01), "boxes": [
				box(Vector3(0.05, 0.035, 0.075), Vector3(side * 0.008, 0, 0), fur),
				box(Vector3(0.034, 0.13, 0.08), Vector3(side * 0.026, -0.065, -0.005), fur.darkened(0.12), Vector3(0, 0, side * 0.16))]}
		"round":
			return {"at": Vector3(x * 1.5, top - 0.01, 0.0), "boxes": [
				box(Vector3(0.075, 0.07, 0.035), Vector3(0, 0.025, 0), fur), box(Vector3(0.042, 0.038, 0.012), Vector3(0, 0.025, -0.016), inner)]}
		"long":
			# Tall, upright and leaning out a little.
			return {"at": Vector3(x * 1.1, top - 0.02, 0.02), "boxes": [
				box(Vector3(0.05, 0.13, 0.03), Vector3(0, 0.06, 0), fur, Vector3(0, 0, side * -0.08)),
				box(Vector3(0.042, 0.11, 0.026), Vector3(side * 0.012, 0.155, 0.004), fur, Vector3(0, 0, side * -0.14)),
				box(Vector3(0.024, 0.16, 0.01), Vector3(side * 0.006, 0.1, -0.014), inner, Vector3(0, 0, side * -0.1))]}
		"crest":
			# Two short feathers swept back from the crown.
			return {"at": Vector3(side * 0.022, top - 0.01, 0.02), "boxes": [
				box(Vector3(0.026, 0.028, 0.12), Vector3(0, 0.016, 0.05), species.horn_color, Vector3(0.5, 0, 0))]}
		"feelers":
			# A moth's: thin, with a feathery comb.
			return {"at": Vector3(x * 0.9, top - 0.005, -0.03), "boxes": [
				box(Vector3(0.012, 0.15, 0.012), Vector3(side * 0.025, 0.07, -0.02), chest, Vector3(-0.35, 0, side * -0.4)),
				box(Vector3(0.055, 0.075, 0.01), Vector3(side * 0.04, 0.105, -0.035), chest, Vector3(-0.35, 0, side * -0.4))]}
		"horns", "antlers":
			# (They are part of the head.) A small ear poking out sideways under each.
			return {"at": Vector3(side * head.x * 0.46, top - 0.05, 0.02), "boxes": [
				box(Vector3(0.09, 0.034, 0.045), Vector3(side * 0.04, -0.008, 0), fur, Vector3(0, 0, side * -0.3)),
				box(Vector3(0.055, 0.012, 0.028), Vector3(side * 0.045, -0.012, -0.014), inner, Vector3(0, 0, side * -0.3))]}
	# Pointed: narrowing in two steps, pink inside.
	return {"at": Vector3(x * 1.35, top - 0.012, 0.0), "boxes": [
		box(Vector3(0.078, 0.05, 0.038), Vector3(0, 0.02, 0), fur), box(Vector3(0.048, 0.05, 0.032), Vector3(0, 0.052, 0.002), fur),
		box(Vector3(0.036, 0.045, 0.01), Vector3(0, 0.026, -0.017), inner)]}


## The lower half of a leg (from the knee down, `half` long) with its foot.
static func _shin(feet: String, half: float, w: float, back: bool, fur: Color, chest: Color) -> Array:
	var out := [box(Vector3(w * 0.86, half + 0.02, w * 0.9), Vector3(0, -half / 2.0 + 0.01, 0), fur)]
	match feet:
		"hooves":
			out.append(box(Vector3(w * 1.02, 0.045, w * 1.1), Vector3(0, -half + 0.022, -0.004), chest.darkened(0.7)))
		"webbed":
			out.append(box(Vector3(w * 1.75, 0.026, w * 1.9), Vector3(0, -half + 0.013, -w * 0.4), chest.darkened(0.35) if w > 0.05 else Color("#e39a4a")))
		"claws":
			# Broad front paws to dig with, three pale claws on each.
			var broad := w * (1.2 if back else 1.6)
			out.append(box(Vector3(broad, 0.045, w * 1.4), Vector3(0, -half + 0.022, -w * 0.2), fur.lightened(0.15)))
			for k in ([] if back else [-1, 0, 1]):
				out.append(box(Vector3(w * 0.3, 0.03, w * 0.7), Vector3(k * w * 0.5, -half + 0.017, -w * 1.1), chest.lightened(0.3)))
		"big":
			# Long hind feet to bound with, small front paws.
			var l := w * (2.1 if back else 1.25)
			out.append(box(Vector3(w * 1.05, 0.038, l), Vector3(0, -half + 0.019, w * 0.5 - l / 2.0), chest))
		_:
			out.append(box(Vector3(w * 1.14, 0.042, w * 1.4), Vector3(0, -half + 0.021, -w * 0.18), chest))
	return out


## The tail's segments, each reaching back (+z) from where it joins the one before.
static func _tail(kind: String, fur: Color, chest: Color) -> Array[ArrayMesh]:
	var out: Array[ArrayMesh] = []
	match kind:
		"short":
			out.append(mesh([box(Vector3(0.065, 0.06, 0.16), Vector3(0, 0, 0.05), fur), box(Vector3(0.045, 0.03, 0.1), Vector3(0, -0.02, 0.06), chest)]))
		"bushy":
			for i in 3:
				var w: float = [0.085, 0.125, 0.09][i]
				out.append(mesh([box(Vector3(w, w, 0.18), Vector3(0, 0, 0.055), chest if i == 2 else fur)]))
		"rudder":
			for i in 2:
				out.append(mesh([box(Vector3(0.13 - i * 0.035, 0.05 - i * 0.012, 0.2), Vector3(0, 0, 0.07), fur if i == 0 else fur.darkened(0.12))]))
		"fan":
			out.append(mesh([box(Vector3(0.1, 0.03, 0.17), Vector3(0, 0, 0.06), chest), box(Vector3(0.05, 0.028, 0.15), Vector3(-0.05, 0, 0.065), chest, Vector3(0, -0.3, 0)),
				box(Vector3(0.05, 0.028, 0.15), Vector3(0.05, 0, 0.065), chest, Vector3(0, 0.3, 0))]))
		"puff":
			out.append(mesh([box(Vector3(0.11, 0.11, 0.1), Vector3(0, 0, 0.03), chest)]))
		_:
			for i in 3:
				var w := 0.055 - i * 0.004
				out.append(mesh([box(Vector3(w, w, 0.15), Vector3(0, 0, 0.06), fur)]))
	return out


## One bevelled box for mesh(): its size, middle, colour, and turn about its middle (radians).
static func box(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO) -> Dictionary:
	return {"size": size, "at": at, "color": color, "turn": turn}


## The boxes (from box()) as one mesh, coloured by its vertices. (Main thread only.)
static func mesh(boxes: Array) -> ArrayMesh:
	_make_pattern(boxes.size())
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for b: Dictionary in boxes:
		_add_box(b, verts, normals)
		var from := colors.size()
		colors.resize(verts.size())
		for i in range(from, colors.size()):
			colors[i] = b.color
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = _order.slice(0, boxes.size() * _box_order.size())
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


## What every box has in common, worked out once. Its corners in three groups, by the axis they stand full
## out on (the other two are cut in): so each group is one stretch of these signs, which the engine does fast.
static var _corner_signs: Array[PackedVector3Array] = []
static var _corner_normals: Array[PackedVector3Array] = []
static var _box_order := PackedInt32Array()  # its triangles, as places in the groups one after another
static var _order := PackedInt32Array()      # the same for many boxes in a row


static func _add_box(b: Dictionary, verts: PackedVector3Array, normals: PackedVector3Array) -> void:
	var half: Vector3 = b.size / 2.0
	var cut: float = minf(minf(half.x, minf(half.y, half.z)) * 2.0 * BEVEL, b.get("cut", INF))  # ("cut": at most this much, in metres)
	var basis := Basis.from_euler(b.turn)
	var turn := Transform3D(basis, Vector3.ZERO)
	for axis in 3:
		var reach := half - Vector3.ONE * cut
		reach[axis] = half[axis]
		verts.append_array(Transform3D(basis * Basis.from_scale(reach), b.at) * _corner_signs[axis])
		normals.append_array(turn * _corner_normals[axis])


## Makes the pattern of one box, and the order of the triangles for at least `count` of them.
static func _make_pattern(count: int) -> void:
	if _corner_signs.is_empty():
		# A box with its edges and corners cut off: 6 faces, 12 edges and 8 corners, each a list of [axis, signs].
		var faces: Array[Array] = []
		for axis in 3:
			var u := (axis + 1) % 3
			var v := (axis + 2) % 3
			for s: float in [-1.0, 1.0]:
				faces.append([Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)].map(
					func(c: Vector2) -> Array: return [axis, _signs(axis, s, u, c.x, v, c.y)]))
				for t: float in [-1.0, 1.0]:  # the edge between this axis' face and the next one's
					faces.append([[axis, _signs(axis, s, u, t, v, -1.0)], [axis, _signs(axis, s, u, t, v, 1.0)],
						[u, _signs(axis, s, u, t, v, 1.0)], [u, _signs(axis, s, u, t, v, -1.0)]])
		for i in 8:
			var corner := Vector3(1 if i & 4 else -1, 1 if i & 2 else -1, 1 if i & 1 else -1)
			faces.append([[0, corner], [1, corner], [2, corner]])
		var signs: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
		var normals: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
		var places: Array[Vector2i] = []  # (group, place in it) of every triangle corner
		for face in faces:
			var points := face.map(func(c: Array) -> Vector3: return _corner(c[0], c[1]))
			var n: Vector3 = (points[2] - points[0]).cross(points[1] - points[0]).normalized()
			var order: Array = [0, 1, 2, 0, 2, 3] if face.size() == 4 else [0, 1, 2]
			if n.dot(points[0]) < 0.0:  # Godot draws a triangle from the side it goes clockwise on
				n = -n
				order.reverse()
			var at: Array[Vector2i] = []
			for c: Array in face:
				at.append(Vector2i(c[0], signs[c[0]].size()))
				signs[c[0]].append(c[1])
				normals[c[0]].append(n)
			for i: int in order:
				places.append(at[i])
		for p in places:
			_box_order.append(p.y + (signs[0].size() if p.x > 0 else 0) + (signs[1].size() if p.x > 1 else 0))
		_corner_normals = normals
		_corner_signs = signs
	var size := _corner_signs[0].size() + _corner_signs[1].size() + _corner_signs[2].size()
	for i in range(_order.size() / _box_order.size(), count):
		for k in _box_order:
			_order.append(i * size + k)


static func _signs(a: int, sa: float, u: int, su: float, v: int, sv: float) -> Vector3:
	var out := Vector3.ZERO
	out[a] = sa
	out[u] = su
	out[v] = sv
	return out


## Where the corner towards `signs` on the face across `axis` is, on a box 2 wide with 0.5 cut off.
static func _corner(axis: int, signs: Vector3) -> Vector3:
	var p := signs * 0.5
	p[axis] = signs[axis]
	return p
