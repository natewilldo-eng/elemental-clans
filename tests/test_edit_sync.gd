extends "res://tests/base_test.gd"

## T4: edits go through the host; clients only apply the host's deltas.

const SEED := 12345


func _controller(inv_items: Dictionary = {}) -> BuildingController:
	var reg := ItemRegistry.load_file()
	var inv := Inventory.new(reg)
	for item in inv_items:
		inv.add(item, inv_items[item])
	var c := BuildingController.new()
	c.setup(SEED, reg, inv)
	return c


func _top(x: int, z: int) -> Vector3i:
	return Vector3i(x, TerrainGenerator.height_at(SEED, x, z), z)


func test_host_edit_pays_from_that_players_inventory() -> void:
	var c := _controller({"planks": 5})
	var guest := Inventory.new(c.registry)
	guest.add("planks", 2)
	c.inventories[2] = guest
	var above := _top(3, 3) + Vector3i.UP
	var r := c.host_edit(2, above, BlockLibrary.PLANKS, null, guest)
	assert_true(r.ok, str(r))
	assert_eq(r.delta.by, 2, "the delta names the guest")
	assert_eq(guest.count("planks"), 1)
	assert_eq(c.inventory.count("planks"), 5, "host's own inventory untouched")
	assert_eq(c.host_edit(2, above + Vector3i.UP, BlockLibrary.GLASS, null, guest).error, "no_item")
	assert_eq(c.host_edit(2, above + Vector3i.UP, BlockLibrary.PLANKS, null, null).error, "no_inventory")
	c.free()


func test_client_request_only_asks_the_host() -> void:
	var c := _controller({"planks": 5})
	var sent: Array = []
	c.send_request = func(pos: Vector3i, id: int, _held: int) -> void: sent.append([pos, id])
	var rejected: Array = []
	c.edit_rejected.connect(func(e: String) -> void: rejected.append(e))
	var top := _top(0, 0)
	var r := c.request_edit(top, TerrainGenerator.AIR)
	assert_true(r.get("pending", false))
	assert_eq(sent, [[top, TerrainGenerator.AIR]])
	assert_eq(c.edit_log.seq, 0, "client world unchanged until the host answers")
	assert_eq(c.edit_log.get_block(top), WorldEditLog.NO_EDIT)
	assert_eq(rejected, [], "a sent request is not a rejection")
	c.free()


func test_client_mirrors_host_and_hashes_match() -> void:
	var host := _controller({"planks": 10, "glass": 10})
	var client := _controller()
	client.send_request = func(_p: Vector3i, _i: int, _h: int) -> void: pass
	var deltas: Array = []
	host.edit_applied.connect(func(d: Dictionary) -> void: deltas.append(d))
	assert_true(host.request_edit(_top(1, 1), TerrainGenerator.AIR).ok)
	assert_true(host.request_edit(_top(2, 2) + Vector3i.UP, BlockLibrary.PLANKS).ok)
	assert_true(host.request_edit(_top(4, 1) + Vector3i.UP, BlockLibrary.GLASS).ok)
	assert_eq(deltas.size(), 3)
	assert_true(host.edit_log.checksum() != client.edit_log.checksum())
	for d in deltas:
		assert_true(client.receive_delta(d).ok)
	assert_eq(client.edit_log.checksum(), host.edit_log.checksum(), "/hash matches")
	assert_eq(client.block_at(_top(2, 2) + Vector3i.UP), BlockLibrary.PLANKS)
	assert_true(client.receive_delta(deltas[1]).get("duplicate", false), "duplicates are ignored")
	assert_eq(client.edit_log.checksum(), host.edit_log.checksum())
	host.free()
	client.free()


func test_missed_delta_asks_for_resync() -> void:
	var host := _controller({"planks": 10})
	var client := _controller()
	var deltas: Array = []
	host.edit_applied.connect(func(d: Dictionary) -> void: deltas.append(d))
	host.request_edit(_top(1, 1), TerrainGenerator.AIR)
	host.request_edit(_top(5, 5), TerrainGenerator.AIR)
	var r := client.receive_delta(deltas[1])
	assert_true(r.get("need_resync", false), "gap detected")
	assert_eq(client.edit_log.get_block(_top(5, 5)), WorldEditLog.NO_EDIT, "nothing applied after a gap")
	host.free()
	client.free()


