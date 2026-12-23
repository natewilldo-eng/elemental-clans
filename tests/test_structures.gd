extends "res://tests/base_test.gd"

## S2-5: structures (data/structures/), their deterministic placement, the watchtower, and its note
## and chest.

const SEED := 12345
## Change these only together with TerrainGenerator.VERSION: they pin what generated worlds contain.
const GOLDEN_FINGERPRINT := "9e1e35d8c7b4"
const GOLDEN_SITES := {12345: Vector3i(-30, 27, -30), 777: Vector3i(-40, 32, -6)}


func _tower() -> StructurePlacer.Placement:
	return StructurePlacer.placements(SEED)[0]


# --- Data ------------------------------------------------------------------------------------

func test_watchtower_data_is_pinned() -> void:
	var s := StructurePlacer.structure(StructurePlacer.WATCHTOWER)
	assert_true(s != null)
	assert_eq(s.size, Vector3i(13, 18, 13))
	assert_eq(s.fingerprint(), GOLDEN_FINGERPRINT,
		"watchtower.json changed: that changes every world. Bump TerrainGenerator.VERSION, then update this")
	var types: Array = s.markers.map(func(m: Dictionary) -> String: return m.type)
	types.sort()
	assert_eq(types, ["chest", "inscription", "inscription", "memory_stone", "note", "npc_spot", "repair"])
	assert_eq(Strings.t(s.name_key), "watchtower")


func test_bad_structure_data_is_refused() -> void:
	var reg := ItemRegistry.load_file()
	var good := {"size": [2, 1, 1], "palette": {"B": "stone"}, "layers": [["B."]]}
	assert_true(Structure.from_dict(good, reg) != null)
	assert_eq(Structure.from_dict(good, reg).blocks, {Vector3i(0, 0, 0): TerrainGenerator.STONE})
	var bad_row := good.duplicate(true)
	bad_row.layers = [["B.."]]
	var bad_char := good.duplicate(true)
	bad_char.layers = [["X."]]
	var bad_palette := good.duplicate(true)
	bad_palette.palette = {"B": "stick"}  # an item with no block
	var bad_layers := good.duplicate(true)
	bad_layers.size = [2, 3, 1]
	for d in [bad_row, bad_char, bad_palette, bad_layers, {"size": "big"}]:
		assert_eq(Structure.from_dict(d, reg), null, str(d))


func test_notes_have_text_and_content_is_original() -> void:
	var s := StructurePlacer.structure(StructurePlacer.WATCHTOWER)
	var forbidden: Array = load("res://tests/test_dialogue.gd").FORBIDDEN_IP_WORDS
	for m in s.markers_of("note"):
		for k in ["title", "text"]:
			assert_true(Strings.has(str(m[k])), "missing string %s" % m[k])
			for w in forbidden:
				assert_false(Strings.t(str(m[k])).to_lower().contains(w), "note uses '%s'" % w)
	for f in DirAccess.get_files_at(Structure.DIR):
		var text := FileAccess.get_file_as_string("%s/%s" % [Structure.DIR, f]).to_lower()
		for w in forbidden:
			assert_false(text.contains(w), "%s uses '%s'" % [f, w])
	var reg := ItemRegistry.load_file()
	for m in s.markers_of("chest"):
		for item in m.loot:
			assert_true(reg.has_item(item), "chest loot %s" % item)


# --- Placement -------------------------------------------------------------------------------

func test_tower_stands_in_the_same_place_for_a_seed() -> void:
	for s: int in GOLDEN_SITES:
		var p: StructurePlacer.Placement = StructurePlacer.placements(s)[0]
		assert_eq(p.origin, GOLDEN_SITES[s], "seed %d" % s)
		var d := Vector2(p.center().x, p.center().z).length()
		assert_true(d > TerrainGenerator.CLEARING_RADIUS + 10 and d < 70, "visible from spawn, not on it (%.0f)" % d)


