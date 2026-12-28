class_name ChristmasSync
extends Node
## S6-10: Christmas in the world. The HOST goes by its own calendar (Christmas): while it is the season it snows, the
## Christmas things can be made and put up, and villages dress their squares. When it is over (6 January) everything
## festive is taken down again, and what is still in a present goes back to whoever wrapped it.
##
##   C -> H   req_christmas()                      is it Christmas here?
##   C -> H   req_trim(cell, item)                 hang that on the tree there
##   C -> H   req_present_look(cell)               look in a present: wrap one's own, or unwrap it
##   C -> H   req_present_put(cell, slot)          that stack of one's pack goes in
##   C -> H   req_present_label(cell, name, words) who it is for ("": anybody), and a few words
##   C -> H   req_present_back(cell)               take everything out again
##   H -> C   christmas_now(on, tags, snows)        tags: {cell: what the present's label says}
##   H -> C   present_now(cell, info)              one's own present: {items: [[item, count]], to, words, names}
##   H -> C   christmas_told(what, params)         a message (TOLD)

## The season has begun or ended here (or is known now).
signal changed(on: bool)
## On this peer: its own present, to wrap.
signal wrapping(cell: Vector3i, info: Dictionary)
## On this peer: a message to show.
signal told(text: String)

const SLOTS := 6
const REACH := 6.5
const MAX_PRESENTS := 256
const MAX_PEOPLE := 32
const MAX_WORDS := 60
const CHECK_SECONDS := 3.0
## S7-7: a village is dressed for no longer than this in one frame (microseconds; always one thing).
const DRESS_USEC := 1500
const TAG_WITHIN := 9.0
const FOR_ALL := ""
const TOLD := {"not_yours": "christmas.not_yours", "not_yet": "christmas.not_yet", "no_space": "christmas.no_space", "opened": "christmas.opened",
	"opened_words": "christmas.opened_words", "too_far": "christmas.too_far", "gone": "christmas.gone", "someone_elses": "christmas.someone_elses",
	"too_many": "christmas.too_many", "nothing_held": "christmas.nothing_held", "present_no_room": "christmas.present_no_room",
	"present_empty": "christmas.present_empty", "not_kind": "christmas.not_kind", "wrapped": "christmas.wrapped", "wrapped_for": "christmas.wrapped_for"}

var building: BuildingController
var is_host := true
var on := false
## HOST. Callable(peer) -> Node3D: that player's body, or null.
var player_for: Callable
## HOST. Callable(peer) -> String: their player ID.
var id_for: Callable
## HOST. Callable(peer) -> String: what they are called.
var name_for: Callable
## HOST. Callable(player ID) -> Inventory or null: their pack, also while they are away.
var pack_of: Callable
## HOST. Callable(peer) -> bool: may they ask for something again already? Optional.
var allow: Callable
## HOST. Callable() -> Dictionary: today {year, month, day} (tests set their own).
var today: Callable = Time.get_date_dict_from_system
## HOST, /christmas on: as if it were Christmas Day.
var forced := false
## HOST, optional.
var villages: VillageSync
## Optional (tests): Callable(peer, method, args) instead of RPCs.
var transport: Callable

## S18-4. Every peer: snow falls instead of rain (it is winter, or this world has snow all year), and that has changed.
var snows := false
signal snow_changed(snows: bool)
## HOST. This world has snow all year (the host's choice, F2; saved).
var snow_always := false
## HOST. Cell -> {from, from_name, to, to_name, words, inv: Inventory}: the presents with something in them.
var presents: Dictionary = {}
## HOST. Player ID -> Array of Inventory: what is to go back to them and did not fit yet.
var owed: Dictionary = {}
## HOST. Village id -> [[cell, block], ...] put up there.
var dressed: Dictionary = {}
## HOST. Player ID -> name, of everybody seen in the season.
var people: Dictionary = {}
## Every peer: cell -> what the label says.
var tags: Dictionary = {}

## HOST. The villages being dressed: [{id, cells: [[cell, block, belongs to the stable]], free: Array of bool, at, stable}].
var _dressing: Array[Dictionary] = []
var _labels: Dictionary = {}
var _since := 0.0
var _since_look := 0.0


