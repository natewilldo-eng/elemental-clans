class_name BlockEffects
extends Node3D
## Sound and particles when a block breaks or is placed, on every peer: it listens to
## BuildingController.block_changed, which fires for live edits only (never for loading a save or a
## snapshot). Effects far from this peer's camera are skipped, and a burst of edits (e.g. a resync)
## plays at most MAX_PER_FRAME effects per frame.
##
## burst() is also used for the dust puff when a player lands from a big fall.

const MAX_DISTANCE := 40.0
const MAX_PER_FRAME := 8
const BREAK_PARTICLES := 14
const PLACE_PARTICLES := 6

## Effects played so far this frame (reset every frame).
var _this_frame := 0
var _by_world := false  # the change being told about was made by the world, not by a player
## Optional: where effects are heard/seen from. Defaults to the viewport's camera.
var listener: Node3D


func attach(building: BuildingController) -> void:
	building.edit_applied.connect(func(delta: Dictionary) -> void: _by_world = int(delta.get("by", -1)) == BuildingController.WORLD_ID)
	building.block_changed.connect(_on_block_changed)


func _process(_delta: float) -> void:
	_this_frame = 0


## Plays the break or place effect for one block change. Returns true if it played. `quiet`: only a small puff, no sound.
func play(pos: Vector3i, old_id: int, new_id: int, quiet: bool = false) -> bool:
	var center := Vector3(pos) + Vector3(0.5, 0.5, 0.5)
	var from: Variant = _listener_position()
	if from != null and center.distance_to(from) > MAX_DISTANCE:
		return false
	if _this_frame >= MAX_PER_FRAME:
		return false
	_this_frame += 1
	var breaking := new_id == TerrainGenerator.AIR
	var block := old_id if breaking else new_id
	var color: Color = BlockLibrary.COLORS.get(block, Color(0.6, 0.6, 0.6))
	color.a = 1.0
	if quiet:
		burst(self, center, color, PLACE_PARTICLES, 1.0, 0.07)
		return true
	if breaking:
		burst(self, center, color, BREAK_PARTICLES, 3.0, 0.11)
	else:
		burst(self, center, color.lightened(0.15), PLACE_PARTICLES, 1.5, 0.07)
	sound(self, center, BlockSfx.pick("break" if breaking else "place", block))
	return true


## One-shot cloud of small cubes of `color` at `at`, freed when done. `spread`: how far from `at` they start.
## `bright`: they shine by themselves (sparks).
static func burst(parent: Node, at: Vector3, color: Color, amount: int, speed: float, size: float, spread: float = 0.35, bright: bool = false) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if bright:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cube.material = mat
	p.mesh = cube
	p.amount = amount
	p.one_shot = true
	p.explosiveness = 1.0
	p.lifetime = 0.35 if bright else 0.7
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3.ONE * spread
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -14, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	p.top_level = true
	p.position = at  # before it is added: that is when the particles start
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	p.finished.connect(p.queue_free)
	return p


## Plays `stream` once at `at` with a little pitch variation, then frees the player.
static func sound(parent: Node, at: Vector3, stream: AudioStream, volume_db: float = 0.0) -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.stream = stream
	a.pitch_scale = randf_range(0.9, 1.1)
	a.volume_db = volume_db
	a.unit_size = 6.0
	a.top_level = true
	parent.add_child(a)
	a.global_position = at
	a.finished.connect(a.queue_free)
	a.play()
	return a


func _on_block_changed(pos: Vector3i, old_id: int, new_id: int) -> void:
	# A cut tree fading away (S6-15) is hundreds of blocks: with a thud for each it sounds like a building site.
	var fading := _by_world and new_id == TerrainGenerator.AIR and (BlockLibrary.is_leaves(old_id) or TreeFaller.is_trunk(old_id))
	if _by_world and BlockLibrary.is_lying(new_id):
		return  # (a felled tree comes down with one thud: TreeFallView)
	if _by_world and (Farming.is_farmland(new_id) or Farming.is_crop(new_id)):
		return  # (fields grow without a sound)
	if not _by_world and (Bucket.takes(new_id) or Bucket.takes(old_id) and new_id == TerrainGenerator.AIR):  # (S21-1: a bucket)
		var from: Variant = _listener_position()
		if from == null or Vector3(pos).distance_to(from) < MAX_DISTANCE:
			burst(self, Vector3(pos) + Vector3(0.5, 0.8, 0.5), Color(0.55, 0.75, 0.95), 18, 1.6, 0.06, 0.4)
			sound(self, Vector3(pos) + Vector3(0.5, 0.8, 0.5), FishingView.splash(), -8.0)
		return
	if new_id == Farming.FARMLAND_WET and Vector3(pos).distance_to(_listener_position() if _listener_position() != null else Vector3(pos)) < MAX_DISTANCE:
		burst(self, Vector3(pos) + Vector3(0.5, 1.5, 0.5), Color(0.55, 0.75, 0.95), 18, 0.6, 0.05, 0.6)
		sound(self, Vector3(pos) + Vector3(0.5, 1.0, 0.5), FishingView.splash(), -10.0)
		return
	play(pos, old_id, new_id, fading)


func _listener_position() -> Variant:
	if listener != null and is_instance_valid(listener):
		return listener.global_position
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam.global_position if cam != null else null