func test_tower_is_part_of_the_generated_terrain() -> void:
	var p := _tower()
	for local: Vector3i in p.structure.blocks:
		assert_eq(TerrainGenerator.block_at(SEED, p.origin.x + local.x, p.origin.y + local.y, p.origin.z + local.z),
			int(p.structure.blocks[local]))
	for x in range(p.structure.size.x):
		for z in range(p.structure.size.z):
			var w := p.to_world(Vector3i(x, 0, z))
			assert_eq(TerrainGenerator.block_at(SEED, w.x, w.y - 1, w.z), TerrainGenerator.GRASS, "flat ground under the site")
			var col := TerrainGenerator.column_at(SEED, w.x, w.z)
			assert_true(int(col.top) >= p.origin.y + p.structure.size.y - 1, "generator reaches the top")
			if p.structure.block_at(Vector3i(x, 0, z)) == 0:
				assert_eq(TerrainGenerator.block_at(SEED, w.x, w.y, w.z), TerrainGenerator.AIR, "no flowers or terrain on the site")


func test_no_trees_crowd_the_tower() -> void:
	var p := _tower()
	var cell := TerrainGenerator.TREE_CELL
	for cx in range(floori(p.origin.x / float(cell)) - 2, floori((p.origin.x + 13) / float(cell)) + 3):
		for cz in range(floori(p.origin.z / float(cell)) - 2, floori((p.origin.z + 13) / float(cell)) + 3):
			var t := TerrainGenerator.tree_in_cell(SEED, cx, cz)
			if not t.is_empty():
				assert_false(p.covers(t.x, t.z, StructurePlacer.TREE_MARGIN), "tree at %d,%d" % [t.x, t.z])


func test_new_players_face_the_tower() -> void:
	var spawn := PlayerSpawner.spawn_point_for(SEED, 1)
	var yaw := PlayerSpawner.spawn_yaw_for(SEED, spawn)
	var forward := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var to := _tower().center() - spawn
	to.y = 0
	assert_true(forward.dot(to.normalized()) > 0.99, "looking at the tower")


# --- Climbing --------------------------------------------------------------------------------

## True if a player's body cannot pass through the block at `p`.
func _solid(p: Vector3i) -> bool:
	var id := TerrainGenerator.block_at(SEED, p.x, p.y, p.z)
	return id != TerrainGenerator.AIR and not id in BlockLibrary.PLANTS


## Every place a player can stand (feet cell) that can be reached from `start` with steps of at most
## one block up (a comfortable climb: the real jump is about one and a half) and drops of any height, staying
## within `box`.
func _reachable(start: Vector3i, box: AABB) -> Dictionary:
	var seen := {start: true}
	var queue: Array[Vector3i] = [start]
	while not queue.is_empty():
		var at: Vector3i = queue.pop_front()
		for d in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
			var nx: Vector3i = at + d
			if not box.has_point(Vector3(nx)):
				continue
			var to := Vector3i(-999, 0, 0)
			if not _solid(nx) and not _solid(nx + Vector3i.UP):
				to = nx
				while not _solid(to + Vector3i.DOWN) and to.y > box.position.y:
					to += Vector3i.DOWN  # walk off and fall
			elif _solid(nx) and not _solid(nx + Vector3i.UP) and not _solid(nx + Vector3i(0, 2, 0)) \
					and not _solid(at + Vector3i(0, 2, 0)):
				to = nx + Vector3i.UP  # one block up
			if to.x != -999 and _solid(to + Vector3i.DOWN) and not seen.has(to):
				seen[to] = true
				queue.append(to)
	return seen


func test_tower_can_be_climbed_to_the_lookout_and_the_hidden_room() -> void:
	var p := _tower()
	var box := AABB(Vector3(p.origin) - Vector3(2, 6, 2), Vector3(p.structure.size) + Vector3(4, 8, 4))
	var start := p.to_world(Vector3i(6, 0, 12))  # in front of the door, on the flattened ground
	assert_false(_solid(start))
	var spots := _reachable(start, box)
	assert_true(spots.has(p.to_world(Vector3i(6, 1, 8))), "through the door")
	assert_true(spots.has(p.to_world(Vector3i(8, 13, 7))), "up the stairs to the lookout")
	assert_true(spots.has(p.to_world(Vector3i(4, 17, 4))), "onto the turret roof")
	var room := p.to_world(Vector3i(5, 13, 5))
	assert_true(spots.has(room), "down through the roof into the hidden room")
	for m in p.structure.markers:
		if m.type == "note" or m.type == "chest":
			var w := p.to_world(m.pos)
			assert_false(_solid(w), "%s sits in open air" % m.type)
			assert_true(_solid(w + Vector3i.DOWN), "%s rests on the floor" % m.type)
			assert_true(Vector3(w).distance_to(Vector3(room)) < 2.5, "%s is in the room" % m.type)


