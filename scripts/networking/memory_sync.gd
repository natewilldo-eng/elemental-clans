class_name MemorySync
extends Node3D
## Memory stones (S2-8, S3-10): the "memory_stone" markers in data/structures/*.json (each names a
## verse of its own) and the small stones in the meadow and the grove (StonePlacer), each with a Bible verse from
## data/verses/ (MemoryChallenge). Read the stone, then pick its missing words; get them right and
## flowers bloom around it for everyone. The first time a player gets a verse right they find its
## charm, a keepsake (saved by player ID), and another each time they bring it a step on (S6-29). S5-41: what a stone asks is up to MemoryDrill: a set of verses for
## each player that keeps coming back with fewer words left, until they know it. Entirely optional: nothing is lost for skipping or getting
## it wrong, and each player can hide every stone (GameSettings).
##
##   C -> H   req_memory_answer(key, words, helped)   host checks the player is near and the words
##   H -> C   memory_result(key, error, right, charm, more) to the player who asked (charm: the item given, or
##            ""; more: see last_answer)
##   H -> C   memory_progress(verses, learning, solved)    which they know, the set they are learning, and how many
##            stones they have solved (S6-29)
##   H -> C   memory_paint(ids)    S5-38: paints for the jeep, won by solving enough stones
##   H -> all memory_bloom(key, player)        sparkles at the stone (the flowers come as edits)
##
## The flowers are ordinary world edits made by the host (BuildingController.world_edit), so they
## are saved, sent to late joiners, and can be picked like any other flower. Keys are
## "<structure id>/<marker id>", e.g. "watchtower/stone", or "s<rx>_<rz>" for a stone in the open.

## The local player opened stone `key` (InteractPrompt -> MemoryPanel).
signal stone_opened(key: String)
## The answer to this player's try: `error` "" (then `correct` says if the words were right, and
## `charm` names the keepsake they got for the first time, or "") or one of unknown | too_far |
## too_fast | no_player | malformed.
signal answer_finished(key: String, error: String, correct: bool, charm: String)
## S5-23: the list of verses this player has remembered changed (my_verses()).
signal progress_changed
## S5-38: this player won paints for the jeep (ids) by solving stones.
signal paint_won(ids: Array[String])
## HOST. `peer` won paints: they are in `accessories` already.
signal paints_given(peer: int)
## On every peer: someone remembered stone `key`'s words.
signal bloomed(key: String, player: String)

const REACH := 4.0
const HOST_REACH_SLACK := 1.5
const STONES_PER_FRAME := 6
const TRY_COOLDOWN_MSEC := 1500
## Flowers grow on free grass within this many blocks of the stone, at most BLOOM_MAX each time.
const BLOOM_RADIUS := 4
const BLOOM_MAX := 10
## Stones further than this from the camera are not drawn.
const DRAW_DISTANCE := 96.0
## Most players whose remembered verses are kept (a family world never gets near this).
const MAX_PLAYERS_SAVED := 256

var building: BuildingController
var is_host := true
## HOST: Callable(peer_id) -> Node3D (that player's body, or null).
var player_for: Callable
## Optional Callable(peer_id, method: StringName, args: Array) used instead of RPCs (tests).
var transport: Callable
## Every stone: key -> {key, type "memory_stone", challenge: MemoryChallenge, cell: Vector3i, center}.
var spots: Dictionary = {}
## False when this player hides the stones: they are not drawn and cannot be used.
var stones_visible := true
## HOST. Which verses each player has remembered (knows from memory): player ID -> [verse IDs] (saved; see to_save()).
var remembered: Dictionary = {}
## HOST. S5-41. The set each player is learning: player ID -> as MemoryDrill has it (saved).
var learning: Dictionary = {}
## HOST. S6-29. How many stones each player has solved (right answers that brought a verse a step on): player ID -> number (saved).
var solved: Dictionary = {}
## What else there is to say about the answer in answer_finished: {step: how far that verse is now (STEPS: known;
## -1: not kept), moved: whether it went a step on, wrong: [places of the wrong words]}.
var last_answer: Dictionary = {}
## HOST. Callable(peer) -> String: that player's ID (tests). Otherwise MultiplayerManager.players.
var player_id_for: Callable

