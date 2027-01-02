class_name InteractPrompt
extends CanvasLayer
## Look at a note, a carving or a chest (StructureSync), the cat (PetSync), an NPC (NpcSync) or a memory stone
## (MemorySync), and press E. A prompt under the crosshair says what E will do; notes open in a panel
## (E or Esc closes it), chests ask the host and say what was inside, the cat stays, comes along or
## is comforted, NPCs talk (their lines show in the DialogueBox), and memory stones open the
## MemoryPanel. Messages about the cat (lost, home again...) show here too.
## A bed (BlockLibrary.BED) you look at offers sleep once evening comes (SleepSync).
## A door or gate you look at opens or shuts (S4-2, BuildingController.request_toggle).

## The player chose to lie down in the bed at `cell` (just before asking the host).
signal bed_chosen(cell: Vector3i)
## The player opens the chest (BlockLibrary.CHEST) at `cell`.
signal chest_chosen(cell: Vector3i)
## The player gives light to the heartstone at `cell` (S22-1).
signal heartstone_chosen(cell: Vector3i)
## S23-1: the pet post: the player's pets, to choose who comes along.
signal vane_chosen
signal wind_tower_chosen(cell: Vector3i)
signal deep_door_chosen(cell: Vector3i)
signal bell_chosen(cell: Vector3i)
signal pet_post_chosen
## The player opens the waystone at `cell` (S7-13).
signal waystone_chosen(cell: Vector3i)
## The player writes on the sign at `cell` (S6-8).
signal sign_chosen(cell: Vector3i)
## The player reads the board of village `id` (S9-5).
signal board_chosen(id: String)
## The player looks at the present at `cell`, or hangs what they hold on the tree there (S6-10).
signal festive_chosen(cell: Vector3i)
## The player here has opened a note, a carving or a book (StructureSync.spots).
signal note_opened(key: String)
## The player here wants to see what resident `key` of a village has to swap.
signal trade_chosen(key: String)
## E was pressed with nothing to interact with in view (the world opens the inventory).
signal nothing_in_view

## How often it looks at what is in front of the player.
const LOOK_SECONDS := 0.045
const MESSAGE_SECONDS := 5.0
const MESSAGE_WIDTH := 720.0
## The page of a note or book: over the hearts (6), under the break screen (30). Books have longer texts.
const PAGE_LAYER := 7
const NOTE_WIDTH := 460.0
const BOOK_WIDTH := 680.0
## How far away a door or gate can be opened.
const DOOR_REACH := 5.0

var _sync: StructureSync
var _pet: PetSync
## S6-5: caring for pets (null: none).
var care: PetCareSync
## S6-8: chairs to sit on (null: none).
var chairs: SeatSync
## S6-9: the favors of village people (null: none).
var villages: VillageSync
## S8-1: what they swap (null: nothing).
var trades: TradeSync
## S6-19: handing things to other players (null: nobody else).
var giving: GiveSync
## Callable() -> int: the hotbar slot that is selected. Needed for `giving`.
var held_slot: Callable
## Callable(peer) -> String: a player's name. Needed for `giving`.
var name_of: Callable
var _person := 0  # the player in view while something is held, or 0
## The pack of the player here (null: unknown).
var pack: Inventory
var _npc: NpcSync
var _memory: MemorySync
## Callable() -> String: the item in the selected hotbar slot (a treat is given to the cat). Optional.
var held_item: Callable
## Optional: the mirrors of the old cities' light puzzles (S5-11): E or a right click turns one.
var puzzles: PuzzleSync
## Optional: the jeeps (S5-14): put parts in, get in, get out.
var jeep: JeepFleet
## Optional: the planes (S20-4): the same.
var planes: PlaneFleet
## Optional: the boats (S7-18): get in, get out, take one up.
var boats: BoatSync
## S18-3.
var runs: SledRuns
## And the sleds (S15-4).
var sleds: BoatSync
## S24-4: holding on to bellfins, or null.
var fins: FinSync
## S25-4: riding, or null.
var rides: RideSync
var _riding_for := 0.0
## So long a rider is told how to get down, in seconds.
const RIDE_TOLD := 6.0
## And the submarines (S24-4).
var subs: BoatSync
## And the sand skiffs (S27-2).
var skiffs: BoatSync
## S7-0.
var sleigh: SleighSync
## S7-10.
var lantern: LanternSync
## S13-1.
var heart: HeartSync
var ending: EndingSync
## S7-6.
var tapes: TapeSync
## Optional: the waystones' names (S7-13).
var waystones: WaystoneSync
## Optional: beds you look at can be slept in (S3-11).
var sleep: SleepSync
## Optional: doors and gates you look at open and shut (S4-2).
var building: BuildingController
var _camera: Camera3D
var _voxel_tool: VoxelTool
var _prompt: Label
var _message: Label
var _note: PanelContainer
var _note_title: Label
var _note_text: Label
var _target: Dictionary = {}
var _since_look := 1.0
var _message_left := 0.0
## The chest whose contents the message is showing: its prompt ("The chest is empty.") waits until the
## message is gone, so the two never show at once.
var _found_key := ""


