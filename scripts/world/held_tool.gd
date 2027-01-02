class_name HeldTool
extends Node3D
## S6-18: something held in a hand, built in code: the pickaxes, axes, shovels and sticks from soft-edged boxes (PetShape),
## everything else as its picture. The hand is at the origin, the handle goes up (+Y) and the working side looks forward
## (-Z). Used by the player's own view (HandView) and by the body others see (PersonFigure).

## What marks an enchanted tool in what is sent to others: "stone_axe*".
const ENCHANTED := "*"
const GLOW := Color(0.62, 0.42, 1.0)
const WOOD := Color(0.56, 0.39, 0.22)
const PALE := Color(0.76, 0.59, 0.36)
const ROCK := Color(0.56, 0.57, 0.6)
const SKY := Color(0.5, 0.74, 0.95)
const GOLD := Color(0.9, 0.73, 0.36)
const CORD := Color(0.82, 0.72, 0.52)

const IRON := Color(0.74, 0.77, 0.82)
## S8-9: where a fishing rod's line starts.
const ROD_TIP := Vector3(0, 1.3, -0.62)

static var _registry: ItemRegistry
static var _meshes: Dictionary = {}  # item -> ArrayMesh
static var _mat: StandardMaterial3D
static var _glow: ShaderMaterial

## What it shows: an item's id, "" for an empty hand.
var item := ""


## The word for `p_item` that is sent to other players.
static func word(p_item: String, enchanted: bool) -> String:
	return p_item + ENCHANTED if enchanted and p_item != "" else p_item


## Shows what `p_word` (from word()) names. Words come from the network: an unknown item is an empty hand.
func show_word(p_word: String) -> void:
	for c in get_children():
		c.free()
	item = p_word.trim_suffix(ENCHANTED)
	if _registry == null:
		_registry = ItemRegistry.load_file()
	if not _registry.has_item(item):
		item = ""
		return
	if has_shape(item):
		var m := MeshInstance3D.new()
		m.mesh = _mesh_of(item)
		m.material_override = _material()
		if p_word.ends_with(ENCHANTED):
			m.material_overlay = _shine()
		elif LightWeapons.is_weapon(item):
			m.material_overlay = _gleam()
		add_child(m)
		return
	var s := Sprite3D.new()
	s.texture = ItemIcons.icon_for(item, _registry)
	s.pixel_size = 0.0085
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.shaded = true
	s.double_sided = true
	s.position = Vector3(0, 0.12, -0.06)
	s.rotation.y = -0.5
	add_child(s)


## True for what has a shape of its own: tools that dig, the stick and the fishing rod.
static func has_shape(p_item: String) -> bool:
	return p_item == "stick" or LightWeapons.is_weapon(p_item) or Bucket.is_bucket(p_item) or p_item == Fishing.ROD or p_item == Grapple.ITEM or p_item == ThiefSync.BELL or p_item == ShipSync.GLASS or _registry != null and _registry.dig_kind(p_item) != ""


static func _mesh_of(p_item: String) -> ArrayMesh:
	if not _meshes.has(p_item):
		_meshes[p_item] = SoftShape.mesh(_light(p_item)) if LightWeapons.is_weapon(p_item) or p_item == EarthWork.ITEM else SoftShape.mesh(_palm_fan()) if p_item == PalmFan.ITEM else SoftShape.mesh(_grapple()) if p_item == Grapple.ITEM else SoftShape.mesh(_bell()) if p_item == ThiefSync.BELL else SoftShape.mesh(_glass()) if p_item == ShipSync.GLASS else PetShape.mesh(_rod() if p_item == Fishing.ROD else boxes(p_item, _registry.dig_kind(p_item)))
	return _meshes[p_item]


static func _material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.85
	return _mat


## A soft violet shine that wanders over an enchanted tool.
static func _shine() -> ShaderMaterial:
	if _glow == null:
		var sh := Shader.new()
		sh.code = "shader_type spatial;