func setup(p_building: BuildingController, host_mode: int, saved: Variant = null) -> void:
	building = p_building
	is_host = host_mode == 1
	if not is_host:
		_send(1, &"req_christmas", [])
		return
	var before := building.keep_block
	building.keep_block = func(cell: Vector3i) -> String:
		var why: String = str(before.call(cell)) if before.is_valid() else ""
		return why if why != "" else why_kept(cell)
	load_saved(saved)
	on = _is_season()
	building.festive = on
	if not on:
		take_down()
	_retag()
	changed.emit(on)
	_look_for_snow()


## HOST. Whether it snows now, by the calendar and the host's choice.
func _look_for_snow() -> void:
	var now := on or snow_always or Christmas.is_winter(today.call())
	if now != snows:
		snows = now
		_retag()
		snow_changed.emit(snows)


## HOST. Snow all year, or only in winter.
func set_snow_always(always: bool) -> void:
	snow_always = always
	_look_for_snow()


func _is_season() -> bool:
	return forced or Christmas.is_season(today.call())


func _may_unwrap() -> bool:
	return forced or Christmas.may_unwrap(today.call())


func _process(delta: float) -> void:
	if building == null:
		return
	_since_look += delta
	if _since_look >= 0.4:
		_since_look = 0.0
		_show_tags()
	if not _dressing.is_empty():
		_dress_on(DRESS_USEC)
	_since += delta
	if is_host and _since >= CHECK_SECONDS:
		_since = 0.0
		tick(true)


## HOST. Follows the calendar, dresses villages that have woken, and gives back what is owed. `gradually`: a village
## is dressed a little each frame.
func tick(gradually := false) -> void:
	var now := _is_season()
	if now != on:
		on = now
		building.festive = on
		if not on:
			take_down()
		_retag()
		changed.emit(on)
	_look_for_snow()
	if on:
		for peer: int in building.inventories:
			var id := _id(peer)
			if people.has(id) or people.size() < MAX_PEOPLE:
				people[id] = _name(peer)
		if villages != null:
			for id: String in villages.awake:
				if not dressed.has(id):
					_dress(id)
			if not gradually:
				_dress_on()
	for id: String in owed.keys():
		var left: Array = owed[id]
		owed.erase(id)
		for inv: Inventory in left:
			_give_back(id, inv)


# --- The end of the season --------------------------------------------------------------------------

## HOST. Everything festive in the world goes; what is in presents goes back to who wrapped them.
func take_down() -> void:
	_dressing.clear()
	for cell: Vector3i in presents.keys():
		_empty(cell)
	for id: String in dressed:
		for e: Array in dressed[id]:
			var cell: Vector3i = e[0]
			if building.block_at(cell) == e[1]:  # (a player may have built something else there)
				building.world_edit(cell, TerrainGenerator.block_at(building.edit_log.world_seed, cell.x, cell.y, cell.z))
	dressed.clear()
	var cells: Array[Vector3i] = []
	for key: Vector3i in building.edit_log.chunk_keys():
		var edits: Dictionary = building.edit_log.chunk_edits(key)
		for cell: Vector3i in edits:
			if FestiveShapes.has(int(edits[cell])) and not FestiveShapes.all_year(int(edits[cell])):  # (those stand all year)
				cells.append(cell)
	for cell in cells:
		building.world_edit(cell, TerrainGenerator.AIR)


## HOST. The present at `cell` is no more: its things go back.
func _empty(cell: Vector3i) -> void:
	var p: Dictionary = presents[cell]
	presents.erase(cell)
	_give_back(p.from, p.inv)


func _give_back(id: String, inv: Inventory) -> void:
	var pack: Inventory = pack_of.call(id) if pack_of.is_valid() else null
	if pack != null:
		_pour(inv, pack)
	if not inv.is_empty():
		owed[id] = (owed.get(id, []) as Array) + [inv]


## As much of `from` as fits goes into `to`. True if that was all.
static func _pour(from: Inventory, to: Inventory) -> bool:
	for i in SLOTS:
		from.send_to(i, to)
	return from.is_empty()


# --- Villages ---------------------------------------------------------------------------------------

## What a village's square is dressed with: {cell from its middle (y 1 stands on the ground): block}. Kept off the ways
## people walk (tests/test_christmas.gd): a tree, a snowman, and a little stable with a star over it.
static func village_things() -> Dictionary:
	var out := {TREE_AT: FestiveShapes.TREE + 7, SNOWMAN_AT: FestiveShapes.SNOWMAN}
	for x: int in [0, 2]:
		for y in [0, 1]:
			for z in 2:
				out[STABLE_AT + Vector3i(x, y, z)] = BlockLibrary.FENCE
	for x in 3:
		for z in 2:
			out[STABLE_AT + Vector3i(x, 2, z)] = BlockLibrary.PLANK_SLAB
	out[STABLE_AT + Vector3i(1, 0, 0)] = FestiveShapes.CANDLE
	out[STABLE_AT + Vector3i(1, 3, 0)] = FestiveShapes.STAR
	return out