## Call once before adding to the tree. `terrain` hides notes and chests behind walls (null: never).
## `pet` may be null (no cat), `npc` too (nobody to talk to), and `memory` (no memory stones).
func setup(sync: StructureSync, camera: Camera3D, terrain: VoxelTerrain, pet: PetSync = null, npc: NpcSync = null,
		memory: MemorySync = null) -> void:
	_sync = sync
	_memory = memory
	_pet = pet
	_npc = npc
	_camera = camera
	if terrain != null:
		_voxel_tool = terrain.get_voxel_tool()


func _ready() -> void:
	_prompt = _centered_label(48)
	_message = _centered_label(84)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # (a long one ran off both sides of the screen)
	_message.offset_left = -MESSAGE_WIDTH / 2.0
	_message.offset_right = MESSAGE_WIDTH / 2.0

	_note = PanelContainer.new()
	_note.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_note.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_note.grow_vertical = Control.GROW_DIRECTION_BOTH
	_note.visible = false
	HavenLook.dress(_note, 24)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_note.add_child(column)
	_note_title = Label.new()
	_note_title.add_theme_font_size_override("font_size", 24)
	_note_title.add_theme_color_override("font_color", Color(0.25, 0.18, 0.1))
	column.add_child(_note_title)
	_note_text = Label.new()
	_note_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note_text.custom_minimum_size = Vector2(NOTE_WIDTH, 0)
	_note_text.add_theme_color_override("font_color", Color(0.2, 0.15, 0.1))
	column.add_child(_note_text)
	var hint := Label.new()
	hint.text = Strings.t("ui.note.close_hint")
	hint.add_theme_color_override("font_color", Color(0.35, 0.28, 0.2, 0.8))
	column.add_child(hint)
	var above := CanvasLayer.new()  # (over the hotbar, the hearts and the key hints)
	above.layer = PAGE_LAYER
	above.add_child(_note)
	add_child(above)

	_sync.chest_finished.connect(_on_chest_finished)
	if _pet != null:
		_pet.message.connect(func(text: String) -> void:
			if text != "":
				show_message(text))


