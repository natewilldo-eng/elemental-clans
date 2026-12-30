class_name StormMurals
extends Node3D
## S22-6, S23-5: five painted stones by the wind towers and on the Eye, which tell of a city that went down into the sea with its lamp still
## burning; and, once the storm is over, what they mean: on still nights lights shine under the sea, far off. A hint at a land to come, and no
## more than that. Only looks: every peer makes them from the seed.

const COUNT := 5
const SIZE := Vector2(3.0, 2.25)
const PIXELS := Vector2i(96, 72)
const READ := 5.0
const DRAWN := 220.0
const LIGHTS := 7

var world_seed := 0
var me: Callable
## Callable() -> float: the hour.
var hour: Callable
## Callable(text): said on a card, once.
var tell: Callable

var _stones: Array[Node3D] = []
var _lights: Array[MeshInstance3D] = []
var _place: Variant = null  # where the lights are
var _tries := 0
var _told := false
var _time := 0.0
var _layer := CanvasLayer.new()
var _words := Label.new()

static var INK := Color("#2b3a55")
static var CLAY := Color("#d9c7a0")
static var GOLD := Color("#f0b84a")
static var SEA := Color("#3f7f8f")
static var RUST := Color("#a5563a")


func setup(p_seed: int) -> void:
	world_seed = p_seed
	if not StormIsles.exists():
		set_process(false)
		return
	_layer.layer = 4
	add_child(_layer)
	HeartView._words_look(_words)
	_layer.add_child(_words)
	_words.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_words.offset_left = 260
	_words.offset_right = -260
	_words.offset_top = -250
	_words.offset_bottom = -160
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_words.add_theme_font_size_override("font_size", 19)
	_words.visible = false
	for i in COUNT:
		var s := _stone(i)
		add_child(s)
		_stones.append(s)


## Where stone `i` (0 to 4: by the four towers, and on the Eye) stands: {pos, yaw}. One reads it with one's back to the middle of the isle.
static func spot(p_seed: int, i: int) -> Dictionary:
	var id := i + 1
	var one: Dictionary = StormIsles.isles(p_seed)[id]
	var face := StormIsles.facing(one)
	var side := Vector2i(-face.y, face.x)
	var c: Vector2i = (one.at as Vector2i) + face * 9 - side * 5 if id == StormIsles.EYE else StormIsles.tower_spot(one) + face * 6 - side * 4
	var y := -INF
	for a in range(-2, 3):
		for b in 3:  # (the ground may rise beside it or before it)
			var g := c + side * a + face * b
			y = maxf(y, StormIsles.surface(p_seed, one, g.x, g.y) + (1.0 if b == 0 else 0.4))
	return {"pos": Vector3(c.x + 0.5, y, c.y + 0.5), "yaw": atan2(face.x, face.y)}


func _stone(i: int) -> Node3D:
	var at := spot(world_seed, i)
	var out := Node3D.new()
	out.position = at.pos
	out.rotation.y = at.yaw
	var slab := StormTowersView._part([PetShape.box(Vector3(SIZE.x + 0.4, SIZE.y + 0.5, 0.36), Vector3(0, SIZE.y * 0.5 + 0.1, 0), Color("#8f8d88")),
		PetShape.box(Vector3(SIZE.x + 0.8, 1.7, 0.8), Vector3(0, -0.55, 0), Color("#7b7a78"))])
	slab.visibility_range_end = DRAWN
	out.add_child(slab)
	var picture := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = SIZE
	picture.mesh = quad
	picture.position = Vector3(0, SIZE.y * 0.5 + 0.18, 0.2)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(paint(i))
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	mat.roughness = 1.0
	picture.material_override = mat
	picture.visibility_range_end = DRAWN
	out.add_child(picture)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(SIZE.x + 0.4, SIZE.y + 0.5, 0.5)
	shape.shape = box
	shape.position.y = SIZE.y * 0.5 + 0.1
	body.add_child(shape)
	out.add_child(body)
	return out


# --- The pictures -----------------------------------------------------------------------------------