const TREE_AT := Vector3i(-6, 1, 3)
const SNOWMAN_AT := Vector3i(6, 1, -3)
const STABLE_AT := Vector3i(4, 1, 1)


## HOST. Once a season, and only where nobody has built or dug.
func _dress(id: String) -> void:
	var o: Vector3i = villages.awake[id].origin
	var things := village_things()
	dressed[id] = []
	var cells: Array = things.keys().map(func(at: Vector3i) -> Array: return [o + at, things[at], at != TREE_AT and at != SNOWMAN_AT])
	_dressing.append({"id": id, "cells": cells, "free": [], "at": 0, "stable": true})


## HOST. Goes on with the villages being dressed, for about `usec` microseconds (0: until they are done). First it looks
## whether each place is free, then the things go up; the stable only if there is room for all of it.
func _dress_on(usec := 0) -> void:
	var start := Time.get_ticks_usec()
	while not _dressing.is_empty():
		var d := _dressing[0]
		if d.free.size() < d.cells.size():
			var c: Array = d.cells[d.free.size()]
			var cell: Vector3i = c[0]
			var made := TerrainGenerator.block_at(building.edit_log.world_seed, cell.x, cell.y, cell.z)
			var free := building.block_at(cell) == made and made in [TerrainGenerator.AIR, TerrainGenerator.FLOWER]
			d.free.append(free)
			d.stable = d.stable and (free or not c[2])
		elif d.at < d.cells.size():
			var c: Array = d.cells[d.at]
			var still: bool = building.block_at(c[0]) in [TerrainGenerator.AIR, TerrainGenerator.FLOWER]  # (nobody built here since)
			if still and d.free[d.at] and (d.stable or not c[2]) and building.world_edit(c[0], c[1]).ok:
				dressed[d.id].append([c[0], c[1]])
			d.at += 1
		else:
			_dressing.pop_front()
			continue
		if usec > 0 and Time.get_ticks_usec() - start >= usec:
			return


## HOST. A Christmas line for a village person now and then, or "".
func line_for(rng: RandomNumberGenerator) -> String:
	var lines: Array = Christmas.data().get("people", [])
	return str(lines[rng.randi_range(0, lines.size() - 1)]) if on and not lines.is_empty() and rng.randf() < 0.3 else ""


# --- Trees ------------------------------------------------------------------------------------------

## The block the tree `id` becomes with `item` on it, or -1 if that is no tree, no trimming, or there already.
static func trimmed(id: int, item: String) -> int:
	if not FestiveShapes.is_tree(id) or not Christmas.TRIMMINGS.has(item):
		return -1
	var bit: int = Christmas.TRIMMINGS[item]
	return -1 if (id - FestiveShapes.TREE) & bit else id + bit


func request_trim(cell: Vector3i, item: String) -> void:
	_ask(&"req_trim", [cell, item])


## HOST. Returns whether it hangs there now.
func handle_trim(peer: int, cell: Variant, item: Variant) -> bool:
	if not cell is Vector3i or not item is String or not on or not _near(peer, cell):
		return false
	var to := trimmed(building.block_at(cell), item)
	var inv: Inventory = building.inventories.get(peer)
	if to < 0 or inv == null or inv.count(item) < 1 or not building.world_edit(cell, to).ok:
		return false
	inv.remove(item, 1)
	return true


# --- Presents ---------------------------------------------------------------------------------------

## HOST. "present_full" while there is something in the present at `cell`, else "".
func why_kept(cell: Vector3i) -> String:
	return "present_full" if presents.has(cell) else ""


func request_look(cell: Vector3i) -> void:
	_ask(&"req_present_look", [cell])


func request_put(cell: Vector3i, slot: int) -> void:
	_ask(&"req_present_put", [cell, slot])


func request_label(cell: Vector3i, to: String, words: String) -> void:
	_ask(&"req_present_label", [cell, to, words])


func request_back(cell: Vector3i) -> void:
	_ask(&"req_present_back", [cell])