func _process(delta: float) -> void:
	_message_left -= delta
	_message.visible = _message_left > 0.0
	if _note.visible:
		_prompt.visible = false
		return
	_since_look += delta
	if _since_look < LOOK_SECONDS:
		return  # (looking at everything there is to look at takes most of a millisecond, S18-1)
	_since_look = 0.0
	var eye := _camera.global_position
	var forward := -_camera.global_basis.z
	_target = _pet.spot_in_view(eye, forward, _blocked) if _pet != null else {}
	if jeep != null:
		if jeep.riding():
			_target = {"type": "jeep_out", "key": "jeep", "driving": jeep.driving()}
		elif _target.is_empty():
			_target = jeep.spot_in_view(eye, forward, _blocked)
	if planes != null:
		if planes.riding():
			_target = {"type": "plane_out", "key": "jeep"}
		elif _target.is_empty():
			_target = planes.spot_in_view(eye, forward, _blocked)
	if boats != null:
		if boats.riding():
			_target = {"type": "boat_out", "key": "boat"}
		elif _target.is_empty():
			_target = boats.spot_in_view(eye, forward, _blocked)
	if sleds != null:
		if sleds.riding():
			_target = {"type": "sled_out", "key": "sled", "winch": (sleds as SledSync).winch_word(sleds.local_peer)}
		elif _target.is_empty():
			_target = sleds.spot_in_view(eye, forward, _blocked)
	if skiffs != null:
		if skiffs.riding():
			_target = {"type": "skiff_out", "key": "skiff"}
		elif _target.is_empty():
			_target = skiffs.spot_in_view(eye, forward, _blocked)
	if subs != null:
		if subs.riding():
			_target = {"type": "sub_out", "key": "sub"}
		elif _target.is_empty():
			_target = subs.spot_in_view(eye, forward, _blocked)
	if heart != null and heart.here():
		_target = heart.spot_in_view(eye, forward)
	if _target.is_empty() and ending != null:
		_target = ending.spot_in_view(eye, forward)
	if _target.is_empty() and sleigh != null:
		_target = sleigh.spot_in_view(eye, forward, _blocked)
	if _target.is_empty() and lantern != null:
		_target = lantern.spot_in_view(eye, forward, _blocked)
	if chairs != null and chairs.sitting():
		_target = {"type": "chair_up", "key": "chair"}
	if _target.is_empty() and _npc != null:
		_target = _npc.spot_in_view(eye, forward, _blocked)
	if _target.is_empty() and _memory != null:
		_target = _memory.spot_in_view(eye, forward, _blocked)
	if _target.is_empty() and puzzles != null:
		_target = puzzles.spot_in_view(eye, forward, _blocked)
	if _target.is_empty():
		_target = _sync.spot_in_view(eye, forward, _blocked)
		if _target.get("type") == "chest" and _sync.is_sealed(_target.key):
			_target = _target.merged({"sealed": true, "dark": _sync.lamps_dark(str(_target.key).get_base_dir() + "/")})
		elif _target.get("type") == "lamp":
			_target = _target.merged({"held": _held_light() >= 0})
	if _target.is_empty() and sleep != null and _voxel_tool != null:
		_target = bed_in_view(eye, forward)
	if _target.is_empty() and building != null and _voxel_tool != null:
		_target = door_in_view(eye, forward)
	if fins != null and _target.get("type", "cat") == "cat":
		if fins.mine() != "":
			_target = {"type": "fin_off", "key": "fin"}
		elif not _target.is_empty() and fins.can_hold(str(_target.key)):
			_target = {"type": "fin", "key": str(_target.key), "name": _pet.pet(str(_target.key)).pet_name}
	if rides != null and rides.mine() == "":
		_riding_for = 0.0
	if rides != null and _target.get("type", "cat") == "cat":
		if rides.mine() != "":
			_target = {"type": "ride_off", "key": "ride"}
			_riding_for += get_process_delta_time()
		elif not _target.is_empty() and rides.can_ride(str(_target.key)) and not _holding() in _pet.pet(str(_target.key)).species.treats \
				and (care == null or care.action_for(_pet.pet(str(_target.key)), _holding()) == ""):
			_target = {"type": "ride", "key": str(_target.key), "name": _pet.pet(str(_target.key)).pet_name}
	_prompt.visible = not _target.is_empty() and not (_target.get("type") == "ride_off" and _riding_for > RIDE_TOLD) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	_person = person_in_view(eye, forward)
	if _prompt.visible and _target.type == "bowl":
		_target["held"] = PetCare.is_food(_holding())
	if waits_for_message(_target, _found_key, _message.visible):
		_prompt.visible = false
	if _prompt.visible:
		var p: PetSync.Pet = _pet.pet(_target.key) if _target.type == "cat" else null
		_prompt.text = care_text(p, _holding()) if p != null and care != null and care.action_for(p, _holding()) != "" else cat_prompt_text(p.state, p.sitting, p.pet_name, p.owner_name, _holding(), p.species.treats, p.wild, p.species.taming_method) if p != null \
			else prompt_text(_target, _sync.opened.has(_target.key) or (_target.type != "chest" and _sync.revealed.has(_target.key)))
		if _target.type == "npc" and villages != null:
			var f := villages.favor_at(_target.key)
			if not f.is_empty():
				var have := pack.count(f.item) if pack != null else 0
				_prompt.text += "\n" + (Strings.t("ui.interact.favor_give", {"items": villages.items_text(f)}) if have >= f.count \
					else Strings.t("ui.interact.favor", {"items": villages.items_text(f), "have": have}))
			if trades != null and trades.person(_target.key) >= 0 and not _can_give(_target.key):
				_prompt.text += "\n" + Strings.t("trade.closed" if trades.closed(_target.key) else "ui.interact.trade")
		if p != null and care != null and not p.wild:
			_prompt.text += "   " + Strings.t("ui.interact.pet_stroke")
	if _person != 0 and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_prompt.text = (_prompt.text + "\n" if _prompt.visible else "") + give_text()
		_prompt.visible = true
	# A message stands under the prompt, however many lines that has.
	_message.position.y = _prompt.position.y + (maxf(36.0, _prompt.get_minimum_size().y + 8.0) if _prompt.visible else 36.0)


## True if resident `key` asks for something the player here has with them: then R gives it.
func _can_give(key: String) -> bool:
	var f := villages.favor_at(key)
	return not f.is_empty() and pack != null and pack.count(f.item) >= f.count


## The player that R would hand something to (0: none). Pets and village people in view come first, R is theirs.
func person_in_view(eye: Vector3, forward: Vector3) -> int:
	if giving == null or _holding() == "" or _target.get("type", "") in ["cat", "npc", "jeep_out", "plane_out", "boat_out", "boat", "sled_out", "sled", "sub_out", "sub", "skiff_out", "skiff"]:
		return 0
	return giving.player_in_view(eye, forward, _blocked)


func give_text() -> String:
	var what := {"name": str(name_of.call(_person)), "item": _sync.building.registry.display_name(_holding())}
	var many := pack != null and held_slot.is_valid() and int(pack.slot(held_slot.call()).get("count", 0)) > 1
	return Strings.t("ui.interact.hand_many" if many else "ui.interact.hand", what)


## Says what changed hands.
func show_given(peer: int, item: String, n: int, gave: bool) -> void:
	show_message(Strings.t("give.gave" if gave else "give.got", {"name": str(name_of.call(peer)), "count": n,
		"item": _sync.building.registry.display_name(item)}))


