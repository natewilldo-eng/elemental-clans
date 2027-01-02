class_name PetShape
extends RefCounted
## S5-7: the parts a creature is drawn with, built in code from its PetSpecies (data/pets): a body, a
## head, a pair of eyes, two ears, four legs with knees and a tail in segments. Every part is one mesh of
## soft, rounded shapes (S9-2: SoftShape) with its colours in the vertices, so a creature is few draws, and creatures of the same
## kind and coat share their meshes. `box` and `mesh` here make bevelled boxes, for things. PetAnimator moves the parts; PetBody owns them.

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
	# S25-4: big enough to ride: a great body, a hump at the shoulders and thick legs.
	"shaggy": {"body": Vector3(0.36, 0.32, 0.6), "body_y": 0.41, "head": Vector3(0.24, 0.22, 0.2), "head_at": Vector3(0, 0.46, -0.44),
		"leg": 0.27, "leg_w": 0.12, "hip_x": 0.115, "hip_z": Vector2(-0.19, 0.22), "muzzle": Vector3(0.16, 0.11, 0.09),
		"tail_at": Vector3(0, 0.46, 0.31), "height": 0.62},
	# S27-4: long, thin legs, a slim body and a long neck; it carries two.
	"stilts": {"body": Vector3(0.25, 0.25, 0.58), "body_y": 0.62, "head": Vector3(0.17, 0.16, 0.19), "head_at": Vector3(0, 0.95, -0.6),
		"leg": 0.53, "leg_w": 0.062, "hip_x": 0.08, "hip_z": Vector2(-0.19, 0.2), "muzzle": Vector3(0.1, 0.075, 0.1),
		"tail_at": Vector3(0, 0.67, 0.29), "height": 1.05},
	# S28-5: long and low, with a broad head, and legs that stand out to the sides.
	"newt": {"body": Vector3(0.24, 0.17, 0.6), "body_y": 0.21, "head": Vector3(0.3, 0.17, 0.25), "head_at": Vector3(0, 0.25, -0.41),
		"leg": 0.15, "leg_w": 0.062, "hip_x": 0.145, "hip_z": Vector2(-0.19, 0.2), "muzzle": Vector3(0.2, 0.06, 0.05),
		"tail_at": Vector3(0, 0.215, 0.29), "height": 0.4},
	# S24-4: a calf of a small whale: all head and belly, with no legs to speak of (PetAnimator hides them).
	"whale": {"body": Vector3(0.36, 0.3, 0.56), "body_y": 0.2, "head": Vector3(0.34, 0.27, 0.3), "head_at": Vector3(0, 0.22, -0.25),
		"leg": 0.05, "leg_w": 0.05, "hip_x": 0.08, "hip_z": Vector2(-0.1, 0.1), "muzzle": Vector3(0.2, 0.08, 0.05),
		"tail_at": Vector3(0, 0.21, 0.24), "height": 0.4, "wing_at": Vector3(0.16, 0.13, -0.1)},
}
## How much of a box's shortest side its bevel takes.
const BEVEL := 0.28
## How long each segment of a tail is, and how many it has.
const TAILS := {"long": {"count": 3, "length": 0.12}, "bushy": {"count": 3, "length": 0.11},
	"short": {"count": 1, "length": 0.12}, "puff": {"count": 1, "length": 0.07},
	"rudder": {"count": 2, "length": 0.15}, "fan": {"count": 1, "length": 0.14}, "fluke": {"count": 2, "length": 0.17}, "fin": {"count": 3, "length": 0.16}}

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
		species.nose, species.horn_color, species.has_crystals, species.crystals, species.glow_color, c.fur, c.chest, c.eyes])
	var kept: WeakRef = _made.get(key)
	var old: Look = kept.get_ref() if kept != null else null
	if old != null:
		return old
	var l := _make(species, c.fur, c.chest, c.eyes)
	_made[key] = weakref(l)
	return l


## S9-2: a creature is made of SoftShape's rounded shapes, as people are. One of them, `size` over all.
static func _soft(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO, kind := SoftShape.BALL, top := 1.0, bottom := 1.0, bend := 0.0) -> Dictionary:
	return SoftShape.shape(size, at, color, turn, kind, top, bottom, bend)


## The same lying along z: `front` and `back` are how wide its ends are, and `bend` lifts both.
static func _long(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO, kind := SoftShape.PILL, front := 1.0, back := 1.0, bend := 0.0) -> Dictionary:
	var s := SoftShape.shape(Vector3(size.x, size.z, size.y), at, color, Vector3.ZERO, kind, front, back, bend)
	s.basis = Basis.from_euler(turn) * Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0))
	return s


## Made more finely than its size asks for: what is looked at most.
static func _fine(s: Dictionary, detail := 3) -> Dictionary:
	s["detail"] = detail
	return s


## The skull: rounder and a little larger than the head's box (BUILDS).
const SKULL := Vector2(0.88, 0.92)


static func _skull(b: Dictionary) -> Vector3:
	return (b.head as Vector3) * Vector3(1.14, 1.16, 1.12)