## HOST. Returns "" or why not.
func handle_look(peer: int, cell: Variant) -> String:
	var why := _why_not(peer, cell)
	if why == "malformed":
		return why
	if why == "" and _is_own(peer, cell):
		_show(peer, cell)
		return ""
	if why == "":
		why = _unwrap(peer, cell)
	if why != "":
		_say(peer, why, {"name": presents[cell].to_name} if why == "not_yours" else {})
	return why


## HOST. All or nothing: everything in it goes into the pack, and the present is gone.
func _unwrap(peer: int, cell: Vector3i) -> String:
	var p: Dictionary = presents[cell]
	if p.to != FOR_ALL and p.to != _id(peer):
		return "not_yours"
	if not _may_unwrap():
		return "not_yet"
	var pack: Inventory = building.inventories[peer]
	if not _pour((p.inv as Inventory).duplicate_inventory(), pack.duplicate_inventory()):
		return "no_space"
	var what := ", ".join(_items(p.inv).map(func(e: Array) -> String: return "%d %s" % [e[1], building.registry.display_name(e[0])]))
	presents.erase(cell)
	_pour(p.inv, pack)
	building.world_edit(cell, TerrainGenerator.AIR)
	_retag()
	_say(peer, "opened_words" if p.words != "" else "opened", {"name": p.from_name, "words": p.words, "items": what})
	return ""


## HOST. Returns "" or why not.
func handle_put(peer: int, cell: Variant, slot: Variant) -> String:
	var why := _why_not(peer, cell)
	if why == "malformed" or not slot is int:
		return "malformed"
	if why == "" and not _is_own(peer, cell):
		why = "someone_elses"
	if why == "" and not presents.has(cell) and presents.size() >= MAX_PRESENTS:
		why = "too_many"
	if why == "":
		var pack: Inventory = building.inventories[peer]
		if slot < 0 or slot >= Inventory.SLOT_COUNT or pack.slot(slot).is_empty():
			why = "nothing_held"
		else:
			var p: Dictionary = presents.get(cell, {"from": _id(peer), "from_name": _name(peer), "to": FOR_ALL, "to_name": "", "words": "",
				"inv": Inventory.new(building.registry, SLOTS)})
			if pack.send_to(slot, p.inv):
				presents[cell] = p
				_retag()
			else:
				why = "present_no_room"
	if why != "":
		_say(peer, why)
		return why
	_show(peer, cell)
	return ""


## HOST. Returns "" or why not.
func handle_label(peer: int, cell: Variant, to: Variant, words: Variant) -> String:
	var why := _why_not(peer, cell)
	if why == "malformed" or not to is String or not words is String:
		return "malformed"
	var clean := SignSync.tidy(words).left(MAX_WORDS)
	if why == "" and not _is_own(peer, cell):
		why = "someone_elses"
	if why == "" and not presents.has(cell):
		why = "present_empty"
	if why == "" and PetNames.is_unkind(clean):
		why = "not_kind"
	if why != "":
		_say(peer, why)
		return why
	var p: Dictionary = presents[cell]
	p.words = clean
	p.to = FOR_ALL
	p.to_name = ""
	for id: String in people:
		if to != "" and people[id] == to and id != p.from:
			p.to = id
			p.to_name = to
	_retag()
	_say(peer, "wrapped_for" if p.to != FOR_ALL else "wrapped", {"name": p.to_name})
	return ""


## HOST. Whoever wrapped it takes out what fits.
func handle_back(peer: int, cell: Variant) -> String:
	var why := _why_not(peer, cell)
	if why == "malformed":
		return why
	if why == "" and not _is_own(peer, cell):
		why = "someone_elses"
	if why == "" and presents.has(cell):
		if _pour(presents[cell].inv, building.inventories[peer]):
			presents.erase(cell)
			_retag()
		else:
			why = "no_space"
	if why != "":
		_say(peer, why)
		return why
	_show(peer, cell)
	return ""


## True if `peer` wrapped the present at `cell`, or nobody has yet.
func _is_own(peer: int, cell: Vector3i) -> bool:
	return not presents.has(cell) or presents[cell].from == _id(peer)


func _why_not(peer: int, cell: Variant) -> String:
	if not cell is Vector3i or building.inventories.get(peer) == null:
		return "malformed"
	if not _near(peer, cell):
		return "too_far"
	return "" if FestiveShapes.is_present(building.block_at(cell)) else "gone"