## What the prompt says for pet `p` when E would feed, brush, dress or play with it (S6-5).
func care_text(p: PetSync.Pet, held: String) -> String:
	var line := Strings.t({"feed": "ui.interact.pet_feed", "brush": "ui.interact.pet_brush", "ball": "ui.interact.pet_ball",
		"dress": "ui.interact.pet_dress", "flame": "ui.interact.pet_flame"}[care.action_for(p, held)], {"name": p.pet_name, "item": _sync.building.registry.display_name(held)})
	return line


## Lie down in the bed at `cell` (E or a right click on it), or say it is not night yet.
func use_bed(cell: Vector3i) -> void:
	if sleep == null:
		return
	var clock: DayClock = sleep.day_night.clock if sleep.day_night != null else null
	if clock != null and clock.is_sleep_time(clock.hour):
		bed_chosen.emit(cell)
		sleep.request_sleep(cell)
	else:
		show_message(Strings.t("ui.sleep.error.not_night"))


## The bed block the camera points at within SleepSync.REACH, as a spot {type "bed", key, cell,
## night (true when it is time to sleep)}, or {}.
func bed_in_view(eye: Vector3, forward: Vector3) -> Dictionary:
	var hit := _voxel_tool.raycast(eye, forward, SleepSync.REACH)
	if hit == null or not sleep.building.block_at(hit.position) in [BlockLibrary.BED, BlockLibrary.BED_HEAD]:
		return {}
	var clock: DayClock = sleep.day_night.clock if sleep.day_night != null else null
	return {"type": "bed", "key": "bed", "cell": hit.position,
		"night": clock != null and clock.is_sleep_time(clock.hour)}


## The door or gate the camera points at within DOOR_REACH, as a spot {type "door", key, cell, gate,
## open}; or a bush with ripe berries (S5-6), {type "berries", key, cell}; or a chest of the players' own (S5-27), {type "storage", key, cell}; or {}.
func door_in_view(eye: Vector3, forward: Vector3) -> Dictionary:
	var hit := _voxel_tool.raycast(eye, forward, DOOR_REACH)
	if hit == null:
		return {}
	var id := building.block_at(hit.position)
	if Farming.is_ripe(id):
		return {"type": "berries", "key": "crop", "cell": hit.position, "crop": true}
	if id == TerrainGenerator.RIPE_BERRY_BUSH:
		return {"type": "berries", "key": "berries", "cell": hit.position}
	if id == TerrainGenerator.FRUIT_CACTUS:
		return {"type": "berries", "key": "cactus", "cell": hit.position}
	if id == BlockLibrary.PET_BOWL or id == BlockLibrary.PET_BOWL_FULL:
		return {"type": "bowl", "key": "bowl", "cell": hit.position, "full": id == BlockLibrary.PET_BOWL_FULL}
	if BlockLibrary.is_chair(id):
		return {"type": "chair", "key": "chair", "cell": hit.position, "taken": chairs != null and hit.position in chairs.seats.values()}
	if BlockLibrary.is_sign(id):
		var village := villages.board_at(hit.position) if villages != null else ""
		if village != "":
			return {"type": "board", "key": "board", "cell": hit.position, "village": village}
		return {"type": "sign", "key": "sign", "cell": hit.position}
	if id == TerrainGenerator.HEARTSTONE:
		return {"type": "heartstone", "key": "heartstone", "cell": hit.position}
	if id == BlockLibrary.WAYSTONE:
		return {"type": "waystone", "key": "waystone", "cell": hit.position, "name": waystones.names.get(hit.position, "") if waystones != null else ""}
	if BlockLibrary.run_start(id) == BlockLibrary.WINCH and sleds != null:
		return {"type": "winch", "key": "winch", "cell": hit.position}
	if id == BlockLibrary.WIND_TOWER:
		return {"type": "windtower", "key": "windtower", "cell": hit.position}
	if id == TerrainGenerator.DEEP_DOOR:
		return {"type": "deep_door", "key": "deep_door", "cell": hit.position}
	if id == BlockLibrary.HARBOUR_BELL:
		return {"type": "harbour_bell", "key": "harbour_bell", "cell": hit.position}
	if id == BlockLibrary.WEATHER_VANE:
		return {"type": "vane", "key": "vane", "cell": hit.position}
	if id == BlockLibrary.PET_POST:
		return {"type": "pet_post", "key": "pet_post", "cell": hit.position}
	if BlockLibrary.is_tape_player(id) and tapes != null:
		return {"type": "tapes", "key": "tapes", "cell": hit.position, "words": tapes.prompt_for(hit.position, _holding())}
	if FestiveShapes.is_present(id):
		return {"type": "present", "key": "present", "cell": hit.position}
	if id == FestiveShapes.RUN_START and runs != null:
		return {"type": "run", "key": "run", "cell": hit.position, "words": runs.board_text(hit.position)}
	if FestiveShapes.is_snowman(id):
		return {"type": "snowman", "key": "snowman", "cell": hit.position}
	if ChristmasSync.trimmed(id, _holding()) >= 0:
		return {"type": "trim", "key": "trim", "cell": hit.position}
	if BlockLibrary.is_chest(id):
		return {"type": "storage", "key": "storage", "cell": hit.position}
	if BlockLibrary.toggled(id) < 0:
		return {}
	return {"type": "door", "key": "door", "cell": hit.position, "gate": BlockLibrary.is_gate(id),
		"open": BlockLibrary.is_open(id)}