render_mode unshaded, blend_add, shadows_disabled;
uniform vec3 glow : source_color;
varying vec3 at;
void vertex() { at = VERTEX; }
void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float band = pow(0.5 + 0.5 * sin(at.y * 9.0 + at.z * 6.0 - TIME * 1.8), 6.0);
	ALBEDO = glow * (0.02 + edge * 0.28 + band * 0.22);
}"
		_glow = ShaderMaterial.new()
		_glow.shader = sh
		_glow.set_shader_parameter("glow", GLOW)
	return _glow


static var _gold_glow: ShaderMaterial


## S22-2: the same shine in gold, for the weapons of light.
static func _gleam() -> ShaderMaterial:
	if _gold_glow == null:
		_gold_glow = _shine().duplicate()
		_gold_glow.set_shader_parameter("glow", Color(1.0, 0.74, 0.32))
	return _gold_glow


## S22-2: a blade, a shield (it faces forward, held by its middle) and a bow (its belly forward) of light crystal and gold.
const LIGHT := Color(1.0, 0.92, 0.68)
const BOW_TIP := Vector3(0, 0.62, 0.2)


static func _light(p_item: String) -> Array:
	var grip := Color(0.42, 0.28, 0.18)
	if p_item == LightWeapons.SHIELD:
		return [SoftShape.shape(Vector3(0.62, 0.78, 0.07), Vector3(0, 0, -0.05), GOLD.darkened(0.12), Vector3.ZERO, SoftShape.BLOCK, 1.0, 0.55),
			SoftShape.shape(Vector3(0.52, 0.68, 0.08), Vector3(0, 0, -0.06), LIGHT.darkened(0.08), Vector3.ZERO, SoftShape.BLOCK, 1.0, 0.55),
			SoftShape.shape(Vector3(0.09, 0.5, 0.05), Vector3(0, 0.02, -0.105), GOLD), SoftShape.shape(Vector3(0.38, 0.09, 0.05), Vector3(0, 0.1, -0.105), GOLD),
			SoftShape.shape(Vector3.ONE * 0.15, Vector3(0, 0.1, -0.12), LIGHT.lightened(0.4)), SoftShape.shape(Vector3(0.5, 0.64, 0.05), Vector3(0, 0, -0.02), LIGHT.lightened(0.25), Vector3.ZERO, SoftShape.BLOCK, 1.0, 0.55),
			SoftShape.shape(Vector3(0.05, 0.24, 0.05), Vector3(0, 0, 0.03), grip)]
	if p_item == LightWeapons.BOW:
		var out := [SoftShape.shape(Vector3(0.06, 0.24, 0.075), Vector3.ZERO, grip, Vector3.ZERO, SoftShape.PILL)]
		for side: float in [-1.0, 1.0]:
			var at := Vector3(0, 0.1 * side, 0)
			for i in 6:
				var u := (i + 1) / 6.0
				var to := Vector3(0, lerpf(0.1, BOW_TIP.y, u) * side, BOW_TIP.z * u * u - 0.07 * sin(u * PI))
				var way := to - at
				var thick := lerpf(0.055, 0.026, u)
				out.append(SoftShape.shape(Vector3(thick, way.length() + 0.03, thick * 1.2), (at + to) / 2.0, GOLD if i == 0 else LIGHT.darkened(0.12 * (1.0 - u)), Vector3(atan2(way.z, way.y), 0, 0), SoftShape.BLOCK))
				at = to
			out.append(SoftShape.shape(Vector3.ONE * 0.05, at, GOLD))
		return out
	if p_item == EarthWork.ITEM:  # (S22-6: a branch with a crystal in its fork)
		var branch := Color(0.45, 0.31, 0.18)
		return [SoftShape.shape(Vector3(0.05, 0.95, 0.05), Vector3(0, 0.25, 0), branch, Vector3.ZERO, SoftShape.PILL), SoftShape.shape(Vector3(0.04, 0.22, 0.04), Vector3(0, 0.78, 0.06), branch, Vector3(0.5, 0, 0), SoftShape.PILL),
			SoftShape.shape(Vector3(0.04, 0.22, 0.04), Vector3(0, 0.78, -0.06), branch, Vector3(-0.5, 0, 0), SoftShape.PILL), SoftShape.shape(Vector3.ONE * 0.13, Vector3(0, 0.9, 0), Color(0.98, 0.8, 0.45))]
	if p_item == LightWeapons.WIND_BLADE:  # (S23-4: pale blue and silver, bent like a wing)
		var sky := Color(0.62, 0.88, 1.0)
		var silver := Color(0.74, 0.78, 0.86)
		return [SoftShape.shape(Vector3(0.05, 0.24, 0.055), Vector3(0, 0, 0), grip, Vector3.ZERO, SoftShape.PILL), SoftShape.shape(Vector3.ONE * 0.075, Vector3(0, -0.14, 0), silver),
			SoftShape.shape(Vector3(0.05, 0.05, 0.2), Vector3(0, 0.16, -0.1), silver, Vector3(0.5, 0, 0), SoftShape.PILL), SoftShape.shape(Vector3(0.05, 0.05, 0.2), Vector3(0, 0.16, 0.1), silver, Vector3(-0.5, 0, 0), SoftShape.PILL),
			SoftShape.shape(Vector3(0.036, 0.46, 0.13), Vector3(0, 0.37, 0.0), sky.darkened(0.08), Vector3.ZERO, SoftShape.BLOCK, 0.9, 1.0), SoftShape.shape(Vector3(0.034, 0.44, 0.12), Vector3(0, 0.74, 0.03), sky, Vector3(0.16, 0, 0), SoftShape.BLOCK, 0.3, 1.0),
			SoftShape.shape(Vector3(0.05, 0.62, 0.03), Vector3(0, 0.48, 0.0), Color(0.93, 0.99, 1.0), Vector3(0.05, 0, 0), SoftShape.BLOCK, 0.5, 1.0)]
	return [SoftShape.shape(Vector3(0.05, 0.24, 0.055), Vector3(0, 0, 0), grip, Vector3.ZERO, SoftShape.PILL), SoftShape.shape(Vector3.ONE * 0.075, Vector3(0, -0.14, 0), GOLD),
		SoftShape.shape(Vector3(0.05, 0.055, 0.28), Vector3(0, 0.14, 0), GOLD, Vector3.ZERO, SoftShape.BLOCK), SoftShape.shape(Vector3.ONE * 0.07, Vector3(0, 0.14, -0.14), GOLD.lightened(0.2)),
		SoftShape.shape(Vector3.ONE * 0.07, Vector3(0, 0.14, 0.14), GOLD.lightened(0.2)),
		SoftShape.shape(Vector3(0.035, 0.8, 0.115), Vector3(0, 0.55, 0), LIGHT.darkened(0.06), Vector3.ZERO, SoftShape.BLOCK, 0.72, 1.0),
		SoftShape.shape(Vector3(0.05, 0.7, 0.04), Vector3(0, 0.5, 0), LIGHT.lightened(0.5), Vector3.ZERO, SoftShape.BLOCK, 0.5, 1.0),
		SoftShape.shape(Vector3(0.033, 0.16, 0.08), Vector3(0, 0.99, 0), LIGHT.lightened(0.25), Vector3.ZERO, SoftShape.BLOCK, 0.05, 1.0)]