func _near(peer: int, cell: Vector3i) -> bool:
	var body: Variant = player_for.call(peer) if player_for.is_valid() else null
	return body is Node3D and is_instance_valid(body) \
		and ((body as Node3D).global_position + Vector3(0, 1.6, 0)).distance_to(Vector3(cell) + Vector3.ONE * 0.5) <= REACH


func _show(peer: int, cell: Vector3i) -> void:
	var p: Dictionary = presents.get(cell, {})
	var me := _id(peer)
	var names: Array = []
	for id: String in people:
		if id != me and not people[id] in names:
			names.append(people[id])
	_tell(peer, &"present_now", [cell, {"items": _items(p.inv) if not p.is_empty() else [], "to": p.get("to_name", ""), "words": p.get("words", ""), "names": names}])


static func _items(inv: Inventory) -> Array:
	var out: Array = []
	for i in SLOTS:
		var s := inv.slot(i)
		if not s.is_empty():
			out.append([str(s.item), int(s.count)])
	return out


func _id(peer: int) -> String:
	return id_for.call(peer) if id_for.is_valid() else ""


func _name(peer: int) -> String:
	var called := SignSync.tidy(str(name_for.call(peer))).left(24) if name_for.is_valid() else ""
	return called if called != "" and not PetNames.is_unkind(called) else Strings.t("village.friend")


## HOST. Works out the labels anew and tells everyone how things stand.
func _retag() -> void:
	tags = {}
	for cell: Vector3i in presents:
		var p: Dictionary = presents[cell]
		tags[cell] = Strings.t("christmas.tag", {"to": p.to_name, "from": p.from_name}) if p.to != FOR_ALL else Strings.t("christmas.tag_all", {"from": p.from_name})
	_since_look = 1.0
	for other: int in building.inventories:
		if other != BuildingController.LOCAL_PLAYER_ID:
			_send(other, &"christmas_now", [on, tags, snows])


func _show_tags() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	for cell: Vector3i in _labels.keys():
		if tags.get(cell, "") != (_labels[cell] as Label3D).text or cam == null or cam.global_position.distance_to(Vector3(cell)) > TAG_WITHIN:
			_labels[cell].queue_free()
			_labels.erase(cell)
	if cam == null:
		return
	for cell: Vector3i in tags:
		if not _labels.has(cell) and cam.global_position.distance_to(Vector3(cell)) <= TAG_WITHIN:
			var l := Label3D.new()
			l.text = tags[cell]
			l.font_size = 40
			l.pixel_size = 0.004
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.outline_size = 10
			l.position = Vector3(cell) + Vector3(0.5, 0.95, 0.5)
			add_child(l)
			_labels[cell] = l


# --- Saving -----------------------------------------------------------------------------------------

## HOST. Saved as "christmas".
func to_save() -> Dictionary:
	_dress_on()  # (a village half dressed would stay so)
	var out := {"presents": [], "owed": {}, "dressed": {}, "people": people.duplicate(), "snow_always": snow_always}
	for c: Vector3i in presents:
		var p: Dictionary = presents[c]
		out.presents.append({"pos": [c.x, c.y, c.z], "from": p.from, "from_name": p.from_name, "to": p.to, "to_name": p.to_name, "words": p.words,
			"items": (p.inv as Inventory).to_dict()})
	for id: String in owed:
		out.owed[id] = (owed[id] as Array).map(func(inv: Inventory) -> Dictionary: return inv.to_dict())
	for id: String in dressed:
		out.dressed[id] = (dressed[id] as Array).map(func(e: Array) -> Array: return [e[0].x, e[0].y, e[0].z, e[1]])
	return out


## HOST. Takes to_save()'s data, skipping anything malformed.
func load_saved(d: Variant) -> void:
	if not d is Dictionary:
		return
	snow_always = d.get("snow_always") is bool and d.snow_always
	if d.get("people") is Dictionary:
		for id: Variant in d.people:
			if id is String and d.people[id] is String and people.size() < MAX_PEOPLE:
				people[id] = d.people[id]
	if d.get("presents") is Array:
		for e: Variant in d.presents:
			if not e is Dictionary or not e.get("items") is Dictionary or _numbers(e.get("pos"), 3).is_empty() or presents.size() >= MAX_PRESENTS:
				continue
			var inv := Inventory.from_dict(e.items, building.registry, SLOTS)
			var at := _numbers(e.pos, 3)
			if not inv.is_empty():
				presents[Vector3i(at[0], at[1], at[2])] = {"from": str(e.get("from", "")), "from_name": str(e.get("from_name", "")), "to": str(e.get("to", "")),
					"to_name": str(e.get("to_name", "")), "words": str(e.get("words", "")), "inv": inv}
	if d.get("owed") is Dictionary:
		for id: Variant in d.owed:
			if id is String and d.owed[id] is Array:
				var list: Array = []
				for one: Variant in d.owed[id]:
					if one is Dictionary:
						list.append(Inventory.from_dict(one, building.registry, SLOTS))
				owed[id] = list
	if d.get("dressed") is Dictionary:
		for id: Variant in d.dressed:
			if id is String and d.dressed[id] is Array:
				var cells: Array = []
				for one: Variant in d.dressed[id]:
					var n := _numbers(one, 4)
					if not n.is_empty():
						cells.append([Vector3i(n[0], n[1], n[2]), n[3]])
				dressed[id] = cells