## True if the prompt for `spot` should wait: the message is still showing what was just found in
## that same chest (`found_key`), so "The chest is empty." does not show beside it.
static func waits_for_message(spot: Dictionary, found_key: String, message_showing: bool) -> bool:
	return message_showing and found_key != "" and spot.get("key", "") == found_key


## What the prompt says for `spot`. `is_open`: the chest is empty, or the carving is glowing.
static func prompt_text(spot: Dictionary, is_open: bool) -> String:
	if spot.type == "bed":
		return Strings.t("ui.interact.bed" if spot.get("night", false) else "ui.interact.bed_day")
	if spot.type == "door":
		var what := "gate" if spot.get("gate", false) else "door"
		return Strings.t("ui.interact.%s_%s" % ["close" if spot.get("open", false) else "open", what])
	if spot.type == "run":
		return str(spot.words)
	if spot.type == "snowman":
		return Strings.t("ui.interact.snowman")
	if spot.type in ["boat_out", "sled_out", "sub_out", "skiff_out"]:
		return Strings.t("ui.interact.jeep_out") + ("\n" + Strings.t("ui.interact.winch_%s" % str(spot.winch)) if str(spot.get("winch", "")) != "" else "")
	if spot.type == "winch":
		return Strings.t("ui.interact.winch")
	if spot.type == "fin":
		return Strings.t("ui.interact.fin", {"name": str(spot.name)})
	if spot.type == "ride":
		return Strings.t("ui.interact.ride", {"name": str(spot.name)})
	if spot.type == "ride_off":
		return Strings.t("ui.interact.ride_off")
	if spot.type == "fin_off":
		return Strings.t("ui.interact.fin_off")
	if spot.type in ["boat", "sled", "sub", "skiff"]:
		var sit := Strings.t("ui.interact.boat_empty" if spot.get("empty", false) else ("ui.interact.jeep_full" if spot.get("full", false) else "ui.interact.jeep_in"))
		return sit if str(spot.get("hook", "")) == "" else sit + "\n" + Strings.t("ui.interact.sled_%s" % str(spot.hook))
	if spot.type == "jeep_out":
		return Strings.t("ui.interact.jeep_out_driver" if spot.get("driving", false) else "ui.interact.jeep_out")
	if spot.type == "plane_out":
		return Strings.t("ui.interact.jeep_out")
	if spot.type == "plane" and not spot.get("mended", false):
		return Strings.t("ui.interact.plane_mend", {"missing": str(spot.get("missing_text", ""))})
	if spot.type == "jeep" or spot.type == "plane":
		if not spot.get("mended", false):
			return Strings.t("ui.interact.jeep_mend", {"missing": str(spot.get("missing_text", ""))})
		return Strings.t("ui.interact.jeep_full" if spot.get("full", false) else "ui.interact.jeep_in")
	if spot.type == "deer":
		return Strings.t("ui.interact.deer_wait" if spot.get("led", false) else "ui.interact.deer_come", {"name": str(spot.get("name", ""))})
	if spot.type == "sleigh":
		if not spot.get("mended", false):
			return Strings.t("ui.interact.sleigh_mend", {"missing": str(spot.get("missing_text", ""))})
		if spot.get("had", false):
			return Strings.t("ui.interact.sleigh_ride")
		return Strings.t("ui.interact.sleigh_gift" if spot.get("ready", false) else "ui.interact.sleigh_tracks")
	if spot.type == "sleigh_out":
		return Strings.t("ui.interact.sleigh_out")
	if spot.type == "sleigh_fly":
		return ""
	if spot.type in ["heart", "iron_door"]:
		return Strings.t(spot.text)
	if spot.type == "lantern_hand":
		return Strings.t("ui.interact.lantern_hand", {"name": str(spot.get("name", ""))})
	if spot.type == "lantern":
		return Strings.t("ui.interact.lantern_%s" % str(spot.get("state", "take")))
	if spot.type == "tapes":
		return str(spot.get("words", ""))
	if spot.type == "storage":
		return Strings.t("ui.interact.open_chest")
	if spot.type == "chair":
		return Strings.t("ui.interact.chair_taken" if spot.get("taken", false) else "ui.interact.chair")
	if spot.type == "chair_up":
		return Strings.t("ui.interact.chair_up")
	if spot.type == "present" or spot.type == "trim":
		return Strings.t("ui.interact.present" if spot.type == "present" else "ui.interact.trim")
	if spot.type == "waystone":
		return Strings.t("ui.interact.waystone") if spot.get("name", "") == "" else Strings.t("ui.interact.waystone_named", {"name": spot.name})
	if spot.type == "deep_door":
		return Strings.t("ui.interact.deep_door_up" if spot.cell.y < Underhaven.FROM else "ui.interact.deep_door")
	if spot.type == "harbour_bell":
		return Strings.t("ui.interact.harbour_bell")
	if spot.type == "windtower":
		return Strings.t("ui.interact.windtower")
	if spot.type == "vane":
		return Strings.t("ui.interact.vane")
	if spot.type == "pet_post":
		return Strings.t("ui.interact.pet_post")
	if spot.type == "board":
		return Strings.t("ui.interact.board")
	if spot.type == "sign":
		return Strings.t("ui.interact.sign")
	if spot.type == "bowl":
		return Strings.t("ui.interact.bowl_full" if spot.get("full", false) else ("ui.interact.bowl_fill" if spot.get("held", false) else "ui.interact.bowl_empty"))
	if spot.type == "berries":
		return Strings.t("ui.interact.%s" % str(spot.key))
	if spot.type == "song":
		return Strings.t("ui.interact.song_post" if spot.index < 0 else "ui.interact.song_stone")
	if spot.type == "mirror":
		return Strings.t("ui.interact.mirror_done" if spot.get("solved", false) else "ui.interact.mirror")
	if spot.type == "lamp":
		if spot.marker.get("story", false):
			return Strings.t("story.lamp_light" if spot.get("held", false) else "story.lamp_dark")
		if spot.marker.get("small", false):
			return Strings.t("ui.interact.small_lamp_light" if spot.get("held", false) else "ui.interact.small_lamp_dark")
		return Strings.t("ui.interact.lamp_light" if spot.get("held", false) else "ui.interact.lamp_dark")
	if spot.get("sealed", false):
		if str(spot.marker.get("lock")).ends_with("/lamps"):
			return Strings.t("ui.interact.chest_lamps", {"left": spot.get("dark", 0)})
		return Strings.t("ui.interact.chest_song" if str(spot.marker.get("lock")).ends_with("/song") else "ui.interact.chest_wardens" if str(spot.marker.get("lock")).ends_with("/repair") else "ui.interact.chest_sealed")
	if spot.type == "npc":
		return Strings.t("ui.interact.talk", {"name": str(spot.get("name", ""))})
	if spot.type == "memory_stone":
		return Strings.t("ui.interact.memory_stone")
	if spot.type == "book":
		return Strings.t("ui.interact.book", {"title": Strings.t(str(spot.marker.title))})
	if spot.type == "note":
		return Strings.t("ui.interact.read")
	if spot.type == "inscription":
		return Strings.t("ui.interact.read_carving") if is_open else Strings.t("ui.interact.read_faint")
	if spot.marker.get("star", false):
		return Strings.t("ui.interact.fallen_star")
	return Strings.t("ui.interact.chest_empty") if is_open else Strings.t("ui.interact.open_chest")