## HOST. Where won paints are kept. Null: none are given.
var accessories: AccessoryStore
var _rng := RandomNumberGenerator.new()

## CLIENT. The verses this player has remembered, from the host.
var _mine: Array = []
## CLIENT. The set they are learning, from the host.
var _my_set: Array = []
var _my_solved := 0
var _task := -1
var _job: Dictionary = {}
var _to_add: Array = []  # stones found, not yet in the world
var _nodes: Dictionary = {}  # key -> Node3D
var _last_try: Dictionary = {}  # peer -> msec
var _slips: Dictionary = {}  # peer -> {id, wrong: how many words were wrong at their first try this round}


## Finds the memory stones of the world made from `world_seed`: the structures' stones and the ones
## in the open (`in_background`: those come a few seconds later, found on a worker thread). Stones whose verse
## is missing are left out. `host_mode`: 1 host, 0 client, -1 decide from the multiplayer peer.
func setup(world_seed: int, p_building: BuildingController, host_mode: int = -1, show_stones: bool = true,
		in_background: bool = false) -> void:
	building = p_building
	is_host = multiplayer.is_server() if host_mode < 0 else host_mode == 1
	for p: StructurePlacer.Placement in StructurePlacer.placements(world_seed):
		for m: Dictionary in p.structure.markers_of("memory_stone"):
			var challenge := MemoryChallenge.load_id(str(m.get("verse", "")))
			if challenge == null:
				push_warning("MemorySync: %s/%s has no usable verse" % [p.id, m.get("id", "")])
				continue
			_add_spot("%s/%s" % [p.id, str(m.get("id", ""))], p.to_world(m.pos), challenge)
	var count := MemoryChallenge.all().size()
	if in_background:
		_job = {"stop": false}
		var job := _job
		_task = WorkerThreadPool.add_task(func() -> void: job["found"] = StonePlacer.stones(world_seed, count, job), false, "memory stones")
	else:
		_to_add = StonePlacer.stones(world_seed, count).duplicate()
		_add_stones(_to_add.size())
	set_stones_visible(show_stones)


## Puts up to `many` of the stones found into the world.
func _add_stones(many: int) -> void:
	var verses := MemoryChallenge.all()
	for i in mini(many, _to_add.size()):
		var s: Dictionary = _to_add.pop_back()
		_add_spot(s.key, s.cell, verses[s.verse_index])


