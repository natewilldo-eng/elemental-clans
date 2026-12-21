class_name DigCracks
extends MeshInstance3D
## S4-3: cracks spreading over the block being broken, in STAGES steps as the hold goes on. A box a
## little larger than a block, see-through but for the dark cracks (drawn in code, like the block
## textures). Only the breaking player sees it. No camera shake.

const STAGES := 5
const SIZE := 32

static var _textures: Array[ImageTexture] = []
var _material: StandardMaterial3D


func _ready() -> void:
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 1.012
	mesh = box
	_material = StandardMaterial3D.new()
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.uv1_scale = Vector3(3, 2, 1)  # BoxMesh lays its six faces out 3 by 2
	material_override = _material
	top_level = true
	visible = false


## Shows cracks on `cell` for a break `fraction` (0..1) of the way done; hides them at 0 or below.
func show_progress(cell: Vector3i, fraction: float) -> void:
	if fraction <= 0.0:
		visible = false
		return
	global_position = Vector3(cell) + Vector3(0.5, 0.5, 0.5)
	_material.albedo_texture = texture_for(stage_for(fraction))
	visible = true


## Which picture (0..STAGES-1) shows for a break `fraction` of the way done.
static func stage_for(fraction: float) -> int:
	return clampi(int(fraction * STAGES), 0, STAGES - 1)


## The cracks picture for `stage` (cached).
static func texture_for(stage: int) -> ImageTexture:
	if _textures.is_empty():
		for s in STAGES:
			_textures.append(ImageTexture.create_from_image(make_image(s)))
	return _textures[clampi(stage, 0, STAGES - 1)]


## Cracks for `stage`: jagged lines from the middle, more and longer with each stage.
static func make_image(stage: int) -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var lines := 3 + stage * 2
	var length := 8 + stage * 4
	for i in lines:
		var p := Vector2(SIZE / 2.0 + rng.randf_range(-3, 3), SIZE / 2.0 + rng.randf_range(-3, 3))
		var angle := rng.randf() * TAU
		for step in length:
			angle += rng.randf_range(-0.7, 0.7)
			p += Vector2(cos(angle), sin(angle))
			for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)]:  # two pixels wide, to show from afar
				img.set_pixel(posmod(int(p.x) + d.x, SIZE), posmod(int(p.y) + d.y, SIZE), Color(0.04, 0.03, 0.02, 0.9))
	return img