## What the prompt says when looking at the cat: what E does (give it the treat being held, comfort
## it, or ask it to stay or come), and whose cat it is (`owner`, "" for nobody's). `treats`: the items
## its species loves (a cat's by default). `wild`: a wild creature, won over by `method`
## (PetSpecies.taming_method): the prompt says how.
static func cat_prompt_text(state: String, sitting: bool, pet_name: String, owner: String = "", treat: String = "",
		treats: Array = ["catnip"], wild: bool = false, method: String = "food") -> String:
	var params := {"name": pet_name, "player": owner, "item": treat.replace("_", " ")}
	var action: String
	if wild and method != "food":
		match method:
			"patience":
				action = Strings.t("ui.interact.wild_wait", params)
			"return":
				action = Strings.t("ui.interact.wild_hello", params)
			_:
				action = Strings.t("ui.interact.throw_stick" if treat == "stick" else "ui.interact.wild_stick", params)
	elif treat != "" and treat in treats:
		action = Strings.t("ui.interact.treat_pet", params)
	elif wild:
		action = Strings.t("ui.interact.wild_pet", params)
	elif state == "injured" or state == "recovering":
		action = Strings.t("ui.interact.comfort_pet", params)
	elif state == "home":
		action = Strings.t("ui.interact.take_pet", params)
	else:
		action = Strings.t("ui.interact.call_pet" if sitting else "ui.interact.stay_pet", params)
	return action + "\n" + Strings.t("ui.interact.owned_pet", params) if owner != "" else action


func _holding() -> String:
	return str(held_item.call()) if held_item.is_valid() else ""