## S27-1: a palm fan: seven leaves spread out over a wrapped grip.
static func _palm_fan() -> Array:
	var out := [SoftShape.shape(Vector3(0.055, 0.5, 0.055), Vector3(0, 0.02, 0), Color(0.58, 0.42, 0.25), Vector3.ZERO, SoftShape.PILL), SoftShape.shape(Vector3(0.13, 0.1, 0.075), Vector3(0, 0.27, 0), Color(0.86, 0.68, 0.36))]
	for i in 7:
		var a := (i - 3) * 0.33
		var tall := 0.62 - 0.03 * absi(i - 3)
		var green := Color(0.47, 0.68, 0.3) if i % 2 == 0 else Color(0.38, 0.58, 0.25)
		out.append(SoftShape.shape(Vector3(0.17, tall, 0.03), Vector3(-sin(a) * tall * 0.5, 0.3 + cos(a) * tall * 0.5, 0.012 * (i % 2)), green, Vector3(0, 0, a), SoftShape.BLOCK, 0.45, 0.9))
		out.append(SoftShape.shape(Vector3(0.022, tall * 0.9, 0.045), Vector3(-sin(a) * tall * 0.45, 0.3 + cos(a) * tall * 0.45, 0.012 * (i % 2)), Color(0.8, 0.78, 0.45), Vector3(0, 0, a), SoftShape.BLOCK))
	return out


