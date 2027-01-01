class_name BiomeTint
extends RefCounted
## S5-1: the colour that grass, moss and leaves take at a place: a mix of the biomes' colours
## (data/biome_tints.json) by how much of each biome is there, so they blend with no edge, and slow
## patches of drier and lusher green. From the world seed and the position alone: every peer sees the
## same. BiomeTintMap hands it to the block shader.

const PATH := "res://data/biome_tints.json"
## The size of the dry and lush patches (blocks).
const PATCH_SIZE := 70.0

var world_seed := 0
var _colors := {}
var _patches := FastNoiseLite.new()


## Not const: a const list read by several threads at once can give the wrong entry (Godot 4.4), and the
## terrain is made on many threads.
static var BIOMES: Array[String] = ["meadow", "grove", "highlands", "coast", "ruinwood", "lightspire", "sandhallow", "dry", "lush"]


func _init(p_seed: int) -> void:
	world_seed = p_seed
	_colors = load_colors()
	_patches.seed = p_seed ^ 0x51f7
	_patches.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_patches.frequency = 1.0 / PATCH_SIZE
	_patches.fractal_octaves = 2


## The colours by name (white for any that is missing or malformed).
static func load_colors() -> Dictionary:
	var raw: Variant = JsonUtil.read_file(PATH)
	var out := {}
	for key: String in BIOMES:
		out[key] = Color.WHITE
		if raw is Dictionary and raw.get(key) is Array and (raw[key] as Array).size() == 3:
			var a: Array = raw[key]
			out[key] = Color(clampf(float(a[0]), 0.0, 2.0), clampf(float(a[1]), 0.0, 2.0), clampf(float(a[2]), 0.0, 2.0))
	return out


## What green is multiplied by at column x, z.
func at(x: int, z: int) -> Color:
	var c: Color = _colors["meadow"]
	c = c.lerp(_colors["grove"], TerrainGenerator.grove_weight(world_seed, x, z))
	c = c.lerp(_colors["highlands"], TerrainGenerator.highland_weight(world_seed, x, z))
	if TerrainGenerator.version >= 6:
		c = c.lerp(_colors["ruinwood"], TerrainGenerator.ruinwood_weight(world_seed, x, z))
		c = c.lerp(_colors["coast"], TerrainGenerator.coast_weight(world_seed, x, z))
	c = c.lerp(_colors["lightspire"], Lightspire.weight(world_seed, x, z))
	if Sandhallow.exists() and Sandhallow.near(world_seed, Vector3(x, 0, z)):
		c = _colors["sandhallow"]
	var p := _patches.get_noise_2d(x, z)
	var patch: Color = _colors["dry"] if p > 0.0 else _colors["lush"]
	return c * Color.WHITE.lerp(patch, smoothstep(0.05, 0.5, absf(p)))


## A size x size picture of at() for the shader: pixel (i, j) is the column `origin` + (i, j) * `step`,
## its colour halved (so 0.5 is "as painted" and up to 2 fits).
func picture(origin: Vector2i, size: int, step: int) -> Image:
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for j in size:
		for i in size:
			var c := at(origin.x + i * step, origin.y + j * step)
			img.set_pixel(i, j, Color(c.r * 0.5, c.g * 0.5, c.b * 0.5))
	return img