func test_checksum_depends_on_every_edit() -> void:
	var a := WorldEditLog.new(SEED)
	var b := WorldEditLog.new(SEED)
	assert_eq(a.checksum(), b.checksum())
	assert_eq(a.checksum().length(), 12)
	a.request_edit(1, Vector3i(0, 10, 0), 3)
	assert_true(a.checksum() != b.checksum())
	b.request_edit(1, Vector3i(0, 10, 0), 3)
	assert_eq(a.checksum(), b.checksum())
	assert_true(WorldEditLog.new(SEED + 1).checksum() != WorldEditLog.new(SEED).checksum(), "seed counts")


func test_rate_limit() -> void:
	var s := EditSync.new()
	for i in EditSync.MAX_EDITS_PER_SEC:
		assert_true(s.allow_rate(7, 1000 + i))
	assert_false(s.allow_rate(7, 1500), "31st edit within a second is dropped")
	assert_true(s.allow_rate(8, 1500), "other players unaffected")
	assert_true(s.allow_rate(7, 2001), "next second is fine again")
	s.free()


## Builds a host-side EditSync with a joined guest (peer 2) standing at `guest_pos`.
func _host_sync(guest_pos: Vector3) -> Dictionary:
	var c := _controller()
	host.add_child(c)
	var guest := Inventory.new(c.registry)
	guest.add("planks", 3)
	c.inventories[2] = guest
	var body := Node3D.new()
	host.add_child(body)
	body.global_position = guest_pos
	var s := EditSync.new()
	s.player_for = func(id: int) -> Node3D: return body if id == 2 else null
	host.add_child(s)
	s.building = c
	var mm := host.get_node("/root/MultiplayerManager")
	mm.players[2] = {"name": "Guest"}
	return {"c": c, "s": s, "body": body, "guest": guest, "mm": mm}


func _free_host_sync(h: Dictionary) -> void:
	h.mm.players.erase(2)
	h.s.free()
	h.body.free()
	h.c.free()


func test_host_checks_requests_from_the_server_side_position() -> void:
	var top := _top(0, 0)
	var h := _host_sync(Vector3(top) + Vector3(0.5, 1, 0.5))
	var s: EditSync = h.s
	assert_eq(s.handle_request(99, top.x, top.y, top.z, 0).error, "not_joined")
	assert_eq(s.handle_request(2, "1", top.y, top.z, 0).error, "malformed")
	assert_eq(s.handle_request(2, top.x, top.y, top.z, 1.5).error, "malformed")
	var ok := s.handle_request(2, top.x, top.y + 1, top.z, BlockLibrary.PLANKS)
	assert_true(ok.ok, str(ok))
	assert_eq(h.guest.count("planks"), 2)
	# The guest walks 50 blocks away: the host refuses, whatever the client believes.
	h.body.global_position += Vector3(50, 0, 0)
	assert_eq(s.handle_request(2, top.x, top.y + 2, top.z, BlockLibrary.PLANKS).error, "out_of_reach")
	assert_eq(h.guest.count("planks"), 2, "refused edits cost nothing")
	_free_host_sync(h)


func test_requests_need_a_player_body() -> void:
	var h := _host_sync(Vector3.ZERO)
	h.s.player_for = func(_id: int) -> Node3D: return null
	assert_eq(h.s.handle_request(2, 0, 10, 0, 0).error, "no_player")
	_free_host_sync(h)


func test_inventory_replace_keeps_the_same_object() -> void:
	var reg := ItemRegistry.load_file()
	var shown := Inventory.new(reg)
	var fired := [0]
	shown.changed.connect(func() -> void: fired[0] += 1)
	var host_copy := Inventory.new(reg)
	host_copy.add("glass", 4)
	shown.replace_with(Inventory.from_dict(host_copy.to_dict(), reg))
	assert_eq(shown.count("glass"), 4)
	assert_eq(fired[0], 1, "hotbar is told to refresh")


func test_debug_console_commands() -> void:
	var dc := DebugConsole.new()
	dc.add_command("seq", func() -> String: return "seq 3")
	assert_eq(dc.run("/seq"), "seq 3")
	assert_eq(dc.run("  /SEQ "), "seq 3")
	var unknown := dc.run("/nope")
	assert_true(unknown.contains("/nope") and unknown.contains("/seq"), unknown)
	dc.free()