## What a tool's head is made of, by its colour: wood, stone, iron (S8-12) or skystone (S6-20).
static func head_color(p_item: String) -> Color:
	return Color(0.82, 0.88, 1.0) if p_item.begins_with("moonsilver") else SKY if p_item.begins_with("skystone") else IRON if p_item.begins_with("iron") else ROCK if p_item.begins_with("stone") or p_item in ["sickle", "builders_hammer", "hoe"] else PALE


## S8-9: a fishing rod: a cork grip, a little reel, and a long pole that bends forward to its tip (ROD_TIP).
static func _rod() -> Array:
	var out := [PetShape.box(Vector3(0.055, 0.3, 0.055), Vector3(0, 0.02, 0), CORD), PetShape.box(Vector3(0.062, 0.04, 0.062), Vector3(0, -0.14, 0), WOOD.darkened(0.3)),
		PetShape.box(Vector3(0.09, 0.09, 0.05), Vector3(0.0, 0.2, -0.055), ROCK), PetShape.box(Vector3(0.05, 0.02, 0.02), Vector3(0.06, 0.2, -0.055), GOLD)]
	var at := Vector3(0, 0.15, 0)
	for i in 6:
		var u := (i + 1) / 6.0
		var to := Vector3(0, lerpf(0.15, ROD_TIP.y, u), ROD_TIP.z * u * u)
		var way := to - at
		var thick := lerpf(0.036, 0.014, u)
		out.append(PetShape.box(Vector3(thick, way.length() + 0.012, thick), (at + to) / 2.0, WOOD.lightened(0.05 + u * 0.12), Vector3(-atan2(-way.z, way.y), 0, 0)))
		at = to
	return out


## S14-1: a hand bell, mouth down in front of the hand.
static func _bell() -> Array:
	var brass := ThiefBody.BRASS
	return [SoftShape.shape(Vector3(0.05, 0.24, 0.05), Vector3(0, 0.02, 0), WOOD, Vector3.ZERO, SoftShape.PILL),
		SoftShape.shape(Vector3(0.075, 0.04, 0.075), Vector3(0, 0.15, 0), brass.darkened(0.3), Vector3.ZERO, SoftShape.DISC),
		SoftShape.shape(Vector3(0.19, 0.19, 0.19), Vector3(0, 0.25, 0), brass, Vector3.ZERO, Vector2(0.6, 1.0), 1.0, 0.6),
		SoftShape.shape(Vector3(0.25, 0.05, 0.25), Vector3(0, 0.345, 0), brass.lightened(0.12), Vector3.ZERO, SoftShape.DISC, 1.0, 0.8),
		SoftShape.shape(Vector3.ONE * 0.06, Vector3(0, 0.385, 0), brass.darkened(0.45))]


## S25-1: a coil of rope in the hand, and the hook over it.
static func _grapple() -> Array:
	var out := RopeLine.claw(Vector3(0, 0.34, -0.03))
	for i in 5:
		out.append(SoftShape.shape(Vector3(0.23 - absf(i - 2.0) * 0.02, 0.05, 0.16), Vector3(0.0, -0.1 + i * 0.045, 0.0), RopeLine.ROPE.darkened(0.08 * (i % 2)), Vector3(0.12, 0, 0.08), SoftShape.DISC))
	out.append(SoftShape.shape(Vector3(0.05, 0.3, 0.05), Vector3(0.02, 0.1, -0.02), RopeLine.ROPE.darkened(0.12), Vector3.ZERO, SoftShape.PILL))
	return out