func _process(_delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_to_add = (_job.get("found", []) as Array).duplicate()
	if not _to_add.is_empty():
		_add_stones(STONES_PER_FRAME)


func _exit_tree() -> void:
	if _task >= 0:
		_job["stop"] = true
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Every stone that reads verse `verse_id` (keys).
func stones_with(verse_id: String) -> Array:
	var out: Array = []
	for key: String in spots:
		if (spots[key].challenge as MemoryChallenge).id == verse_id:
			out.append(key)
	return out


## HOST. True if player `pid` has remembered verse `verse_id` before.
func has_remembered(pid: String, verse_id: String) -> bool:
	return (remembered.get(pid, []) as Array).has(verse_id)


## The verses (IDs) the player at this PC has remembered in this world.
func my_verses() -> Array:
	return remembered.get(_player_id(BuildingController.LOCAL_PLAYER_ID), []) if is_host else _mine


## The set of verses the player at this PC is learning (MemoryDrill).
func my_learning() -> Array:
	return MemoryDrill.clean(learning.get(_player_id(BuildingController.LOCAL_PLAYER_ID), []) if is_host else _my_set, my_verses())


## How many stones the player at this PC has solved.
func my_solved() -> int:
	return int(solved.get(_player_id(BuildingController.LOCAL_PLAYER_ID), 0)) if is_host else _my_solved


## What stone `key` asks of the player at this PC: {challenge, step} (step -1: nothing is kept, as nobody knows
## who they are).
func my_round(key: String) -> Dictionary:
	if is_host:
		return _round_for(_player_id(BuildingController.LOCAL_PLAYER_ID), key)
	return _round(_my_set, _mine, key)


func _round_for(pid: String, key: String) -> Dictionary:
	if pid == "":
		return {"challenge": spots[key].challenge, "step": -1, "learning": []}
	return _round(learning.get(pid, []), remembered.get(pid, []), key)


func _round(set_now: Array, known: Array, key: String) -> Dictionary:
	var r := MemoryDrill.round_at(set_now, known, (spots[key].challenge as MemoryChallenge).id)
	r["challenge"] = MemoryChallenge.find(r.id)
	return r


## CLIENT. Asks the host for this player's list (once in the world).
func request_progress() -> void:
	if not is_host:
		_send(1, &"req_memory_progress", [])


## HOST. Tells `peer` which verses they have remembered, and which they are learning.
func send_progress(peer: int) -> void:
	if peer == BuildingController.LOCAL_PLAYER_ID:
		progress_changed.emit()
	else:
		var pid := _player_id(peer)
		_send(peer, &"memory_progress", [(remembered.get(pid, []) as Array).duplicate(), (learning.get(pid, []) as Array).duplicate(true), int(solved.get(pid, 0))])


## HOST. Gives `peer` the paints they have earned by now and not had yet: when they solve a stone, and when they
## join (they may have solved many before there was paint).
func give_paints(peer: int) -> void:
	if accessories == null:
		return
	var id := _player_id(peer)
	var won := accessories.give_for_verses(id, JeepPaints.won_by_verses(int(solved.get(id, 0))), _rng)
	if won.is_empty():
		return
	paints_given.emit(peer)
	if peer == BuildingController.LOCAL_PLAYER_ID:
		paint_won.emit(won)
	else:
		_send(peer, &"memory_paint", [Array(won)])


## HOST. What to save: {player ID: {known: [verse IDs], learning: their set (MemoryDrill), solved: how many stones}}.
func to_save() -> Dictionary:
	var out := {}
	for pid: String in remembered.keys() + learning.keys():
		out[pid] = {"known": (remembered.get(pid, []) as Array).duplicate(), "learning": (learning.get(pid, []) as Array).duplicate(true), "solved": int(solved.get(pid, 0))}
	return out


## HOST. Restores to_save() output, skipping anything malformed or unknown.
func load_saved(d: Variant) -> void:
	remembered = {}
	learning = {}
	solved = {}
	if not d is Dictionary:
		return
	var known := {}
	for c: MemoryChallenge in MemoryChallenge.all():
		known[c.id] = true
	for pid: Variant in d:
		if remembered.size() >= MAX_PLAYERS_SAVED:
			break
		if not pid is String or pid == "" or not d[pid] is Dictionary or not d[pid].get("known") is Array:
			continue
		var list: Array = []
		for v: Variant in d[pid].known:
			if v is String and known.has(v) and not list.has(v):
				list.append(v)
		remembered[pid] = list
		learning[pid] = MemoryDrill.clean(d[pid].get("learning"), list)
		solved[pid] = maxi(JsonUtil.int_or(d[pid].get("solved"), 0), MemoryDrill.solved_at_least(list, learning[pid]))


## Shows or hides every stone for this player.
func set_stones_visible(on: bool) -> void:
	stones_visible = on
	for key: String in _nodes:
		(_nodes[key] as Node3D).visible = on


## The stone the camera points at within REACH, or {} (always {} while hidden). `blocked` as in
## StructureSync.spot_in_view.
func spot_in_view(from: Vector3, forward: Vector3, blocked: Callable = Callable()) -> Dictionary:
	if not stones_visible:
		return {}
	var best := {}
	var best_d := INF
	for key: String in spots:
		var center: Vector3 = spots[key].center
		var v := center - from
		var d := v.dot(forward)
		if d < 0.0 or d > REACH or (v - forward * d).length() > 0.7 or d >= best_d:
			continue
		if blocked.is_valid() and blocked.call(from, center):
			continue
		best = spots[key]
		best_d = d
	return best


## The local player starts reading stone `key`.
func open_stone(key: String) -> void:
	if stones_visible and spots.has(key):
		stone_opened.emit(key)


## The local player offers `words` for stone `key` (`helped`: they looked at the verse again first). The answer
## arrives as answer_finished.
func request_answer(key: String, words: Array, helped: bool = false) -> void:
	if is_host:
		var r := handle_answer(BuildingController.LOCAL_PLAYER_ID, key, words, -1, helped)
		last_answer = r.more
		answer_finished.emit(key, str(r.error), bool(r.correct), str(r.charm))
	else:
		_send(1, &"req_memory_answer", [key, words, helped])


## HOST. Checks `sender`'s `words` for what stone `key` asks of them. Right words make flowers bloom around it
## and bring the verse a step on (MemoryDrill), and the first time they get its charm. Returns {ok, error,
## correct, flowers (how many grew), charm (the item given, or ""), more (see last_answer)}.
func handle_answer(sender: int, key: Variant, words: Variant, now_msec: int = -1, helped: bool = false) -> Dictionary:
	var out := {"ok": false, "error": "", "correct": false, "flowers": 0, "charm": "", "more": {"step": -1, "moved": false, "wrong": []}}
	if not key is String or not words is Array or (words as Array).size() > 32:
		out.error = "malformed"
		return out
	var spot: Dictionary = spots.get(key, {})
	if spot.is_empty():
		out.error = "unknown"
		return out
	var body: Node3D = player_for.call(sender) if player_for.is_valid() else null
	if body == null:
		out.error = "no_player"
		return out
	if (body.global_position + Vector3(0, 1, 0)).distance_to(spot.center) > REACH + HOST_REACH_SLACK:
		out.error = "too_far"
		return out
	var now := Time.get_ticks_msec() if now_msec < 0 else now_msec
	if _last_try.has(sender) and now - int(_last_try[sender]) < TRY_COOLDOWN_MSEC:
		out.error = "too_fast"
		return out
	_last_try[sender] = now
	out.ok = true
	var pid := _player_id(sender)
	var now_asked := _round_for(pid, key)
	var c: MemoryChallenge = now_asked.challenge
	var right := MemoryChallenge.answers_in(c.parts_at(now_asked.step))
	var wrong := MemoryChallenge.wrong_places(words, right)
	out.correct = wrong.is_empty() and (words as Array).size() == right.size()
	out.more.wrong = Array(wrong)
	if _slips.get(sender, {}).get("id") != c.id:
		_slips[sender] = {"id": c.id, "wrong": wrong.size()}
	if pid != "":
		learning[pid] = now_asked.learning
		if out.correct:
			var moves := MemoryDrill.moves_on(now_asked.step, right.size(), _slips[sender].wrong, helped)
			out.charm = _practised(sender, pid, moves, out.more)
		send_progress(sender)
	if out.correct:
		_slips.erase(sender)
		out.flowers = bloom(key)
		var who := _player_name(sender)
		bloomed.emit(key, who)
		for id in _clients():
			_send(id, &"memory_bloom", [key, who])
	return out


## HOST. Grows flowers on free grass around stone `key`, nearest first; returns how many grew.
## Also used by the /bloom debug command.
func bloom(key: String) -> int:
	var spot: Dictionary = spots.get(key, {})
	if spot.is_empty() or building == null:
		return 0
	var grown := 0
	for cell in bloom_cells(spot.cell):
		if grown >= BLOOM_MAX:
			break
		if building.world_edit(cell, TerrainGenerator.FLOWER).ok:
			grown += 1
	return grown


## Free cells near `stone` (feet level) where a flower can grow: air above grass or dirt, within
## BLOOM_RADIUS, a little up or down to follow the ground. Nearest first, the same order every time.
func bloom_cells(stone: Vector3i) -> Array[Vector3i]:
	var found: Array[Vector3i] = []
	for dx in range(-BLOOM_RADIUS, BLOOM_RADIUS + 1):
		for dz in range(-BLOOM_RADIUS, BLOOM_RADIUS + 1):
			if (dx == 0 and dz == 0) or dx * dx + dz * dz > BLOOM_RADIUS * BLOOM_RADIUS:
				continue
			for dy in [0, 1, -1]:
				var c := stone + Vector3i(dx, dy, dz)
				if building.block_at(c) == TerrainGenerator.AIR and building.block_at(c + Vector3i.DOWN) in BlockLibrary.SOIL:
					found.append(c)
					break
	found.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		var da := (a - stone).length_squared()
		var db := (b - stone).length_squared()
		return da < db if da != db else (a.x < b.x if a.x != b.x else a.z < b.z))
	return found