## How high the top of the skull is, `x` from its middle.
static func _crown(b: Dictionary, x: float) -> float:
	var h := _skull(b)
	return h.y / 2.0 * pow(maxf(1.0 - pow(absf(x) / h.x * 2.0, 2.0 / SKULL.x), 0.0), SKULL.x / 2.0)


static func _make(species: PetSpecies, fur: Color, chest: Color, eyes: Color) -> Look:
	var l := Look.new()
	var b := build_of(species)
	l.body = SoftShape.mesh(_body(species, b, fur, chest))
	l.head = SoftShape.mesh(_head(species, b, fur, chest))
	l.eyes = SoftShape.mesh(_eyes(b, fur, eyes))
	for side: float in [-1.0, 1.0]:
		var ear := _ear(species, side, b, fur, chest)
		l.ears.append(SoftShape.mesh(ear.shapes))
		l.ear_at.append(ear.at)
	var leg: float = b.leg
	var w: float = b.leg_w
	var half := leg / 2.0
	for back: bool in [false, true]:
		var tw := w * (1.7 if back else 1.25)
		l.thighs.append(SoftShape.mesh([_soft(Vector3(tw * 0.9, half + 0.1, tw * 1.12), Vector3(0, -half / 2.0 + 0.025, 0), fur, Vector3.ZERO, SoftShape.PILL, 1.0, 0.7)]))
		l.shins.append(SoftShape.mesh(_shin(species.feet, half, w, back, fur, chest)))
	l.tail = _tail(species.tail, fur, chest)
	if species.wings != "":
		for hind: bool in ([false, true] if species.wings == "moth" else [false]):
			for side: float in [-1.0, 1.0]:
				l.wings.append(SoftShape.mesh(_wing(species.wings, side, hind, fur, chest, species.horn_color)))
	return l


## Large, bright and a little turned out: a dark rim, the coloured part, the pupil, and two glints. About where
## PetAnimator hangs them.
static func _eyes(b: Dictionary, fur: Color, color: Color) -> Array:
	var h: Vector3 = b.head
	var wide := maxf(h.x * 0.25, 0.045)
	var x := h.x * 0.27
	var z := h.z / 2.0 - 0.003 - SoftShape.front(_skull(b), SKULL, x, h.y * 0.15)
	var iris := color.lerp(Color(0.62, 0.4, 0.2), 0.45) if color.get_luminance() < 0.2 else color.lightened(0.1)
	var out := []
	for side: float in [-1.0, 1.0]:
		var turn := Vector3(0.05, side * -0.42, 0)
		var toward := Basis.from_euler(turn) * Vector3(0, 0, -1)
		var at := Vector3(side * x, 0, z)
		for part: Array in [[1.14, 0.0, fur.darkened(0.6)], [1.0, 0.055, iris], [0.7, 0.105, Color(0.04, 0.035, 0.05)]]:
			var s := _soft(Vector3(wide * part[0], wide * 1.16 * part[0], wide * 0.32), at + toward * wide * float(part[1]), part[2], turn)
			s["detail"] = SoftShape.FINEST
			out.append(s)
		# The glints, high on the same side of both and small below: they are what makes them look alive.
		var over := at + toward * wide * 0.23
		out.append(_soft(Vector3(wide * 0.3, wide * 0.34, wide * 0.1), over + Vector3(wide * 0.13, wide * 0.24, 0), Color.WHITE, turn))
		out.append(_soft(Vector3(wide * 0.15, wide * 0.15, wide * 0.1), over + Vector3(-wide * 0.13, -wide * 0.2, 0), Color(1, 1, 1).darkened(0.12), turn))
	return out


## One wing, stretched out sideways from where it joins the body.
static func _wing(kind: String, side: float, hind: bool, fur: Color, chest: Color, mark: Color) -> Array:
	if kind == "flipper":
		return [_soft(Vector3(0.27, 0.035, 0.13), Vector3(side * 0.11, 0, 0.02), fur, Vector3(0, side * -0.45, 0)),
			_soft(Vector3(0.24, 0.022, 0.1), Vector3(side * 0.11, -0.012, 0.022), chest, Vector3(0, side * -0.45, 0))]
	if kind == "moth":
		if hind:
			return [_soft(Vector3(0.24, 0.016, 0.24), Vector3(side * 0.11, 0, 0.1), fur.lightened(0.12)),
				_soft(Vector3(0.1, 0.022, 0.1), Vector3(side * 0.14, 0.002, 0.13), mark), _soft(Vector3(0.045, 0.028, 0.045), Vector3(side * 0.14, 0.002, 0.13), fur.darkened(0.35))]
		return [_soft(Vector3(0.38, 0.018, 0.23), Vector3(side * 0.18, 0, -0.03), fur, Vector3(0, side * 0.3, 0), SoftShape.CUSHION),
			_soft(Vector3(0.2, 0.02, 0.19), Vector3(side * 0.29, 0, -0.07), chest, Vector3(0, side * 0.4, 0)),
			_soft(Vector3(0.11, 0.026, 0.11), Vector3(side * 0.2, 0.002, -0.04), mark), _soft(Vector3(0.05, 0.032, 0.05), Vector3(side * 0.2, 0.002, -0.04), fur.darkened(0.35))]
	return [_soft(Vector3(0.3, 0.045, 0.2), Vector3(side * 0.13, 0, 0.01), fur),
		_soft(Vector3(0.26, 0.032, 0.16), Vector3(side * 0.31, 0, 0.02), fur.darkened(0.08), Vector3(0, side * -0.18, 0)),
		_soft(Vector3(0.18, 0.024, 0.1), Vector3(side * 0.43, 0, 0.045), mark, Vector3(0, side * -0.35, 0)),
		_soft(Vector3(0.36, 0.022, 0.08), Vector3(side * 0.2, -0.008, 0.11), chest, Vector3(0, side * -0.1, 0))]