static func _dot(img: Image, at: Vector2, r: float, c: Color) -> void:
	for y in range(maxi(0, floori(at.y - r)), mini(PIXELS.y, ceili(at.y + r) + 1)):
		for x in range(maxi(0, floori(at.x - r)), mini(PIXELS.x, ceili(at.x + r) + 1)):
			if Vector2(x, y).distance_to(at) <= r:
				img.set_pixel(x, y, c)


static func _lamp(img: Image, at: Vector2, r: float) -> void:
	for k in 8:
		var d := Vector2.from_angle(TAU * k / 8.0)
		_dot(img, at + d * (r + 2.5), 0.8, GOLD)
	_dot(img, at, r, GOLD)
	_dot(img, at, r * 0.45, Color("#fff3cf"))


static func _waves(img: Image, y: int, rows: int, c: Color) -> void:
	for k in rows:
		for x in PIXELS.x:
			var h := y + k * 7 + roundi(sin(x * 0.22 + k * 1.3) * 2.0)
			for t in 2:
				if h + t < PIXELS.y:
					img.set_pixel(x, h + t, c.darkened(0.08 * k))


static func _city(img: Image, x: int, y: int, c: Color) -> void:
	for i in 7:
		var tall := [9, 14, 11, 22, 12, 16, 8][i] as int
		img.fill_rect(Rect2i(x + i * 7, y - tall, 6, tall), c.lightened(0.07 * (i % 2)))
		_dot(img, Vector2(x + i * 7 + 2.5, y - tall), 2.6, c.lightened(0.07 * (i % 2)))


static func _person(img: Image, x: int, y: int, c: Color) -> void:
	img.fill_rect(Rect2i(x - 1, y - 7, 3, 7), c)
	_dot(img, Vector2(x, y - 9), 1.8, c)


## Picture `i`: clay ground with a border, and flat figures on it.
static func paint(i: int) -> Image:
	var img := Image.create(PIXELS.x, PIXELS.y, false, Image.FORMAT_RGB8)
	img.fill(CLAY)
	for y in PIXELS.y:
		for x in PIXELS.x:
			if TerrainGenerator.roll(771 + i, x / 2, y / 2) < 0.12:
				img.set_pixel(x, y, CLAY.darkened(0.06))
	match i:
		0:  # seven lamps over the land, the sky and the sea
			for k in 7:
				var a := PI + PI * k / 6.0
				_lamp(img, Vector2(48, 46) + Vector2(cos(a) * 36.0, sin(a) * 30.0), 3.0)
			for k in 5:
				_person(img, 28 + k * 10, 52, INK)
			_waves(img, 58, 2, SEA)
		1:  # a harbour city, and its lamp
			_city(img, 22, 46, RUST)
			_lamp(img, Vector2(46, 15), 4.5)
			_waves(img, 50, 3, SEA)
			img.fill_rect(Rect2i(8, 45, 10, 3), INK)
			img.fill_rect(Rect2i(12, 34, 1, 11), INK)
		2:  # the wave, and the doors that shut
			_city(img, 22, 60, RUST)
			_lamp(img, Vector2(46, 30), 4.0)
			_waves(img, 8, 2, SEA)
			for k in 26:
				var a := PI + PI * k / 25.0
				_dot(img, Vector2(46, 60) + Vector2(cos(a) * 33.0, sin(a) * 42.0), 1.3, SEA.lightened(0.25))
		3:  # a line let down from a boat, and light below
			_waves(img, 20, 1, SEA)
			img.fill_rect(Rect2i(36, 15, 22, 4), INK)
			_person(img, 42, 15, INK)
			_person(img, 51, 15, INK)
			for y in range(19, 52, 2):
				img.set_pixel(47, y, INK)
			_dot(img, Vector2(47, 52), 3.0, RUST)
			_city(img, 22, 71, SEA.darkened(0.25))
			_lamp(img, Vector2(74, 56), 3.2)
		_:  # a ring of lights under the sea, seen from high up
			for r in [30.0, 29.0]:
				for k in 90:
					_dot(img, Vector2(48, 40) + Vector2.from_angle(TAU * k / 90.0) * Vector2(r + 8.0, r - 6.0), 0.7, SEA)
			for k in LIGHTS:
				_lamp(img, Vector2(48, 40) + Vector2.from_angle(TAU * k / LIGHTS) * Vector2(22.0, 13.0), 2.4)
			_person(img, 48, 12, INK)
	for x in PIXELS.x:
		for t in 2:
			img.set_pixel(x, t, INK)
			img.set_pixel(x, PIXELS.y - 1 - t, INK)
	for y in PIXELS.y:
		for t in 2:
			img.set_pixel(t, y, INK)
			img.set_pixel(PIXELS.x - 1 - t, y, INK)
	img.generate_mipmaps()
	return img