# --- RPCs ---

## C -> H.
@rpc("any_peer", "call_remote", "reliable")
func req_memory_answer(key: Variant, words: Variant, helped: Variant) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm == null or not mm.players.has(sender):
		return
	var r := handle_answer(sender, key, words, -1, helped is bool and helped)
	_send(sender, &"memory_result", [str(key), str(r.error), bool(r.correct), str(r.charm), r.more])


## H -> C.
@rpc("authority", "call_remote", "reliable")
func memory_result(key: String, error: String, correct: bool, charm: String, more: Dictionary) -> void:
	last_answer = more
	answer_finished.emit(key, error, correct, charm)


## C -> H.
@rpc("any_peer", "call_remote", "reliable")
func req_memory_progress() -> void:
	if is_host:
		send_progress(multiplayer.get_remote_sender_id())
		give_paints(multiplayer.get_remote_sender_id())


## H -> C.
@rpc("authority", "call_remote", "reliable")
func memory_progress(verses: Variant, set_now: Variant, stones: Variant = 0) -> void:
	_my_solved = maxi(JsonUtil.int_or(stones, 0), 0)
	_mine = []
	if verses is Array:
		for v: Variant in verses:
			if v is String and MemoryChallenge.find(v) != null and not _mine.has(v):
				_mine.append(v)
	_my_set = MemoryDrill.clean(set_now, _mine)
	progress_changed.emit()


