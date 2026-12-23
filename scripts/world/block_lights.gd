class_name BlockLights
extends Node3D
## Real light at night from lanterns, torches, the Sunrise Lantern and glowcaps (S4-12). Each peer
## does this on its own (nothing is sent): a small pool of lights (data/lights.json `pool`) is handed
## out, a few times a second, to the light blocks nearest the camera (LightChooser). The rest glow by
## their texture only. Lights fade in at dusk and out at dawn, and fade in when they move.
##
## Where the light blocks are: those the terrain generator places (glowcaps, the shrine's lantern)
## come from SeedVoxelGenerator.take_found() as chunks are built; those players place or break come
## from the edit log at the start and from BuildingController.block_changed after.
##
##   var lights := BlockLights.new()
##   lights.setup(BlockLightData.load_file(registry), building, generator.take_found, hour_fn, eye_fn)

## How long a light takes to fade in or out (seconds).
const FADE := 0.4

var data: BlockLightData
var building: BuildingController
## Callable() -> Array: light blocks the terrain generator has placed since it was last asked
## ([[cell, id], ...]). May be invalid (no terrain).
var found: Callable
## Callable() -> float: the hour now.
var hour: Callable
## Callable() -> Variant: where the camera is (a Vector3), or null if there is none yet.
var eye: Callable
## Optional Callable() -> float: 1 where the sun never reaches (the catacombs): lights burn there at every hour.
var underground: Callable
var chooser := LightChooser.new()
## How many of the pool may be used (GraphicsQuality: fewer on Low). -1: all of them.
var limit := -1

var _lights: Array[OmniLight3D] = []
var _cells: Array = []  # the cell each light is on, or null
var _targets: Array[float] = []  # the energy each light is fading to
var _peaks: Array[float] = []  # the full energy of the block each light is on (sets the fade speed)
var _ranges: Dictionary = {}  # block id -> range
var _timer := 0.0


func setup(p_data: BlockLightData, p_building: BuildingController, p_found: Callable, p_hour: Callable, p_eye: Callable) -> void:
	data = p_data
	building = p_building
	found = p_found
	hour = p_hour
	eye = p_eye
	for id: int in data.kinds:
		_ranges[id] = data.kinds[id].range
	for i in data.pool:
		var l := OmniLight3D.new()
		l.name = "Light%d" % i
		l.shadow_enabled = false
		l.omni_attenuation = 1.0  # bright near, fading to nothing at the edge
		l.light_energy = 0.0
		l.visible = false
		add_child(l)
		_lights.append(l)
		_cells.append(null)
		_targets.append(0.0)
		_peaks.append(1.0)
	if building != null:
		var log := building.edit_log
		for key: Variant in log.chunk_keys():
			var edits: Dictionary = log.chunk_edits(key)
			for pos: Vector3i in edits:
				if data.gives_light(int(edits[pos])):
					chooser.put(pos, int(edits[pos]))
		building.block_changed.connect(_on_block_changed)


## Light blocks the generator placed: [[cell, id], ...]. A cell a player has changed is left to the
## edit (it was taken away, or is tracked as an edit already).
func add_found(list: Array) -> void:
	for e: Array in list:
		var cell: Vector3i = e[0]
		if building == null or building.edit_log.get_block(cell) == WorldEditLog.NO_EDIT:
			chooser.put(cell, int(e[1]))


## Hands the lights out again now (normally every data.update_seconds).
func refresh() -> void:
	if found.is_valid():
		add_found(found.call())
	var strength := data.strength_at(float(hour.call())) if hour.is_valid() else 0.0
	if underground.is_valid():
		strength = maxf(strength, float(underground.call()))
	var at: Variant = eye.call() if eye.is_valid() else null
	var pick: Array[Vector3i] = []
	if strength > 0.0 and at is Vector3:
		var lit: Array = _cells.filter(func(c: Variant) -> bool: return c != null)
		pick = chooser.choose(at, _lights.size() if limit < 0 else mini(limit, _lights.size()), data.reach, _ranges, lit)
	var wanted := {}
	for c in pick:
		wanted[c] = true
	var free: Array[int] = []
	for i in _lights.size():
		if _cells[i] != null and wanted.has(_cells[i]):
			wanted.erase(_cells[i])  # stays where it is
		else:
			free.append(i)
	for c: Vector3i in wanted:  # (in the order chosen: best first)
		var i: int = free.pop_front()
		var kind: Dictionary = data.kinds[chooser.get_id(c)]
		var l := _lights[i]
		l.position = Vector3(c) + Vector3(0.5, float(kind.height), 0.5)
		l.light_color = kind.color
		l.omni_range = float(kind.range)
		l.light_energy = 0.0  # fades in where it now is
		_peaks[i] = maxf(0.01, float(kind.energy))
		l.visible = true
		_cells[i] = c
	for i in free:
		if _cells[i] != null and not pick.has(_cells[i]):
			_cells[i] = null
	for i in _lights.size():
		_targets[i] = float(data.kinds[chooser.get_id(_cells[i])].energy) * strength if _cells[i] != null else 0.0


## The cells that have a light now (for tests and /lights).
func lit_cells() -> Array:
	return _cells.filter(func(c: Variant) -> bool: return c != null)


## How far each light block's light reaches: block id -> blocks (S4-15: the dark mist keeps out of it).
func ranges() -> Dictionary:
	return _ranges


func _process(delta: float) -> void:
	if data == null:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = data.update_seconds
		refresh()
	for i in _lights.size():
		var l := _lights[i]
		l.light_energy = move_toward(l.light_energy, _targets[i], _peaks[i] / FADE * delta)
		l.visible = l.light_energy > 0.001 or _targets[i] > 0.0


func _on_block_changed(pos: Vector3i, _old: int, new_id: int) -> void:
	if data.gives_light(new_id):
		chooser.put(pos, new_id)
	else:
		chooser.remove(pos)