static func _body(species: PetSpecies, b: Dictionary, fur: Color, chest: Color) -> Array:
	var s: Vector3 = b.body
	if species.build == "whale":
		var w := [_fine(_long(Vector3(s.x, s.y, s.z * 1.1), Vector3(0, 0, 0.02), fur, Vector3.ZERO, SoftShape.BALL, 1.0, 0.62)),
			_fine(_long(Vector3(s.x * 0.9, s.y * 0.8, s.z * 0.96), Vector3(0, -s.y * 0.15, -0.02), chest, Vector3.ZERO, SoftShape.BALL, 1.0, 0.7)),
			_long(Vector3(0.035, 0.09, 0.13), Vector3(0, s.y * 0.5, 0.1), fur.darkened(0.08), Vector3(-0.5, 0, 0), SoftShape.BALL, 0.5, 1.0)]
		for i in 10:  # spots that shine, along its sides
			var side := -1.0 if i % 2 == 0 else 1.0
			var k := i / 2
			var z := (k - 1.8) * s.z * 0.17
			w.append(_soft(Vector3.ONE * (0.036 - 0.004 * (k % 2)), Vector3(side * s.x * (0.49 - 0.02 * absf(k - 1.5)) * sqrt(maxf(1.0 - pow(z / (s.z * 0.56), 2.0), 0.1)), s.y * (0.1 + 0.07 * (k % 2)), z), species.glow_color))
		return w
	var out := [
		_fine(_long(Vector3(s.x * 1.04, s.y * 1.12, s.z * 1.1), Vector3.ZERO, fur, Vector3.ZERO, SoftShape.PILL, 0.96, 1.0)),
		_fine(_soft(Vector3(s.x * 1.12, s.y * 1.18, s.z * 0.66), Vector3(0, 0.0, s.z * 0.24), fur)),           # haunches
		_fine(_soft(Vector3(s.x * 1.07, s.y * 1.17, s.z * 0.62), Vector3(0, 0.004, -s.z * 0.22), fur)),       # shoulders
		_long(Vector3(s.x * 0.74, s.y * 0.5, s.z * 0.84), Vector3(0, -s.y * 0.38, 0), chest),                 # belly
		_soft(Vector3(s.x * 0.76, s.y * 0.98, s.z * 0.34), Vector3(0, -s.y * 0.05, -s.z * 0.39), chest),      # chest
		# The neck, up to the head.
		_soft(Vector3(s.x * 0.66, s.y * 0.86, s.z * 0.36), Vector3(0, s.y * 0.32, -s.z * 0.42), fur, Vector3(-0.35, 0, 0), SoftShape.PILL)]
	if species.mane:
		# A fluffy ruff over the shoulders and up the neck, in tufts.
		out.append(_fine(_soft(Vector3(s.x * 1.2, s.y * 1.24, s.z * 0.36), Vector3(0, 0.03, -s.z * 0.3), chest)))
		out.append(_soft(Vector3(s.x * 0.9, s.y * 1.05, s.z * 0.3), Vector3(0, s.y * 0.42, -s.z * 0.38), chest, Vector3(-0.35, 0, 0)))
		for i in 7:
			var a := (i - 3) * 0.62
			out.append(_soft(Vector3(s.x * 0.36, s.y * 0.6, s.z * 0.17), Vector3(sin(a) * s.x * 0.5, 0.03 + cos(a) * s.y * 0.5, -s.z * 0.2), chest.darkened(0.03 * (i % 2)), Vector3(0.5, 0, -a)))
	if species.build == "stilts":
		# The long neck, with a pale front and bands round it, and a pattern of pale drops along its sides.
		for i in 6:
			var k := i / 5.0
			var at := Vector3(0, lerpf(s.y * 0.28, 0.27, k), lerpf(-s.z * 0.38, -0.56, k))
			var w := lerpf(0.15, 0.09, k)
			out.append(_fine(_soft(Vector3(w, 0.17, w * 1.1), at, fur if i % 2 == 0 else fur.lerp(chest, 0.3), Vector3(-0.85, 0, 0), SoftShape.PILL)))
			out.append(_soft(Vector3(w * 0.7, 0.15, w * 0.7), at + Vector3(0, -w * 0.22, -w * 0.2), chest, Vector3(-0.85, 0, 0), SoftShape.PILL))
			out.append(_soft(Vector3(0.03, 0.09, 0.05), at + Vector3(0, w * 0.5, w * 0.35), species.horn_color.darkened(0.05 * (i % 2)), Vector3(0.5, 0, 0), SoftShape.BALL, 0.6, 1.0))
		for i in 8:
			var side := -1.0 if i % 2 == 0 else 1.0
			var k := i / 2
			out.append(_soft(Vector3(0.03, 0.07 - 0.008 * k, 0.05), Vector3(side * s.x * 0.53, s.y * (0.16 - 0.12 * (k % 2)), (k - 1.2) * s.z * 0.2), chest, Vector3.ZERO, SoftShape.BALL, 0.5, 1.0))
	if species.build == "newt":
		# A low crest down its back, and two rows of spots that shine.
		for i in 7:
			out.append(_soft(Vector3(0.026, 0.075 - 0.006 * absf(i - 2.0), 0.1), Vector3(0, s.y * 0.52, (i - 3) * s.z * 0.14), fur.lerp(species.glow_color, 0.35), Vector3(-0.35, 0, 0)))
		for i in 12:
			var side := -1.0 if i % 2 == 0 else 1.0
			var k := i / 2
			out.append(_soft(Vector3.ONE * (0.04 - 0.006 * (k % 2)), Vector3(side * s.x * (0.47 + 0.03 * (k % 2)), s.y * (0.3 - 0.16 * (k % 2)), (k - 2.5) * s.z * 0.15), species.glow_color))
	if species.build == "shaggy":
		# Long hair hanging down its sides, in locks of two lengths, and a hump.
		out.append(_fine(_soft(Vector3(s.x * 0.86, s.y * 0.5, s.z * 0.5), Vector3(0, s.y * 0.38, -s.z * 0.24), fur.darkened(0.04))))
		for i in 18:
			var side := -1.0 if i % 2 == 0 else 1.0
			var k := i / 2
			var long := 0.2 + 0.05 * (k % 2) + 0.02 * (k % 3)
			out.append(_soft(Vector3(0.05, long, 0.1), Vector3(side * s.x * (0.52 - 0.02 * (k % 2)), -s.y * 0.3 - long * 0.18, (k - 4) * s.z * 0.115), fur.darkened(0.05 + 0.05 * (k % 3)), Vector3(0.08 * (k % 3 - 1), 0, side * 0.12), SoftShape.BALL, 0.9, 0.45))
	if species.has_crystals:
		for c: Array in [[Vector3(0, 0.58, -0.2), 0.13, 0.25], [Vector3(-0.22, 0.52, 0.02), 0.1, 0.1], [Vector3(0.2, 0.55, 0.12), 0.15, -0.15], [Vector3(-0.08, 0.56, 0.3), 0.11, -0.35]]:
			out.append(_soft(Vector3(0.05, c[1], 0.05), (c[0] as Vector3) * s + Vector3(0, float(c[1]) * 0.3, 0), species.crystals, Vector3(c[2], 0.6, -(c[0] as Vector3).x * 1.6), SoftShape.BLOCK, 0.35, 1.0))
	if species.build == "round":
		# Moss on its back, in soft lumps.
		for at: Vector3 in [Vector3(0, 0.5, -0.12), Vector3(-0.24, 0.43, 0.1), Vector3(0.25, 0.43, 0.06), Vector3(0.02, 0.52, 0.22), Vector3(-0.16, 0.46, -0.2), Vector3(0.18, 0.42, 0.34)]:
			out.append(_soft(Vector3(s.x * 0.46, 0.11, s.z * 0.36), at * s + Vector3(0, 0.02, 0), chest.darkened(0.04 if at.x < 0.0 else 0.0), Vector3(0, 0, -at.x * 1.6)))
	return out