# --- The lights under the sea -----------------------------------------------------------------------

## The `n`-th place where they might be: far out from the isles, all round.
static func maybe(p_seed: int, n: int) -> Vector2:
	var turn := StormIsles.way(p_seed).angle() + PI * 0.5 + TAU * float(n % 16) / 16.0
	return StormIsles.center(p_seed) + Vector2.from_angle(turn) * (360.0 + 60.0 * floorf(n / 16.0))


## Whether there is deep water all round `at`.
static func is_deep(p_seed: int, at: Vector2) -> bool:
	for d: Vector2 in [Vector2.ZERO, Vector2(34, 0), Vector2(-34, 0), Vector2(0, 34), Vector2(0, -34)]:
		if TerrainGenerator.height_at(p_seed, roundi(at.x + d.x), roundi(at.y + d.y)) > TerrainGenerator.SEA_LEVEL - 5:
			return false
	return true


static func darkness(h: float) -> float:
	return maxf(smoothstep(19.5, 21.0, h), 1.0 - smoothstep(4.0, 5.2, h))


func _make_lights() -> void:
	var glow := GradientTexture2D.new()
	glow.gradient = Gradient.new()
	glow.gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
	glow.gradient.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(1.0, 0.5)
	for k in LIGHTS:
		var m := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * 26.0
		m.mesh = plane
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.disable_fog = true
		mat.albedo_texture = glow
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var at := (_place as Vector2) + Vector2.from_angle(TAU * k / LIGHTS) * 30.0
		m.position = Vector3(at.x, TerrainGenerator.SEA_LEVEL + 1.3, at.y)
		add_child(m)
		_lights.append(m)


func _process(delta: float) -> void:
	_time += delta
	var p: PlayerController = me.call() if me.is_valid() else null
	if p == null:
		return
	var here := StormIsles.here(world_seed, p.global_position)
	_read(p if here else null)
	var dark := darkness(hour.call()) if hour.is_valid() else 0.0
	var shine := dark * clampf((p.global_position.y - 90.0) / 30.0, 0.0, 1.0) if StormIsles.calm_on.has(StormIsles.EYE) else 0.0
	if shine > 0.0 and _place == null and _tries < 48:  # (one place a frame)
		if is_deep(world_seed, maybe(world_seed, _tries)):
			_place = maybe(world_seed, _tries)
			_make_lights()
		_tries += 1
	for k in _lights.size():
		_lights[k].visible = shine > 0.0
		(_lights[k].material_override as StandardMaterial3D).albedo_color = Color(0.45, 0.95, 0.85) * shine * (0.6 + 0.3 * sin(_time * 0.7 + k * 0.9))
	if shine > 0.8 and here and not _lights.is_empty() and not _told:
		_told = true
		if tell.is_valid():
			tell.call(Strings.t("mural.lights"))


## The words of the stone that the player looks at.
func _read(p: PlayerController) -> void:
	var best := -1
	if p != null and not p.riding and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		for i in _stones.size():
			var to := _stones[i].position + Vector3(0, 1.3, 0) - p.head.global_position
			if to.length() < READ and to.normalized().dot(-p.head.global_basis.z) > 0.8 and _stones[i].basis.z.dot(-to) > 0.0:
				best = i
	_words.visible = best >= 0
	if best >= 0:
		_words.text = Strings.t("mural.%d" % (best + 1))