# --- Notes and chests ------------------------------------------------------------------------

func _controller(items: Dictionary = {}) -> BuildingController:
	var reg := ItemRegistry.load_file()
	var inv := Inventory.new(reg)
	for item in items:
		inv.add(item, items[item])
	var c := BuildingController.new()
	c.setup(SEED, reg, inv)
	return c


## A host StructureSync with a joined guest (peer 2) whose body stands at `guest_at`.
func _host(guest_at: Vector3) -> Dictionary:
	var c := _controller()
	host.add_child(c)
	c.inventories[2] = Inventory.new(c.registry)
	var body := Node3D.new()
	host.add_child(body)
	body.global_position = guest_at
	var s := StructureSync.new()
	s.player_for = func(id: int) -> Node3D: return body if id == 2 else null
	host.add_child(s)
	s.setup(SEED, c, 1)
	var mm := host.get_node("/root/MultiplayerManager")
	mm.players[2] = {"name": "Guest", "id": "guest-player-0002"}
	return {"c": c, "s": s, "body": body, "mm": mm}


func _free_host(h: Dictionary) -> void:
	h.mm.players.erase(2)
	h.mm.players.erase(3)
	h.s.free()
	h.body.free()
	h.c.free()


func test_every_player_gets_the_whole_chest_once() -> void:
	TerrainGenerator.use_version(5)
	var p := _tower()
	var chest := Vector3(p.to_world(Vector3i(4, 13, 4)))
	var h := _host(chest + Vector3(30, 0, 0))
	var s: StructureSync = h.s
	var older := s.spots.keys().filter(func(k: String) -> bool: return k.begins_with("watchtower/") or k.begins_with("falls_nook/"))
	assert_eq(older.size(), 6, "the tower's note, chest, carving and hidden words (S6-23); the nook's chest and note (S4-8)")
	for k: String in ["library/page", "library/letter", "shrine/note"]:
		assert_true(s.spots.has(k), "S4-11: %s" % k)
	assert_true(s.spots.has("falls_nook/chest") and s.spots.has("falls_nook/note"))
	var sent: Array = []
	s.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	assert_eq(s.handle_open(2, "watchtower/chest").error, "too_far")
	h.body.global_position = chest + Vector3(1.5, 0, 0)
	assert_eq(s.handle_open(2, "watchtower/note").error, "unknown", "a note is not a chest")
	assert_eq(s.handle_open(2, 3).error, "malformed")
	var r := s.handle_open(2, "watchtower/chest")
	assert_true(r.ok, str(r))
	assert_eq(r.items, {"sapling": 4, "stone_bricks": 16, "glass": 8})
	assert_eq(h.c.inventories[2].count("stone_bricks"), 16)
	assert_eq(r.first, "", "they found it first")
	assert_eq(sent, [], "for everyone else it is still closed")
	assert_true(s.opened.is_empty(), "for the host too")
	assert_eq(s.handle_open(2, "watchtower/chest").error, "opened", "once each")
	assert_eq(h.c.inventories[2].count("stone_bricks"), 16)
	# Somebody else gets all of it too, and hears who was first.
	h.mm.players[3] = {"name": "Late", "id": "guest-player-0003"}
	h.c.inventories[3] = Inventory.new(h.c.registry)
	s.player_for = func(_id: int) -> Node3D: return h.body
	var second := s.handle_open(3, "watchtower/chest")
	assert_true(second.ok)
	assert_eq(second.items, r.items)
	assert_eq(second.first, "Guest")
	assert_eq(h.c.inventories[3].count("stone_bricks"), 16)
	# Saved by player ID: back as another peer, it is still theirs, and nobody can have it twice.
	var saved: Variant = JSON.parse_string(JSON.stringify(s.to_save()))
	s.load_saved(saved)
	h.mm.players[3].id = "guest-player-0002"
	assert_eq(s.handle_open(3, "watchtower/chest").error, "opened")
	assert_eq(s.keys_of("guest-player-0002"), ["watchtower/chest"])
	assert_eq(s.keys_of("guest-player-0009"), [], "someone new finds it full")
	# The host's own.
	var told: Array = []
	s.chest_finished.connect(func(k: String, e: String, _i: Dictionary, f: String) -> void: told.append([k, e, f]))
	s.request_open("watchtower/chest")
	assert_eq(told, [["watchtower/chest", "", "Guest"]])
	assert_eq(s.opened_keys(), ["watchtower/chest"], "open for the host now")
	# Nonsense in a save is skipped.
	s.load_saved({"watchtower/chest": 5, "nonsense": {"by": ["guest-player-0002"]}, 7: {}, "library/chest": {"by": [3, "x"]}})
	assert_eq(s.to_save(), {})
	s.load_saved([1])
	assert_eq(s.to_save(), {})
	_free_host(h)