static func _head(species: PetSpecies, b: Dictionary, fur: Color, chest: Color) -> Array:
	var h := _skull(b)
	var m: Vector3 = b.muzzle
	var out := [_fine(_soft(h, Vector3.ZERO, fur, Vector3.ZERO, SKULL))]
	for side: float in [-1.0, 1.0]:  # cheeks
		out.append(_soft(Vector3(h.x * 0.5, h.y * 0.5, h.z * 0.62), Vector3(side * h.x * 0.27, -h.y * 0.17, -h.z * 0.1), fur))
	var y := -h.y * 0.2
	var front := -h.z / 2.0
	match species.snout:
		"long":
			# A dog's: a long muzzle with a jaw under it and a smile.
			out.append(_fine(_long(Vector3(m.x * 1.08, m.y * 0.9, m.z + 0.09), Vector3(0, y + 0.012, front - m.z / 2.0 + 0.045), chest, Vector3.ZERO, SoftShape.PILL, 0.82, 1.0)))
			out.append(_long(Vector3(m.x * 0.82, m.y * 0.6, m.z + 0.03), Vector3(0, y - m.y * 0.38, front - m.z / 2.0 + 0.045), chest.darkened(0.06)))
			out.append(_fine(_soft(Vector3(0.056, 0.042, 0.042), Vector3(0, y + m.y * 0.36, front - m.z + 0.004), species.nose), 2))
			out.append(_smile(0.06, Vector3(0, y - m.y * 0.1, front - m.z + 0.006), fur))
		"narrow":
			# A goat's: long and narrowing, with a little beard.
			out.append(_fine(_long(Vector3(m.x * 1.05, m.y * 1.15, m.z + 0.09), Vector3(0, y + 0.004, front - m.z * 0.32), fur, Vector3.ZERO, SoftShape.PILL, 0.72, 1.0)))
			out.append(_soft(Vector3(m.x * 0.86, m.y * 0.86, m.z * 0.62), Vector3(0, y - 0.004, front - m.z * 0.62), chest))
			out.append(_fine(_soft(Vector3(0.042, 0.022, 0.024), Vector3(0, y + m.y * 0.22, front - m.z * 0.9), species.nose), 2))
			out.append(_soft(Vector3(0.045, 0.1, 0.04), Vector3(0, y - m.y * 0.68, front - m.z * 0.4), chest, Vector3(0.2, 0, 0), SoftShape.BALL, 1.0, 0.4))
			out.append(_smile(0.045, Vector3(0, y - m.y * 0.16, front - m.z * 0.9), fur))
		"soft":
			# A hopper's: two round cheeks at the front and a tiny nose.
			for side: float in [-1.0, 1.0]:
				out.append(_fine(_soft(Vector3(m.x * 0.7, m.y * 1.3, 0.06), Vector3(side * m.x * 0.27, y, front + 0.006), chest), 2))
			out.append(_fine(_soft(Vector3(0.03, 0.022, 0.022), Vector3(0, y + m.y * 0.55, front - 0.02), species.nose), 2))
		"button":
			# A moss puff's: hardly any, a round button of a nose in a pale face.
			out.append(_soft(Vector3(h.x * 0.62, h.y * 0.46, 0.09), Vector3(0, y + 0.012, front + 0.03), chest))
			out.append(_fine(_soft(Vector3(0.054, 0.042, 0.04), Vector3(0, y + 0.034, front - 0.012), species.nose), 2))
			out.append(_smile(0.05, Vector3(0, y - 0.006, front - 0.013), fur))
		"whiskers":
			# A shore creature's: a broad pale muzzle with long whiskers.
			for side: float in [-1.0, 1.0]:
				out.append(_fine(_soft(Vector3(m.x * 0.68, m.y * 1.1, m.z + 0.05), Vector3(side * m.x * 0.25, y, front - m.z / 2.0 + 0.035), chest), 2))
				for i in 2:
					out.append(_soft(Vector3(0.13, 0.006, 0.006), Vector3(side * (m.x * 0.5 + 0.05), y - 0.008 + i * 0.026, front - m.z * 0.45), Color.WHITE, Vector3(0, side * 0.3, side * (i * 0.32 - 0.12))))
			out.append(_fine(_soft(Vector3(0.056, 0.036, 0.03), Vector3(0, y + m.y * 0.42, front - m.z + 0.016), species.nose), 2))
		"beak":
			# A sea bird's: straight, hooked at the tip.
			out.append(_long(Vector3(m.x * 1.1, m.y * 0.9, m.z + 0.05), Vector3(0, y + 0.02, front - m.z / 2.0 + 0.035), species.nose, Vector3.ZERO, SoftShape.PILL, 0.55, 1.0))
			out.append(_soft(Vector3(m.x * 0.6, m.y * 0.85, 0.032), Vector3(0, y + 0.008, front - m.z + 0.016), species.nose.darkened(0.15)))
			out.append(_soft(Vector3(h.x * 0.8, h.y * 0.46, 0.08), Vector3(0, y - 0.01, front + 0.04), chest))
		"broad":
			# S24-4: a whale calf: a wide pale jaw and a wide smile.
			out.append(_fine(_soft(Vector3(h.x * 0.92, h.y * 0.56, h.z * 0.9), Vector3(0, -h.y * 0.23, -h.z * 0.07), chest)))
			out.append(_smile(h.x * 0.42, Vector3(0, -h.y * 0.14, front - 0.004), fur))
		"fuzzy":
			# A moth's: a soft ruff and no more.
			for i in 5:
				var a := (i - 2) * 0.5
				out.append(_soft(Vector3(h.x * 0.34, h.y * 0.42, 0.07), Vector3(sin(a) * h.x * 0.42, -h.y * 0.3 - cos(a) * h.y * 0.06, front * 0.75 + absf(a) * 0.02), chest))
			out.append(_smile(0.03, Vector3(0, -h.y * 0.12, front - 0.001), fur))
		_:
			# A cat's: two soft pads, a small nose over them, and a mouth.
			for side: float in [-1.0, 1.0]:
				out.append(_fine(_soft(Vector3(m.x * 0.62, m.y * 0.95, m.z + 0.045), Vector3(side * m.x * 0.24, y, front - m.z / 2.0 + 0.034), chest), 2))
				for i in 2:
					out.append(_soft(Vector3(0.1, 0.005, 0.005), Vector3(side * (m.x * 0.5 + 0.045), y + 0.002 + i * 0.018, front - m.z * 0.25), chest.lightened(0.3), Vector3(0, side * 0.3, side * (i * 0.3 - 0.12))))
			out.append(_soft(Vector3(m.x * 0.6, 0.04, 0.05), Vector3(0, y - m.y * 0.5, front + 0.004), chest))
			out.append(_fine(_soft(Vector3(0.034, 0.026, 0.026), Vector3(0, y + m.y * 0.4, front - m.z + 0.012), species.nose), 2))
	if species.build == "stilts":
		# A tuft that stands up like a fan, and long lashes.
		for i in 7:
			var a := (i - 3) * 0.33
			out.append(_soft(Vector3(0.026, 0.17 - absf(a) * 0.05, 0.03), Vector3(sin(a) * 0.07, h.y * 0.5 + 0.05 * cos(a), 0.02 + 0.01 * (i % 2)), species.horn_color.darkened(0.08 * (i % 2)), Vector3(0.28, 0, -a), SoftShape.BALL, 1.3, 0.5))
	if species.build == "shaggy":
		# A fringe over the forehead, and a beard.
		for i in 5:
			var a := (i - 2) * 0.4
			out.append(_soft(Vector3(0.06, 0.1, 0.05), Vector3(sin(a) * h.x * 0.34, h.y * 0.42 - absf(a) * 0.02, front * 0.72), fur.darkened(0.06 * (i % 2)), Vector3(0.5, 0, a * 0.5), SoftShape.BALL, 1.0, 0.6))
		for i in 3:
			out.append(_soft(Vector3(0.055, 0.13 + 0.03 * (i % 2), 0.06), Vector3((i - 1) * 0.05, -h.y * 0.62, front * 0.7), chest, Vector3(0.15, 0, 0), SoftShape.BALL, 1.0, 0.4))
	if species.ears == "antlers":
		# S7-0: a reindeer's: up and out, with three points each.
		for side: float in [-1.0, 1.0]:
			var at := Vector3(side * h.x * 0.24, h.y * 0.42, 0.03)
			var c := species.horn_color
			for p: Array in [[Vector3(0.034, 0.19, 0.034), Vector3(0.025, 0.06, 0.01), Vector3(0.25, 0, -0.4)], [Vector3(0.03, 0.2, 0.03), Vector3(0.07, 0.18, 0.03), Vector3(0.1, 0, -0.25)],
					[Vector3(0.024, 0.12, 0.024), Vector3(0.035, 0.1, -0.03), Vector3(-0.9, 0, 0)], [Vector3(0.024, 0.12, 0.024), Vector3(0.115, 0.17, 0.02), Vector3(0, 0, -0.95)],
					[Vector3(0.024, 0.11, 0.024), Vector3(0.05, 0.25, 0.03), Vector3(0, 0, 0.5)]]:
				var off: Vector3 = p[1]
				var turn: Vector3 = p[2]
				out.append(_soft(p[0], at + Vector3(side * off.x, off.y, off.z), c, Vector3(turn.x, 0, side * turn.z), SoftShape.PILL, 0.8, 1.0))
	if species.ears == "horns":
		# Short horns curving back.
		for side: float in [-1.0, 1.0]:
			var at := Vector3(side * h.x * 0.25, h.y * 0.44, 0.01)
			out.append(_soft(Vector3(0.05, 0.11, 0.05), at + Vector3(0, 0.03, 0.01), species.horn_color, Vector3(0.45, 0, 0), SoftShape.PILL))
			out.append(_soft(Vector3(0.043, 0.1, 0.043), at + Vector3(0, 0.082, 0.043), species.horn_color, Vector3(0.95, 0, 0), SoftShape.PILL))
			out.append(_soft(Vector3(0.034, 0.09, 0.034), at + Vector3(0, 0.108, 0.095), species.horn_color.lightened(0.1), Vector3(1.45, 0, 0), SoftShape.PILL, 0.5, 1.0))
	return out


