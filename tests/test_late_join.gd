extends "res://tests/base_test.gd"

## T5: late join (snapshot + buffered deltas) and resync, with a host and clients wired together in
## one process through EditSync.transport instead of the network.

const SEED := 12345

var mm: Node
var host_sync: EditSync
var clients: Dictionary = {}  # peer id -> EditSync
## Peers whose messages are lost while true (both directions), e.g. a client that is "away".
var offline: Dictionary = {}


func _controller(items: Dictionary = {}) -> BuildingController:
	var reg := ItemRegistry.load_file()
	var inv := Inventory.new(reg)
	for item in items:
		inv.add(item, items[item])
	var c := BuildingController.new()
	c.setup(SEED, reg, inv)
	return c


func _setup_host() -> void:
	mm = host.get_node("/root/MultiplayerManager")
	host_sync = EditSync.new()
	host.add_child(host_sync)
	host_sync.new_inventory = func() -> Inventory: return Inventory.new(ItemRegistry.load_file())
	host_sync.transport = func(peer: int, method: StringName, args: Array) -> void:
		if clients.has(peer) and not offline.has(peer):
			clients[peer].callv(method, args)
	host_sync.attach(_controller({"planks": 50, "glass": 50}), 1)


## A client that connects and says hello (the host then sends the world).
func _join(id: int) -> EditSync:
	var s := EditSync.new()
	host.add_child(s)
	s.transport = func(_peer: int, method: StringName, args: Array) -> void:
		if offline.has(id):
			return
		match method:
			&"req_edit":
				host_sync.handle_request(id, args[0], args[1], args[2], args[3])
			&"resync":
				host_sync.handle_resync(id, args[0], Time.get_ticks_msec())
	var c := _controller()
	c.send_request = func(_p: Vector3i, _i: int) -> void: pass
	s.attach(c, 0)
	clients[id] = s
	mm.players[id] = {"name": "P%d" % id}
	host_sync.add_player(id)  # what peer_joined does on the host
	return s


func _cleanup() -> void:
	for id in clients:
		mm.players.erase(id)
		clients[id].building.free()
		clients[id].free()
	host_sync.building.free()
	host_sync.free()
	clients.clear()
	offline.clear()


## The host digs out `n` dirt blocks in a row along x = start.., under the turf (so no plant on it comes
## loose too: each is one new edit).
func _host_edits(n: int, start: int = 0) -> void:
	for i in n:
		var x := start + i
		var top := Vector3i(x, TerrainGenerator.height_at(SEED, x, 7) - 2, 7)
		assert_true(host_sync.building.request_edit(top, TerrainGenerator.AIR).ok)


func _hash(s: EditSync) -> String:
	return s.building.edit_log.checksum()


func test_late_joiner_gets_the_whole_world() -> void:
	_setup_host()
	_host_edits(5)
	var c := _join(2)
	assert_eq(c.state, EditSync.State.LIVE)
	assert_eq(c.building.edit_log.seq, 5)
	assert_eq(_hash(c), _hash(host_sync), "late joiner sees every earlier edit")
	_host_edits(3, 100)
	assert_eq(_hash(c), _hash(host_sync), "and every later one")
	var third := _join(3)
	assert_eq(_hash(third), _hash(host_sync), "a third player joining mid-session too")
	_cleanup()


func test_large_world_spans_several_packets() -> void:
	_setup_host()
	_host_edits(EditSync.SNAPSHOT_EDITS_PER_PACKET + 10)
	var c := _join(2)
	# Digging grass also pops the flowers on it: more edits than digs.
	var count: int = host_sync.building.edit_log.edit_count()
	assert_true(count > EditSync.SNAPSHOT_EDITS_PER_PACKET, "needs more than one packet")
	assert_eq(c.building.edit_log.edit_count(), count)
	assert_eq(_hash(c), _hash(host_sync))
	_cleanup()


func test_deltas_during_download_are_buffered() -> void:
	_setup_host()
	_host_edits(4)
	var c := EditSync.new()
	host.add_child(c)
	c.attach(_controller(), 0)
	var lived := [0]
	c.went_live.connect(func() -> void: lived[0] += 1)
	var packets := host_sync.building.edit_log.snapshot_packets(2)  # header + 2 edit packets
	c.snapshot_packet(packets[0])
	c.snapshot_packet(packets[1])
	# Edits keep happening while the download is in flight; one old delta arrives again too.
	var deltas: Array = []
	host_sync.building.edit_applied.connect(func(d: Dictionary) -> void: deltas.append(d))
	_host_edits(2, 50)
	for d in deltas:
		c.edit_delta(d)
	c.edit_delta(host_sync.building.edit_log.edits_since(0)[0])  # seq 1 again: a duplicate
	assert_eq(c.state, EditSync.State.DOWNLOADING)
	assert_eq(c.building.edit_log.seq, 0, "nothing applied before the snapshot is complete")
	c.snapshot_packet(packets[2])
	assert_eq(c.state, EditSync.State.LIVE)
	assert_eq(lived[0], 1)
	assert_eq(_hash(c), _hash(host_sync))
	assert_false(c.awaiting_resync, "buffered deltas fit without a gap")
	c.building.free()
	c.free()
	host_sync.building.free()
	host_sync.free()