## The block id of the light being held, or -1.
func _held_light() -> int:
	var id := _sync.building.registry.block_id(_holding()) if _sync.building != null else -1
	return id if id >= 0 and _sync.light_data != null and _sync.light_data.gives_light(id) else -1


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and not _note.visible \
			and _target.get("type", "") in ["mirror", "song", "lamp"] and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		interact(_target)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and not _note.visible \
			and str(_target.get("hook", "")) != "" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		(sleds as SledSync).request_hook()  # S18-3
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and not _note.visible \
			and str(_target.get("winch", "")) != "" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		(sleds as SledSync).request_winch(null)  # S25-5
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if _note.visible and (event.physical_keycode == KEY_E or event.keycode == KEY_ESCAPE):
		_note.visible = false
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_R and _target.get("type") == "cat" and care != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		care.request(str(_target.key), "stroke")  # S6-5
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_R and _target.get("type") == "npc" and villages != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if _can_give(str(_target.key)) or trades == null or trades.person(str(_target.key)) < 0:
			villages.request_give(str(_target.key))  # S6-9
		else:
			_npc.face(str(_target.key), _camera.global_position)
			trade_chosen.emit(str(_target.key))  # S8-1
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_R and _target.get("type") == "boat" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		boats.request_take()  # S7-18
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_R and _target.get("type") == "sled" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		sleds.request_take()  # S15-4
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_R and _target.get("type") == "skiff" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		skiffs.request_take()  # S27-2
	elif event.physical_keycode == KEY_R and _target.get("type") == "sub" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		subs.request_take()  # S24-4
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_R and _person != 0 and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		giving.request_hand(_person, held_slot.call(), _holding(), event.shift_pressed)  # S6-19
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_E and not _target.is_empty() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		interact(_target)
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_E and _target.is_empty() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if heart == null or not heart.here():  # (nobody wants their pack open in the middle of the fight)
			nothing_in_view.emit()
		get_viewport().set_input_as_handled()


## Acts on `spot`: the cat, an NPC (talk), a memory stone (MemoryPanel opens), a note or carving
## (read) or a chest (open).
func interact(spot: Dictionary) -> void:
	if spot.type == "cat":
		var what := care.action_for(_pet.pet(str(spot.key)), _holding()) if care != null else ""
		if what != "":
			care.request(str(spot.key), what, _holding())
		else:
			_pet.request_interact(_holding(), str(spot.key))
	elif spot.type == "jeep" or spot.type == "jeep_out":
		jeep.request_use()
	elif spot.type == "plane" or spot.type == "plane_out":
		planes.request_use()
	elif spot.type == "boat" or spot.type == "boat_out":
		boats.request_use()
	elif spot.type == "sled" or spot.type == "sled_out":
		sleds.request_use()
	elif spot.type == "fin":
		fins.request(str(spot.key))
	elif spot.type == "ride":
		rides.request(str(spot.key))
	elif spot.type == "ride_off":
		rides.request("")
	elif spot.type == "fin_off":
		fins.request("")
	elif spot.type == "skiff" or spot.type == "skiff_out":
		skiffs.request_use()
	elif spot.type == "sub" or spot.type == "sub_out":
		subs.request_use()
	elif spot.type == "sleigh":
		sleigh.request_use()
	elif spot.type == "sleigh_out":
		sleigh.ride.request_leave()
	elif spot.type == "lantern":
		lantern.request_use(str(spot.id))
	elif spot.type == "heart":
		heart.request_use(spot.what)
	elif spot.type == "iron_door":
		ending.request()
	elif spot.type == "lantern_hand":
		lantern.request_hand()
	elif spot.type == "deer":
		sleigh.request_deer(spot.index)
	elif spot.type == "npc":
		_npc.request_talk(spot.key, _camera.global_position)
	elif spot.type == "memory_stone":
		_memory.open_stone(spot.key)
	elif spot.type == "song":
		puzzles.request_ring(spot.key, spot.index)
	elif spot.type == "mirror":
		puzzles.request_turn(spot.key, spot.index)
	elif spot.type == "lamp":
		if _held_light() >= 0:
			_sync.building.request_edit(spot.cell, _held_light(), _camera.global_position)
		else:
			show_message(Strings.t("story.lamp_dark" if spot.marker.get("story", false) else "ui.interact.small_lamp_dark" if spot.marker.get("small", false) else "ui.interact.lamp_dark"))
	elif spot.type == "chair":
		if chairs != null:
			chairs.request_sit(spot.cell)
	elif spot.type == "chair_up":
		chairs.request_rise()
	elif spot.type == "tapes":
		tapes.request_use(spot.cell, held_slot.call())
	elif spot.type == "heartstone":
		heartstone_chosen.emit(spot.cell)
	elif spot.type == "waystone":
		waystone_chosen.emit(spot.cell)
	elif spot.type == "deep_door":
		deep_door_chosen.emit(spot.cell)
	elif spot.type == "harbour_bell":
		bell_chosen.emit(spot.cell)
	elif spot.type == "winch":
		(sleds as SledSync).request_winch(spot.cell)
	elif spot.type == "windtower":
		wind_tower_chosen.emit(spot.cell)
	elif spot.type == "vane":
		vane_chosen.emit()
	elif spot.type == "pet_post":
		pet_post_chosen.emit()
	elif spot.type == "board":
		board_chosen.emit(str(spot.village))
	elif spot.type == "sign":
		sign_chosen.emit(spot.cell)
	elif spot.type == "present" or spot.type == "trim":
		festive_chosen.emit(spot.cell)
	elif spot.type == "bowl":
		if care != null and not spot.full and PetCare.is_food(_holding()):
			care.request_fill(spot.cell, _holding())
	elif spot.type == "storage":
		chest_chosen.emit(spot.cell)
	elif spot.type == "bed":
		use_bed(spot.cell)
	elif spot.type in ["door", "berries", "snowman"]:
		building.request_toggle(spot.cell, _camera.global_position)
	elif spot.type in ["note", "inscription", "book"]:
		_note_title.text = Strings.t(str(spot.marker.get("title", "")))
		_note_text.text = _sync.note_text(spot)
		_note_text.custom_minimum_size.x = BOOK_WIDTH if spot.type == "book" else NOTE_WIDTH
		_note.visible = true
		_sync.show_gaps(str(spot.key))
		note_opened.emit(str(spot.key))
	elif not _sync.opened.has(spot.key):
		_sync.request_open(spot.key)