static func _smile(width: float, at: Vector3, fur: Color) -> Dictionary:
	return SoftShape.curve(width, 0.008, 0.012, 0.014, at, fur.darkened(0.6))


## One ear: {shapes (about where it joins the head), at (that place, from the head's middle)}.
static func _ear(species: PetSpecies, side: float, b: Dictionary, fur: Color, chest: Color) -> Dictionary:
	var head: Vector3 = b.head
	var x := side * head.x * 0.25
	var inner := chest.lerp(species.nose, 0.45)
	match species.ears:
		"floppy":
			# Folded over at the top and hanging down beside the head.
			x *= 1.7
			return {"at": Vector3(x, _crown(b, x) - 0.005, 0.01), "shapes": [
				_soft(Vector3(0.07, 0.05, 0.085), Vector3(side * 0.006, 0, 0), fur.darkened(0.06)),
				_soft(Vector3(0.042, 0.17, 0.1), Vector3(side * 0.03, -0.068, -0.005), fur.darkened(0.12), Vector3(0, 0, side * 0.16), SoftShape.BALL, 0.8, 1.1)]}
		"round":
			x *= 1.5
			return {"at": Vector3(x, _crown(b, x) - 0.012, 0.0), "shapes": [
				_soft(Vector3(0.09, 0.088, 0.045), Vector3(side * 0.008, 0.03, 0), fur), _soft(Vector3(0.055, 0.052, 0.02), Vector3(side * 0.008, 0.03, -0.018), inner)]}
		"long":
			# Tall, upright and leaning out a little.
			return {"at": Vector3(x, _crown(b, x) - 0.02, 0.02), "shapes": [
				_soft(Vector3(0.068, 0.26, 0.042), Vector3(side * 0.01, 0.115, 0), fur, Vector3(0, 0, side * -0.1), SoftShape.BALL, 0.95, 0.8, 0.3),
				_soft(Vector3(0.036, 0.19, 0.02), Vector3(side * 0.01, 0.115, -0.014), inner, Vector3(0, 0, side * -0.1), SoftShape.BALL, 1.0, 0.8, 0.5)]}
		"crest":
			# Short feathers swept back from the crown.
			return {"at": Vector3(side * 0.02, _crown(b, 0.02) - 0.012, 0.02), "shapes": [
				_long(Vector3(0.032, 0.034, 0.15), Vector3(0, 0.018, 0.05), species.horn_color, Vector3(0.5, 0, 0), SoftShape.BALL, 1.0, 0.5)]}
		"feelers":
			# A moth's: thin, with a feathery comb.
			return {"at": Vector3(x * 0.9, _crown(b, x) - 0.008, -0.03), "shapes": [
				_soft(Vector3(0.012, 0.17, 0.012), Vector3(side * 0.025, 0.07, -0.02), chest, Vector3(-0.35, 0, side * -0.4)),
				_soft(Vector3(0.06, 0.11, 0.014), Vector3(side * 0.04, 0.105, -0.035), chest, Vector3(-0.35, 0, side * -0.4))]}
		"gills":
			# S28-5: three branches on each side, with soft shining fringes, held up and back.
			var fringes := []
			for i in 3:
				var up := 0.75 - i * 0.6
				var way := Vector3(side * cos(up), sin(up), 0.45).normalized()
				var turn := Vector3(0.35, 0, side * (up - PI / 2.0))
				var long := 0.19 - 0.015 * i
				fringes.append(_soft(Vector3(0.03, long, 0.03), way * long * 0.42, fur.lerp(species.nose, 0.5), turn, SoftShape.PILL, 0.6, 1.0))
				for k in 4:
					var at := way * long * (0.28 + 0.2 * k)
					for lean: float in [-1.0, 1.0]:
						fringes.append(_soft(Vector3(0.018, 0.07 - 0.009 * k, 0.018), at + Basis.from_euler(turn) * Vector3(side * lean * 0.022, 0.018, 0), species.glow_color, turn + Vector3(0, 0, -lean * side * 0.8)))
			return {"at": Vector3(side * head.x * 0.44, head.y * 0.12, 0.06), "shapes": fringes}
		"pearls":
			# S24-4: a small stalk with a shining pearl on its end, swept back.
			return {"at": Vector3(x * 0.8, _crown(b, x) - 0.01, -0.02), "shapes": [
				_soft(Vector3(0.018, 0.12, 0.018), Vector3(side * 0.012, 0.05, 0.02), fur, Vector3(0.4, 0, side * -0.25), SoftShape.PILL),
				_fine(_soft(Vector3.ONE * 0.052, Vector3(side * 0.026, 0.11, 0.045), species.glow_color), 2)]}
		"horns", "antlers":
			# (They are part of the head.) A small ear poking out sideways under each.
			return {"at": Vector3(side * head.x * 0.47, head.y * 0.24, 0.02), "shapes": [
				_soft(Vector3(0.12, 0.05, 0.055), Vector3(side * 0.045, -0.008, 0), fur, Vector3(0, 0, side * -0.3)),
				_soft(Vector3(0.08, 0.024, 0.034), Vector3(side * 0.05, -0.012, -0.018), inner, Vector3(0, 0, side * -0.3))]}
	# Pointed, with a soft tip, pink inside.
	x *= 1.4
	return {"at": Vector3(x, _crown(b, x) - 0.022, 0.0), "shapes": [
		_soft(Vector3(0.1, 0.13, 0.046), Vector3(side * 0.004, 0.045, 0), fur, Vector3(0, 0, side * -0.12), SoftShape.PILL, 0.22, 1.0),
		_soft(Vector3(0.062, 0.088, 0.02), Vector3(side * 0.004, 0.036, -0.018), inner, Vector3(-0.1, 0, side * -0.12), SoftShape.PILL, 0.22, 1.0)]}