## S14-2: a brass spyglass in three pulls, held by its leather, pointing up and forward.
static func _glass() -> Array:
	var brass := ThiefBody.BRASS
	return [SoftShape.shape(Vector3(0.11, 0.24, 0.11), Vector3(0, 0.0, 0), Color(0.33, 0.2, 0.13), Vector3.ZERO, SoftShape.BLOCK),
		SoftShape.shape(Vector3(0.125, 0.035, 0.125), Vector3(0, 0.12, 0), brass, Vector3.ZERO, SoftShape.DISC), SoftShape.shape(Vector3(0.125, 0.035, 0.125), Vector3(0, -0.12, 0), brass, Vector3.ZERO, SoftShape.DISC),
		SoftShape.shape(Vector3(0.09, 0.16, 0.09), Vector3(0, 0.2, 0), brass.darkened(0.12), Vector3.ZERO, SoftShape.BLOCK), SoftShape.shape(Vector3(0.1, 0.03, 0.1), Vector3(0, 0.28, 0), brass, Vector3.ZERO, SoftShape.DISC),
		SoftShape.shape(Vector3(0.068, 0.14, 0.068), Vector3(0, 0.35, 0), brass.lightened(0.1), Vector3.ZERO, SoftShape.BLOCK), SoftShape.shape(Vector3(0.08, 0.03, 0.08), Vector3(0, 0.425, 0), brass.darkened(0.3), Vector3.ZERO, SoftShape.DISC)]


## S9-4: a watering can of staves and two hoops, its handle in the hand and its long spout pointing forward.
static func _can() -> Array:
	var out := [PetShape.box(Vector3(0.04, 0.05, 0.24), Vector3(0, 0.0, -0.02), WOOD.darkened(0.2)),
		PetShape.box(Vector3(0.04, 0.14, 0.04), Vector3(0, -0.07, 0.09), WOOD.darkened(0.2)), PetShape.box(Vector3(0.04, 0.14, 0.04), Vector3(0, -0.07, -0.13), WOOD.darkened(0.2)),
		PetShape.box(Vector3(0.26, 0.24, 0.26), Vector3(0, -0.24, -0.02), PALE), PetShape.box(Vector3(0.2, 0.235, 0.3), Vector3(0, -0.24, -0.02), PALE.darkened(0.06)),
		PetShape.box(Vector3(0.28, 0.028, 0.28), Vector3(0, -0.17, -0.02), ROCK.darkened(0.15)), PetShape.box(Vector3(0.28, 0.028, 0.28), Vector3(0, -0.32, -0.02), ROCK.darkened(0.15)),
		PetShape.box(Vector3(0.19, 0.02, 0.19), Vector3(0, -0.122, -0.02), Color(0.4, 0.62, 0.82)),
		PetShape.box(Vector3(0.05, 0.05, 0.27), Vector3(0, -0.2, -0.26), PALE.darkened(0.12), Vector3(0.62, 0, 0)),
		PetShape.box(Vector3(0.11, 0.1, 0.035), Vector3(0, -0.118, -0.375), ROCK, Vector3(0.62, 0, 0))]
	return out