## `v` as `count` whole numbers, or [] if it is not that.
static func _numbers(v: Variant, count: int) -> Array[int]:
	var out: Array[int] = []
	if v is Array and (v as Array).size() == count and (v as Array).all(func(x: Variant) -> bool: return (x is float or x is int) and is_finite(float(x))):
		for x: Variant in v:
			out.append(int(x))
	return out


# --- Messages ---------------------------------------------------------------------------------------

func _ask(method: StringName, args: Array) -> void:
	if is_host:
		_handle(BuildingController.LOCAL_PLAYER_ID, method, args)
	else:
		_send(1, method, args)


func _handle(peer: int, method: StringName, args: Array) -> void:
	match method:
		&"req_trim":
			handle_trim(peer, args[0], args[1])
		&"req_present_look":
			handle_look(peer, args[0])
		&"req_present_put":
			handle_put(peer, args[0], args[1])
		&"req_present_label":
			handle_label(peer, args[0], args[1], args[2])
		&"req_present_back":
			handle_back(peer, args[0])


func _from_guest(method: StringName, args: Array) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_host and building != null and building.inventories.has(sender) and (not allow.is_valid() or allow.call(sender)):
		_handle(sender, method, args)


@rpc("any_peer", "call_remote", "reliable")
func req_christmas() -> void:
	if is_host and building != null:
		_send(multiplayer.get_remote_sender_id(), &"christmas_now", [on, tags, snows])


@rpc("any_peer", "call_remote", "reliable")
func req_trim(cell: Variant, item: Variant) -> void:
	_from_guest(&"req_trim", [cell, item])


@rpc("any_peer", "call_remote", "reliable")
func req_present_look(cell: Variant) -> void:
	_from_guest(&"req_present_look", [cell])


@rpc("any_peer", "call_remote", "reliable")
func req_present_put(cell: Variant, slot: Variant) -> void:
	_from_guest(&"req_present_put", [cell, slot])


@rpc("any_peer", "call_remote", "reliable")
func req_present_label(cell: Variant, to: Variant, words: Variant) -> void:
	_from_guest(&"req_present_label", [cell, to, words])


@rpc("any_peer", "call_remote", "reliable")
func req_present_back(cell: Variant) -> void:
	_from_guest(&"req_present_back", [cell])


@rpc("authority", "call_remote", "reliable")
func christmas_now(p_on: Variant, p_tags: Variant, p_snows: Variant) -> void:
	if not p_on is bool or not p_tags is Dictionary or not p_snows is bool:
		return
	tags = {}
	for cell: Variant in p_tags:
		if cell is Vector3i and p_tags[cell] is String:
			tags[cell] = p_tags[cell]
	if on != p_on:
		on = p_on
		changed.emit(on)
	if snows != p_snows:
		snows = p_snows
		snow_changed.emit(snows)


@rpc("authority", "call_remote", "reliable")
func present_now(cell: Variant, info: Variant) -> void:
	if cell is Vector3i and info is Dictionary and info.get("items") is Array and info.get("names") is Array:
		wrapping.emit(cell, info)


@rpc("authority", "call_remote", "reliable")
func christmas_told(what: Variant, params: Variant) -> void:
	if what is String and params is Dictionary and TOLD.has(what):
		told.emit(Strings.t(TOLD[what], params))


func _say(peer: int, what: String, params: Dictionary = {}) -> void:
	_tell(peer, &"christmas_told", [what, params])


func _tell(peer: int, method: StringName, args: Array) -> void:
	if peer == BuildingController.LOCAL_PLAYER_ID and not transport.is_valid():
		callv(method, args)
	else:
		_send(peer, method, args)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