## H -> C.
@rpc("authority", "call_remote", "reliable")
func memory_paint(ids: Variant) -> void:
	var won := JeepPaints.clean_list(ids)
	if not won.is_empty():
		paint_won.emit(won)


## H -> all clients.
@rpc("authority", "call_remote", "reliable")
func memory_bloom(key: String, player: String) -> void:
	bloomed.emit(key, player)


# --- Internals ---

func _ready() -> void:
	bloomed.connect(func(key: String, _p: String) -> void: _sparkle(key))


## HOST. `sender` (player ID `pid`) got the first verse of their set right: it goes to the back of the set, a step
## on if it `moves`, and after the last step it is theirs. Its charm comes the first time there is room for it in
## their bag, and a verse is not done before that. S6-29: each further step on brings the charm of its level too, if there
## is room, and counts towards paint. Fills in `more`; returns the charm given, or "".
func _practised(sender: int, pid: String, moves: bool, more: Dictionary) -> String:
	var set_now: Array = learning[pid]
	if set_now.is_empty():  # (they know them all)
		more.step = MemoryDrill.STEPS
		return ""
	var e: Dictionary = set_now.pop_front()
	var verse := MemoryChallenge.find(e.id)
	var item: String = verse.charm_item() if not e.charm else str(MemoryChallenge.LEVEL_CHARMS.get(verse.level, "")) if moves else ""
	var inv: Inventory = building.inventories.get(sender) if building != null else null
	if item != "" and inv != null and inv.can_add(item, 1):
		inv.add(item, 1)
		e.charm = true
	else:
		item = ""
	var last := int(e.step) == MemoryDrill.STEPS - 1
	more.moved = moves and (e.charm or not last)
	more.step = int(e.step) + (1 if more.moved else 0)
	if more.step < MemoryDrill.STEPS:
		e.step = more.step
		set_now.append(e)
	else:
		if not remembered.has(pid):
			remembered[pid] = []
		(remembered[pid] as Array).append(e.id)
	if more.moved:
		solved[pid] = int(solved.get(pid, 0)) + 1
		give_paints(sender)
	return item