func test_dropped_delta_is_detected_and_resynced() -> void:
	_setup_host()
	var a := _join(2)
	var b := _join(3)
	_host_edits(2)
	host_sync.drop_next(2)
	_host_edits(1, 20)  # peer 2 never gets this one
	assert_eq(a.building.edit_log.seq, 2, "peer 2 missed edit #3")
	assert_eq(_hash(b), _hash(host_sync), "peer 3 unaffected")
	_host_edits(1, 30)  # #4 shows peer 2 the gap; it asks, the host resends #3 and #4
	assert_eq(_hash(a), _hash(host_sync), "/hash matches again after resync")
	assert_false(a.awaiting_resync)
	_host_edits(2, 40)
	assert_eq(_hash(a), _hash(host_sync))
	_cleanup()


func test_far_behind_client_gets_a_full_snapshot() -> void:
	_setup_host()
	host_sync.building.edit_log.journal_limit = 3
	var c := _join(2)
	_host_edits(1)
	offline[2] = true
	_host_edits(6, 10)  # lost; the host only remembers the last 3
	offline.erase(2)
	_host_edits(1, 30)
	assert_eq(c.state, EditSync.State.LIVE)
	assert_eq(_hash(c), _hash(host_sync), "caught up through a snapshot")
	assert_eq(c.building.edit_log.seq, 8)
	_cleanup()


func test_resync_requests_are_limited_and_checked() -> void:
	_setup_host()
	_join(2)
	assert_eq(host_sync.handle_resync(99, 0, 10000), "ignored", "unknown peer")
	assert_eq(host_sync.handle_resync(2, "0", 10000), "ignored", "malformed seq")
	assert_eq(host_sync.handle_resync(2, 0, 10000), "deltas")
	assert_eq(host_sync.handle_resync(2, 0, 10500), "ignored", "at most one per second")
	assert_eq(host_sync.handle_resync(2, 0, 11000), "deltas")
	assert_eq(host_sync.handle_resync(2, -5, 12000), "snapshot", "before the journal: full snapshot")
	_cleanup()


func test_client_asks_again_if_the_answer_was_lost() -> void:
	_setup_host()
	var c := _join(2)
	var asked: Array = []
	c.resync_requested.connect(func(seq: int) -> void: asked.append(seq))
	host_sync.drop_next(2)
	_host_edits(1)
	offline[2] = true  # ... and the resync request is lost as well
	c.edit_delta({"seq": 2, "x": 0, "y": 5, "z": 0, "id": 0, "by": 1})
	offline.erase(2)
	assert_eq(asked, [0])
	assert_true(c.awaiting_resync)
	c.edit_delta({"seq": 3, "x": 0, "y": 6, "z": 0, "id": 0, "by": 1})
	assert_eq(asked, [0], "no flood while waiting for the answer")
	c._resync_sent_msec -= EditSync.RESYNC_RETRY_MSEC
	_host_edits(1, 60)
	assert_eq(asked, [0, 0], "asks again after the retry time")
	assert_eq(_hash(c), _hash(host_sync))
	_cleanup()


func test_snapshot_for_another_seed_is_refused() -> void:
	var other := WorldEditLog.new(SEED + 1)
	var c := EditSync.new()
	host.add_child(c)
	c.attach(_controller(), 0)
	var failed: Array = []
	c.snapshot_failed.connect(func(e: String) -> void: failed.append(e))
	for p in other.snapshot_packets():
		c.snapshot_packet(p)
	assert_eq(failed, ["wrong_seed"])
	assert_eq(c.state, EditSync.State.DOWNLOADING)
	assert_true(Strings.has("net.snapshot_failed"))
	c.building.free()
	c.free()


func test_new_header_restarts_an_incomplete_download() -> void:
	_setup_host()
	_host_edits(6)
	var c := EditSync.new()
	host.add_child(c)
	c.attach(_controller(), 0)
	var packets := host_sync.building.edit_log.snapshot_packets(2)
	c.snapshot_packet(packets[0])
	c.snapshot_packet(packets[1])  # the rest never comes; the host sends the world again
	for p in packets:
		c.snapshot_packet(p)
	assert_eq(c.state, EditSync.State.LIVE)
	assert_eq(_hash(c), _hash(host_sync))
	c.building.free()
	c.free()
	host_sync.building.free()
	host_sync.free()


func test_console_passes_arguments() -> void:
	var dc := DebugConsole.new()
	var got: Array = []
	dc.add_command("dropnext", func(args: PackedStringArray) -> String:
		got.append(args)
		return "ok")
	dc.add_command("seq", func() -> String: return "s")
	assert_eq(dc.run("/dropnext 123"), "ok")
	assert_eq(dc.run("/dropnext"), "ok")
	assert_eq(got, [PackedStringArray(["123"]), PackedStringArray()])
	assert_eq(dc.run("/seq extra words"), "s", "commands without arguments ignore extras")
	dc.free()