## S21-1: a bucket of staves and two iron hoops, hanging from the hand by its handle; `full`: water in it.
static func _bucket(full: bool) -> Array:
	var iron := ROCK.darkened(0.15)
	var out := [PetShape.box(Vector3(0.09, 0.045, 0.045), Vector3(0, 0, -0.02), WOOD.darkened(0.2)),
		PetShape.box(Vector3(0.22, 0.02, 0.02), Vector3(-0.09, -0.065, -0.02), iron, Vector3(0, 0, 0.75)), PetShape.box(Vector3(0.22, 0.02, 0.02), Vector3(0.09, -0.065, -0.02), iron, Vector3(0, 0, -0.75)),
		PetShape.box(Vector3(0.24, 0.02, 0.24), Vector3(0, -0.38, -0.02), PALE.darkened(0.2)),
		PetShape.box(Vector3(0.32, 0.03, 0.03), Vector3(0, -0.2, -0.175), iron), PetShape.box(Vector3(0.32, 0.03, 0.03), Vector3(0, -0.2, 0.135), iron),
		PetShape.box(Vector3(0.03, 0.03, 0.32), Vector3(-0.155, -0.2, -0.02), iron), PetShape.box(Vector3(0.03, 0.03, 0.32), Vector3(0.155, -0.2, -0.02), iron)]
	for i in 3:
		var at := (i - 1) * 0.098
		var shade := PALE if i % 2 == 0 else PALE.darkened(0.07)
		for side: float in [-1.0, 1.0]:
			out.append(PetShape.box(Vector3(0.1, 0.25, 0.03), Vector3(at, -0.255, -0.02 + side * 0.137), shade))
			out.append(PetShape.box(Vector3(0.03, 0.25, 0.1), Vector3(side * 0.137, -0.255, -0.02 + at), shade))
	if full:
		out.append(PetShape.box(Vector3(0.25, 0.02, 0.25), Vector3(0, -0.165, -0.02), Color(0.36, 0.62, 0.86)))
	return out