func _player_id(peer: int) -> String:
	if player_id_for.is_valid():
		return str(player_id_for.call(peer))
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm != null and mm.players.has(peer):
		return str(mm.players[peer].get("id", ""))
	return ""


## Adds stone `key` at `cell` reading `challenge`, and draws it.
func _add_spot(key: String, cell: Vector3i, challenge: MemoryChallenge) -> void:
	spots[key] = {"key": key, "type": "memory_stone", "challenge": challenge, "cell": cell,
		"center": Vector3(cell) + Vector3(0.5, 0.6, 0.5)}
	var node := _make_stone(cell)
	node.visible = stones_visible
	_nodes[key] = node
	add_child(node)


func _player_name(id: int) -> String:
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm != null and mm.players.has(id):
		return str(mm.players[id].get("name", ""))
	return ""


func _clients() -> Array:
	var mm := get_node_or_null("/root/MultiplayerManager")
	var out: Array = []
	if mm != null:
		for id: int in mm.players:
			if id != multiplayer.get_unique_id():
				out.append(id)
	return out


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)


## Petals of light rise around the stone for a moment.
func _sparkle(key: String) -> void:
	var node: Node3D = _nodes.get(key)
	if node == null or not node.visible:
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 40
	p.lifetime = 2.5
	p.explosiveness = 0.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 1.5
	p.direction = Vector3.UP
	p.spread = 30.0
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.0
	p.gravity = Vector3(0, 0.3, 0)
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.08, 0.08)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(1.0, 0.92, 0.6)
	mesh.material = mat
	p.mesh = mesh
	p.position = Vector3(0, 0.6, 0)
	node.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)


## A low mossy boulder with a slanted face, like a reading desk, carved with faintly glowing lines.
## (No collision: it is never in the way.)
func _make_stone(cell: Vector3i) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(cell) + Vector3(0.5, 0, 0.5)
	root.rotation.y = -0.25
	var rock := StandardMaterial3D.new()
	rock.albedo_color = Color(0.55, 0.55, 0.52)
	rock.roughness = 0.95
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.47, 0.47, 0.45)
	dark.roughness = 0.95
	var moss := StandardMaterial3D.new()
	moss.albedo_color = Color(0.33, 0.45, 0.25)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.95, 0.88, 0.6)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.9, 0.55)
	glow.emission_energy_multiplier = 0.6
	var body := _box(Vector3(0.8, 0.5, 0.62), rock)
	body.position.y = 0.25
	root.add_child(body)
	var shoulder := _box(Vector3(0.6, 0.22, 0.5), dark)  # a rounder top
	shoulder.position = Vector3(0.04, 0.56, -0.04)
	root.add_child(shoulder)
	var face := Node3D.new()  # the slanted reading face, tipped towards the reader (+z)
	face.position = Vector3(0, 0.62, 0.08)
	face.rotation.x = 0.55
	root.add_child(face)
	face.add_child(_box(Vector3(0.66, 0.1, 0.46), rock))
	for i in 3:  # lines of carving
		var line := _box(Vector3(0.46 - i * 0.08, 0.012, 0.035), glow)
		line.position = Vector3(0, 0.054, -0.12 + i * 0.11)
		face.add_child(line)
	for spot in [Vector3(-0.3, 0.12, 0.2), Vector3(0.32, 0.4, -0.2)]:
		var patch := _box(Vector3(0.24, 0.1, 0.26), moss)
		patch.position = spot
		root.add_child(patch)
	for pebble in [Vector3(0.5, 0.06, 0.25), Vector3(-0.45, 0.05, -0.3)]:
		var p := _box(Vector3(0.14, 0.12, 0.12), dark)
		p.position = pebble
		root.add_child(p)
	return root


static func _box(size: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.visibility_range_end = DRAW_DISTANCE
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	m.mesh = mesh
	return m