## The lower half of a leg (from the knee down, `half` long) with its foot.
static func _shin(feet: String, half: float, w: float, back: bool, fur: Color, chest: Color) -> Array:
	var out := [_soft(Vector3(w * 0.95, half + 0.05, w), Vector3(0, -half / 2.0 + 0.02, 0), fur, Vector3.ZERO, SoftShape.PILL, 1.0, 0.86)]
	match feet:
		"hooves":
			out.append(_soft(Vector3(w * 1.08, 0.055, w * 1.2), Vector3(0, -half + 0.0275, -0.004), chest.darkened(0.7), Vector3.ZERO, SoftShape.DISC, 0.85, 1.0))
		"webbed":
			out.append(_soft(Vector3(w * 1.9, 0.03, w * 2.1), Vector3(0, -half + 0.015, -w * 0.4), chest.darkened(0.35) if w > 0.05 else Color("#e39a4a")))
		"claws":
			# Broad front paws to dig with, three pale claws on each.
			var broad := w * (1.3 if back else 1.7)
			out.append(_soft(Vector3(broad, 0.055, w * 1.6), Vector3(0, -half + 0.0275, -w * 0.2), fur.lightened(0.15)))
			for k in ([] if back else [-1, 0, 1]):
				out.append(_long(Vector3(w * 0.32, 0.032, w * 0.85), Vector3(k * w * 0.5, -half + 0.018, -w * 1.05), chest.lightened(0.3), Vector3.ZERO, SoftShape.PILL, 0.4, 1.0))
		"big":
			# Long hind feet to bound with, small front paws.
			var l := w * (2.3 if back else 1.4)
			out.append(_fine(_long(Vector3(w * 1.2, 0.05, l), Vector3(0, -half + 0.025, w * 0.5 - l / 2.0), chest), 2))
		_:
			out.append(_fine(_soft(Vector3(w * 1.32, 0.056, w * 1.65), Vector3(0, -half + 0.028, -w * 0.2), chest), 2))
	return out