## The boxes `p_item` is made of. `kind`: one of Digging.KINDS, or "" for a stick.
static func boxes(p_item: String, kind: String) -> Array:
	if Bucket.is_bucket(p_item):
		return _bucket(p_item == Bucket.FULL)
	var head := head_color(p_item)
	var cord := GOLD if head == SKY else CORD
	var dark := head.darkened(0.22)
	var light := head.lightened(0.3)
	if kind == "":
		return [PetShape.box(Vector3(0.045, 0.36, 0.045), Vector3(0, 0.08, 0), WOOD), PetShape.box(Vector3(0.04, 0.3, 0.04), Vector3(0.012, 0.39, 0), WOOD.lightened(0.06), Vector3(0, 0, -0.09)),
			PetShape.box(Vector3(0.025, 0.12, 0.025), Vector3(-0.045, 0.3, 0), WOOD.darkened(0.1), Vector3(0, 0, 0.75))]
	if kind == "can":
		return _can()
	var out := [
		PetShape.box(Vector3(0.05, 0.36, 0.058), Vector3(0, 0.04, 0), WOOD.darkened(0.08)),
		PetShape.box(Vector3(0.046, 0.42, 0.054), Vector3(0, 0.39, -0.004), WOOD),
		PetShape.box(Vector3(0.06, 0.05, 0.07), Vector3(0, -0.14, 0), WOOD.darkened(0.3)),  # the knob at its end
		PetShape.box(Vector3(0.056, 0.022, 0.064), Vector3(0, 0.12, 0), cord), PetShape.box(Vector3(0.056, 0.022, 0.064), Vector3(0, 0.155, 0), cord)]
	match kind:
		"pick":
			out.append(PetShape.box(Vector3(0.09, 0.1, 0.13), Vector3(0, 0.56, 0), dark))
			for side: float in [-1.0, 1.0]:
				out.append(PetShape.box(Vector3(0.066, 0.075, 0.17), Vector3(0, 0.555, side * 0.125), head, Vector3(side * 0.16, 0, 0)))
				out.append(PetShape.box(Vector3(0.052, 0.058, 0.15), Vector3(0, 0.522, side * 0.25), head, Vector3(side * 0.36, 0, 0)))
				out.append(PetShape.box(Vector3(0.032, 0.036, 0.09), Vector3(0, 0.478, side * 0.345), light, Vector3(side * 0.52, 0, 0)))
		"sickle":
			for k in 7:  # a curve, from the top of the handle forward and round
				var a := -0.5 + k * 0.42
				var thin := 1.0 - k * 0.1
				out.append(PetShape.box(Vector3(0.03 * thin + 0.01, 0.055 * thin + 0.012, 0.1), Vector3(0, 0.6 + 0.19 * sin(a + 0.5), -0.03 - 0.2 * (1.0 - cos(a + 0.5))), head if k < 5 else light, Vector3(PI / 2.0 - a - 0.5, 0, 0)))
		"hoe":  # a neck forward from the top of the handle, and a broad blade turned down
			out.append(PetShape.box(Vector3(0.075, 0.09, 0.08), Vector3(0, 0.58, 0), dark))
			out.append(PetShape.box(Vector3(0.045, 0.045, 0.17), Vector3(0, 0.6, -0.1), dark, Vector3(0.12, 0, 0)))
			out.append(PetShape.box(Vector3(0.21, 0.15, 0.032), Vector3(0, 0.53, -0.19), head, Vector3(-0.22, 0, 0)))
			out.append(PetShape.box(Vector3(0.21, 0.03, 0.022), Vector3(0, 0.455, -0.172), light, Vector3(-0.22, 0, 0)))
		"hammer":
			out.append(PetShape.box(Vector3(0.12, 0.13, 0.2), Vector3(0, 0.56, 0), WOOD.lightened(0.12)))
			for side: float in [-1.0, 1.0]:
				out.append(PetShape.box(Vector3(0.145, 0.155, 0.075), Vector3(0, 0.56, side * 0.125), head))
				out.append(PetShape.box(Vector3(0.125, 0.135, 0.02), Vector3(0, 0.56, side * 0.17), light))
		"axe":
			out.append(PetShape.box(Vector3(0.085, 0.15, 0.1), Vector3(0, 0.52, 0), dark))
			out.append(PetShape.box(Vector3(0.07, 0.11, 0.07), Vector3(0, 0.52, 0.075), dark.darkened(0.1)))  # the back
			out.append(PetShape.box(Vector3(0.056, 0.15, 0.16), Vector3(0, 0.52, -0.11), head))
			for side: float in [-1.0, 1.0]:  # it flares out to the edge
				out.append(PetShape.box(Vector3(0.046, 0.1, 0.2), Vector3(0, 0.515 + side * 0.062, -0.115), head, Vector3(side * 0.42, 0, 0)))
				out.append(PetShape.box(Vector3(0.026, 0.13, 0.036), Vector3(0, 0.51 + side * 0.09, -0.212), light, Vector3(side * 0.2, 0, 0)))
			out.append(PetShape.box(Vector3(0.028, 0.12, 0.036), Vector3(0, 0.51, -0.222), light))  # the edge
		_:
			out.append(PetShape.box(Vector3(0.15, 0.04, 0.05), Vector3(0, -0.16, 0), WOOD.darkened(0.2)))  # a grip across the end
			out.append(PetShape.box(Vector3(0.07, 0.12, 0.075), Vector3(0, 0.56, 0), dark))
			out.append(PetShape.box(Vector3(0.2, 0.05, 0.05), Vector3(0, 0.625, 0), dark))  # where the foot goes
			out.append(PetShape.box(Vector3(0.19, 0.17, 0.034), Vector3(0, 0.72, -0.006), head))
			out.append(PetShape.box(Vector3(0.14, 0.07, 0.03), Vector3(0, 0.83, -0.012), head.lightened(0.08)))
			out.append(PetShape.box(Vector3(0.075, 0.04, 0.026), Vector3(0, 0.875, -0.016), light))
	if head != PALE:  # tied on, or with gold bands
		out.append(PetShape.box(Vector3(0.1, 0.028, 0.07), Vector3(0, 0.47, 0), cord))
		out.append(PetShape.box(Vector3(0.095, 0.024, 0.068), Vector3(0, 0.435, 0), cord.darkened(0.1)))
	if head == SKY:  # a clear stone set where the head meets the handle
		out.append(PetShape.box(Vector3(0.11, 0.045, 0.045), Vector3(0, 0.545, 0), Color(0.86, 0.97, 1.0), Vector3(PI / 4.0, 0, 0)))
	return out


## How a tool turns during one swing, `at` 0..1: 0 is where the last blow landed, it is raised, and lands again at 1.
## The result goes from -1 (landed) to 1 (raised).
static func swing(at: float) -> float:
	if at < 0.55:
		return lerpf(-1.0, 1.0, smoothstep(0.0, 0.55, at))
	var down := (at - 0.55) / 0.45
	return lerpf(1.0, -1.0, down * down)