## True while a note is open.
func is_reading() -> bool:
	return _note.visible


func _on_chest_finished(key: String, error: String, items: Dictionary, first: String) -> void:
	if error == "":
		var reg := _sync.building.registry
		var parts := PackedStringArray()
		for item: String in items:
			parts.append("%d %s" % [int(items[item]), reg.display_name(item)])
		var tool: Variant = _sync.spots[key].marker.get("tool")
		if tool is Dictionary:
			parts.insert(0, "%s (%s)" % [reg.display_name(str(tool.item)), Enchantments.line(Enchantments.clean(tool.ench))])
		show_message(Strings.t("ui.chest.found" if first == "" else "ui.chest.found_after", {"items": ", ".join(parts), "name": first}))
		_found_key = key
	else:
		var lock := str(_sync.spots.get(key, {}).get("marker", {}).get("lock", ""))
		if error == "sealed" and lock.ends_with("/repair"):  # (not the sun's: the wardens' chest waits for the square)
			show_message(Strings.t("chest.error.wardens"))
			return
		if error == "sealed" and lock.ends_with("/song"):
			show_message(Strings.t("ui.interact.chest_song"))
			return
		if error == "sealed" and lock.ends_with("/lamps"):
			show_message(Strings.t("ui.interact.chest_lamps", {"left": _sync.lamps_dark(key.get_base_dir() + "/")}))
			return
		show_message(Strings.t(CHEST_ERROR_KEYS.get(error, "chest.error.unknown")))


## Message for each StructureSync chest error code.
const CHEST_ERROR_KEYS := {
	"opened": "chest.error.opened",
	"sealed": "chest.error.sealed",
	"too_far": "chest.error.too_far",
	"no_space": "chest.error.no_space",
	"unknown": "chest.error.unknown",
	"no_player": "chest.error.unknown",
	"malformed": "chest.error.unknown",
}


## Shows `text` under the crosshair for a few seconds.
func show_message(text: String) -> void:
	_found_key = ""
	_message.text = text
	_message.size.y = 0.0  # (no taller than this one needs)
	_message_left = maxf(MESSAGE_SECONDS, text.length() / 14.0)  # (long enough to read)
	_message.visible = true


func _blocked(from: Vector3, to: Vector3) -> bool:
	if _voxel_tool == null:
		return false
	return hidden_by_blocks(from, to, _voxel_tool.raycast, func(c: Vector3i) -> int: return _voxel_tool.get_voxel(c))


## True if something solid stands between `from` and `to`: grass, flowers and the like hide nothing (S6-24).
## `cast`: as VoxelTool.raycast; `block`: Callable(Vector3i) -> int.
static func hidden_by_blocks(from: Vector3, to: Vector3, cast: Callable, block: Callable) -> bool:
	var way := from.direction_to(to)
	for i in 12:
		var dist := from.distance_to(to)
		if dist < 0.02 or way.dot(to - from) <= 0.0:
			return false
		var hit: Variant = cast.call(from, way, dist)
		if hit == null:
			return false
		if BuildingController.is_solid(int(block.call(hit.position))):
			return true
		from += way * float(hit.distance)
		for n in 40:  # out at the other side of it
			if n > 0 and Vector3i(from.floor()) != hit.position:
				break
			from += way * 0.05
	return true


func _centered_label(below_center: float) -> Label:
	var label := Label.new()
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.position.y += below_center
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("outline_size", 6)
	label.visible = false
	add_child(label)
	return label