## The tail's segments, each reaching back (+z) from where it joins the one before.
static func _tail(kind: String, fur: Color, chest: Color) -> Array[ArrayMesh]:
	var out: Array[ArrayMesh] = []
	match kind:
		"short":
			out.append(SoftShape.mesh([_long(Vector3(0.08, 0.075, 0.19), Vector3(0, 0, 0.05), fur, Vector3.ZERO, SoftShape.PILL, 1.0, 0.6), _long(Vector3(0.055, 0.04, 0.12), Vector3(0, -0.022, 0.06), chest)]))
		"bushy":
			for i in 3:
				var w: float = [0.1, 0.145, 0.115][i]
				out.append(SoftShape.mesh([_long(Vector3(w, w, 0.21), Vector3(0, 0, 0.055), chest if i == 2 else fur, Vector3.ZERO, SoftShape.BALL if i == 2 else SoftShape.PILL, 1.0, 0.5 if i == 2 else 1.0)]))
		"rudder":
			for i in 2:
				out.append(SoftShape.mesh([_long(Vector3(0.15 - i * 0.035, 0.065 - i * 0.014, 0.23), Vector3(0, 0, 0.07), fur if i == 0 else fur.darkened(0.12), Vector3.ZERO, SoftShape.PILL, 1.0, 0.75)]))
		"fan":
			var feathers := []
			for k: float in [-1.0, 0.0, 1.0]:
				feathers.append(_soft(Vector3(0.065, 0.03, 0.19), Vector3(k * 0.045, 0.0, 0.065), chest.darkened(0.05 * absf(k)), Vector3(0, k * 0.3, 0)))
			out.append(SoftShape.mesh(feathers))
		"fluke":
			out.append(SoftShape.mesh([_long(Vector3(0.17, 0.15, 0.27), Vector3(0, 0, 0.06), fur, Vector3.ZERO, SoftShape.PILL, 1.0, 0.5)]))
			var ends := [_long(Vector3(0.08, 0.06, 0.13), Vector3(0, 0, 0.02), fur)]
			for side: float in [-1.0, 1.0]:
				ends.append(_soft(Vector3(0.2, 0.03, 0.11), Vector3(side * 0.085, 0, 0.09), fur.darkened(0.06), Vector3(0, side * -0.5, 0)))
			out.append(SoftShape.mesh(ends))
		"fin":  # a newt's: flat and high, and thinner to its end
			for i in 3:
				var w: float = [0.13, 0.085, 0.045][i]
				var parts := [_long(Vector3(w, w * 1.05, 0.25), Vector3(0, 0, 0.08), fur, Vector3.ZERO, SoftShape.PILL, 1.0, 0.7)]
				parts.append(_soft(Vector3(0.018, [0.16, 0.2, 0.17][i], 0.24), Vector3(0, 0.012, 0.1), fur.lerp(chest, 0.45)))
				out.append(SoftShape.mesh(parts))
		"puff":
			out.append(SoftShape.mesh([_soft(Vector3.ONE * 0.13, Vector3(0, 0, 0.03), chest)]))
		_:
			for i in 3:
				var w := 0.062 - i * 0.004
				out.append(SoftShape.mesh([_long(Vector3(w, w, 0.18), Vector3(0, 0, 0.06), fur)]))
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