func test_full_pack_leaves_the_chest_closed() -> void:
	var p := _tower()
	var h := _host(Vector3(p.to_world(Vector3i(4, 13, 5))))
	var inv: Inventory = h.c.inventories[2]
	for i in inv.slot_count():
		inv.add("dirt", 64)
	assert_eq(h.s.handle_open(2, "watchtower/chest").error, "no_space")
	assert_true(h.s.finders.is_empty(), "still full for later")
	_free_host(h)


func test_joining_players_and_saves_see_emptied_chests() -> void:
	var c := _controller()
	var s := StructureSync.new()
	host.add_child(s)
	s.chest_state(["watchtower/chest"])  # arrives before the world started
	assert_true(s.opened.is_empty())
	s.setup(SEED, c, 0)
	assert_eq(s.opened_keys(), ["watchtower/chest"], "applied once set up")
	s.load_opened(["nonsense", 5])
	assert_eq(s.opened_keys(), ["watchtower/chest"], "unknown keys ignored")
	s.free()
	c.free()
	# Saves: the envelope carries them; older saves did not say who, so everyone may open them once.
	var had := {"watchtower/chest": {"first": "Guest", "by": ["guest-player-0002"]}}
	var env := WorldSaver.make_envelope(WorldEditLog.new(SEED), null, had)
	assert_eq(env.format_version, WorldSave.FORMAT_VERSION)
	assert_eq(WorldSaver.treasure_from(env), had)
	var old := {"format_version": 16, "terrain_version": 3, "world": {}, "pets": [], "structures": {"opened_chests": ["watchtower/chest"]}}
	var m := WorldSave.migrate(old)
	assert_true(m.ok)
	assert_eq(m.envelope.format_version, WorldSave.FORMAT_VERSION)
	assert_eq(WorldSaver.treasure_from(m.envelope), {})
	assert_eq(WorldSaver.treasure_from({"structures": {"treasure": [1, "a"]}}), {})
	assert_eq(WorldSaver.treasure_from({"structures": 7}), {})


func test_spot_in_view_needs_a_clear_look() -> void:
	var c := _controller()
	var s := StructureSync.new()
	host.add_child(s)
	s.setup(SEED, c, 1)
	var chest: Vector3 = s.spots["watchtower/chest"].center
	var eye := chest + Vector3(2, 0.5, 0)
	var at_chest := (chest - eye).normalized()
	assert_eq(s.spot_in_view(eye, at_chest).get("key"), "watchtower/chest")
	assert_eq(s.spot_in_view(eye, -at_chest), {}, "looking away")
	assert_eq(s.spot_in_view(chest + Vector3(9, 0, 0), Vector3.LEFT), {}, "too far")
	assert_eq(s.spot_in_view(eye, at_chest, func(_a: Vector3, _b: Vector3) -> bool: return true), {}, "behind a wall")
	assert_eq(InteractPrompt.prompt_text(s.spots["watchtower/chest"], false), Strings.t("ui.interact.open_chest"))
	assert_eq(InteractPrompt.prompt_text(s.spots["watchtower/chest"], true), Strings.t("ui.interact.chest_empty"))
	assert_eq(InteractPrompt.prompt_text(s.spots["watchtower/note"], false), Strings.t("ui.interact.read"))
	s.free()
	c.free()
