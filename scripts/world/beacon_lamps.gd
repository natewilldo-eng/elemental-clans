class_name BeaconLamps
extends Node
## S25-5: beacon lamps, as blocks: small sisters of the beacon on Hoarfell. Round each the dark mist keeps off and nothing dark appears
## (LightChooser.beacons), fallen snow melts (SnowCover.warm), and on the cold mountain it is as warm as by a fire (ColdWatch). Every peer finds them in
## the world's edits; nothing is sent.

const CLEAR := 24.0
const MELTS := 9
const WARM := 14.0

var building: BuildingController
var lights: LightChooser
var snow: SnowCover
var cells: Dictionary = {}


func setup(p_building: BuildingController, p_lights: LightChooser, p_snow: SnowCover) -> void:
	building = p_building
	lights = p_lights
	snow = p_snow
	if snow != null:
		snow.warm = melts
	for key: Variant in building.edit_log.chunk_keys():
		var edits: Dictionary = building.edit_log.chunk_edits(key)
		for pos: Vector3i in edits:
			if int(edits[pos]) == BlockLibrary.BEACON_LAMP:
				_put(pos, true)
	building.block_changed.connect(func(cell: Vector3i, _old: int, new: int) -> void:
		if new == BlockLibrary.BEACON_LAMP or cells.has(cell):
			_put(cell, new == BlockLibrary.BEACON_LAMP))


func _put(cell: Vector3i, there: bool) -> void:
	if there:
		cells[cell] = true
		if lights != null:
			lights.beacons[cell] = CLEAR
	else:
		cells.erase(cell)
		if lights != null:
			lights.beacons.erase(cell)
	if snow != null:
		for x in range(-MELTS, MELTS + 1):
			for z in range(-MELTS, MELTS + 1):
				snow.changed(cell + Vector3i(x, 0, z))


## Whether the snow in column `c` melts.
func melts(c: Vector2i) -> bool:
	if building != null and Sandhallow.on(building.edit_log.world_seed, c.x, c.y):
		return true  # (S27-1: no snow lies in the desert)
	for cell: Vector3i in cells:
		var far := Vector2(c - Vector2i(cell.x, cell.z)).length()
		if far < MELTS - 0.8 + 0.8 * sin(c.x * 1.7 + c.y * 2.3):  # (with a ragged edge)
			return true
	return false
