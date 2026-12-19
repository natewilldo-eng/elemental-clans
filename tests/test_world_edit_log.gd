extends "res://tests/base_test.gd"

const Log := preload("res://scripts/systems/building/world_edit_log.gd")


func _rand_pos(rng: RandomNumberGenerator) -> Vector3i:
	return Vector3i(rng.randi_range(-40, 40), rng.randi_range(0, 30), rng.randi_range(-40, 40))


## Fills `host` with n random accepted edits and returns the deltas in order.
func _random_edits(host, rng: RandomNumberGenerator, n: int) -> Array:
	var deltas: Array = []
	while deltas.size() < n:
		var r: Dictionary = host.request_edit(rng.randi_range(1, 4), _rand_pos(rng), rng.randi_range(0, 5))
		if r["ok"]:
			deltas.append(r["delta"])
	return deltas


# --- Host validation -----------------------------------------------------------------------

func test_valid_edit_gets_sequence_numbers() -> void:
	var log = Log.new(42)
	var a: Dictionary = log.request_edit(1, Vector3i(1, 2, 3), 5)
	var b: Dictionary = log.request_edit(2, Vector3i(1, 2, 4), 6)
	assert_true(a["ok"] and b["ok"])
	assert_eq(a["delta"]["seq"], 1)
	assert_eq(b["delta"]["seq"], 2)
	assert_eq(b["delta"]["by"], 2)
	assert_eq(log.seq, 2)
	assert_eq(log.get_block(Vector3i(1, 2, 3)), 5)
	assert_eq(log.get_block(Vector3i(9, 9, 9)), Log.NO_EDIT)


func test_break_and_replace() -> void:
	var log = Log.new()
	log.request_edit(1, Vector3i(0, 0, 0), 3)
	var r: Dictionary = log.request_edit(1, Vector3i(0, 0, 0), Log.AIR)
	assert_true(r["ok"])
	assert_eq(log.get_block(Vector3i(0, 0, 0)), Log.AIR)
	assert_eq(log.edit_count(), 1, "same position is one stored edit")


func test_rejects_invalid_edits_without_touching_state() -> void:
	var log = Log.new()
	var cases := [
		[Vector3i(0, log.max_y + 1, 0), 1, "out_of_bounds"],
		[Vector3i(0, log.min_y - 1, 0), 1, "out_of_bounds"],
		[Vector3i(log.max_horizontal + 1, 0, 0), 1, "out_of_bounds"],
		[Vector3i(0, 0, 0), -1, "invalid_block"],
		[Vector3i(0, 0, 0), Log.MAX_BLOCK_ID + 1, "invalid_block"],
	]
	for c in cases:
		var r: Dictionary = log.request_edit(1, c[0], c[1])
		assert_false(r["ok"])
		assert_eq(r.get("error"), c[2], str(c))
	assert_eq(log.seq, 0)
	assert_eq(log.edit_count(), 0)


func test_allowed_block_list() -> void:
	var log = Log.new()
	log.allowed_block_ids = {1: true, 2: true}
	assert_true(log.request_edit(1, Vector3i.ZERO, 1)["ok"])
	assert_true(log.request_edit(1, Vector3i(1, 0, 0), Log.AIR)["ok"], "air is always allowed")
	assert_eq(log.request_edit(1, Vector3i(2, 0, 0), 99).get("error"), "invalid_block")


func test_reach_limit() -> void:
	var log = Log.new()
	assert_true(log.request_edit(1, Vector3i(5, 0, 0), 1, Vector3(0, 0, 0))["ok"])
	assert_eq(log.request_edit(1, Vector3i(50, 0, 0), 1, Vector3(0, 0, 0)).get("error"), "out_of_reach")
	assert_true(log.request_edit(1, Vector3i(50, 0, 0), 1)["ok"], "no player_pos means the check is skipped")


func test_no_change_edits_are_rejected_and_do_not_bump_seq() -> void:
	var log = Log.new()
	log.request_edit(1, Vector3i.ZERO, 4)
	var r: Dictionary = log.request_edit(1, Vector3i.ZERO, 4)
	assert_eq(r.get("error"), "no_change")
	assert_eq(log.seq, 1)


func test_terrain_getter_rejects_redundant_edits() -> void:
	var log = Log.new()
	log.terrain_getter = func(pos: Vector3i): return 7 if pos.y < 10 else 0
	assert_eq(log.request_edit(1, Vector3i(0, 5, 0), 7).get("error"), "no_change", "placing what terrain already has")
	assert_eq(log.request_edit(1, Vector3i(0, 20, 0), 0).get("error"), "no_change", "breaking air")
	assert_true(log.request_edit(1, Vector3i(0, 5, 0), 0)["ok"], "digging solid terrain is a real edit")


func test_chunk_math_handles_negative_coordinates() -> void:
	assert_eq(Log.chunk_of(Vector3i(0, 0, 0)), Vector3i(0, 0, 0))
	assert_eq(Log.chunk_of(Vector3i(15, 15, 15)), Vector3i(0, 0, 0))
	assert_eq(Log.chunk_of(Vector3i(16, 0, -1)), Vector3i(1, 0, -1))
	assert_eq(Log.chunk_of(Vector3i(-16, -17, -15)), Vector3i(-1, -2, -1))


# --- Client application ------------------------------------------------------------------

func test_client_applies_in_order_and_ignores_duplicates() -> void:
	var host = Log.new(1)
	var client = Log.new(1)
	var d1: Dictionary = host.request_edit(1, Vector3i(0, 0, 0), 1)["delta"]
	var d2: Dictionary = host.request_edit(1, Vector3i(0, 1, 0), 2)["delta"]
	assert_true(client.apply_delta(d1)["ok"])
	assert_true(client.apply_delta(d1).get("duplicate", false))
	assert_true(client.apply_delta(d2)["ok"])
	assert_true(client.equals(host))


func test_client_detects_gap_and_resyncs_from_journal() -> void:
	var host = Log.new(1)
	var client = Log.new(1)
	var deltas := _random_edits(host, RandomNumberGenerator.new(), 10)
	for i in range(10):
		if i == 4:
			continue # lose delta #5
		var r: Dictionary = client.apply_delta(deltas[i])
		if i < 4:
			assert_true(r["ok"])
		else:
			assert_eq(r.get("error"), "gap")
			assert_true(r.get("need_resync", false))
	assert_eq(client.seq, 4, "gap must not advance seq")
	for d in host.edits_since(client.seq):
		assert_true(client.apply_delta(d)["ok"])
	assert_true(client.equals(host))


func test_client_rejects_malformed_and_out_of_range_deltas() -> void:
	var client = Log.new()
	for bad in [{}, {"seq": 1}, {"seq": "x", "x": 0, "y": 0, "z": 0, "id": 1},
			{"seq": 1, "x": 0, "y": 99999, "z": 0, "id": 1}, {"seq": 1, "x": 0, "y": 0, "z": 0, "id": -4},
			{"seq": 1, "x": 0.5, "y": 0, "z": 0, "id": 1}]:
		assert_false(client.apply_delta(bad)["ok"], str(bad))
	assert_eq(client.seq, 0)
	assert_eq(client.edit_count(), 0)


func test_host_and_client_converge_under_duplicate_delivery_fuzz() -> void:
	var rng := RandomNumberGenerator.new()
	for seed_value in range(25):
		rng.seed = seed_value
		var host = Log.new(seed_value)
		var client = Log.new(seed_value)
		var deltas := _random_edits(host, rng, 150)
		for d in deltas:
			assert_true(client.apply_delta(d)["ok"])
			if rng.randf() < 0.3:
				assert_true(client.apply_delta(d).get("duplicate", false))
		if not client.equals(host):
			assert_true(false, "diverged at seed %d" % seed_value)
			return


func test_journal_catch_up_and_limit() -> void:
	var host = Log.new()
	host.journal_limit = 5
	var deltas := _random_edits(host, RandomNumberGenerator.new(), 12)
	assert_eq(host.edits_since(12).size(), 0)
	var recent: Array = host.edits_since(9)
	assert_eq(recent.size(), 3)
	assert_eq(recent[0]["seq"], 10)
	assert_eq(host.edits_since(7).size(), 5, "oldest journal entry is seq 8")
	assert_eq(host.edits_since(6), null, "journal no longer reaches seq 7 -> need full snapshot")
	assert_eq(deltas.size(), 12)


# --- Late join ----------------------------------------------------------------------------

func test_late_join_with_deltas_arriving_during_download() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var host = Log.new(555)
	_random_edits(host, rng, 120)
	var packets: Array = host.snapshot_packets(25)
	assert_true(packets.size() > 3, "should be split into several packets")
	assert_eq(packets[0]["kind"], "header")
	# While the joiner downloads, the host keeps editing. The joiner buffers those deltas.
	var buffered := _random_edits(host, rng, 30)
	var overlap: Array = host.edits_since(host.seq - 35) # includes some deltas older than the snapshot
	var r := Log.from_packets(packets)
	assert_true(r["ok"], str(r))
	var joiner = r["log"]
	assert_eq(joiner.seq, 120)
	for d in overlap:
		assert_true(joiner.apply_delta(d)["ok"], "buffered/overlapping delta should apply or be ignored")
	assert_true(joiner.equals(host))
	assert_eq(buffered.size(), 30)


func test_incomplete_snapshot_is_detected() -> void:
	var host = Log.new(1)
	_random_edits(host, RandomNumberGenerator.new(), 60)
	var packets: Array = host.snapshot_packets(10)
	var missing := packets.duplicate()
	missing.remove_at(3)
	assert_eq(Log.from_packets(missing)["error"], "incomplete_snapshot")
	assert_eq(Log.from_packets(packets.slice(0, packets.size() - 1))["error"], "incomplete_snapshot")
	assert_eq(Log.from_packets([])["error"], "bad_header")
	var swapped := packets.duplicate()
	var tmp = swapped[1]
	swapped[1] = swapped[2]
	swapped[2] = tmp
	assert_eq(Log.from_packets(swapped)["error"], "incomplete_snapshot", "out-of-order packets are refused")
	assert_true(Log.from_packets(packets)["ok"])


func test_empty_world_snapshot_round_trips() -> void:
	var host = Log.new(7)
	var r := Log.from_packets(host.snapshot_packets())
	assert_true(r["ok"])
	assert_true(r["log"].equals(host))


# --- Serialization ----------------------------------------------------------------------------

func test_dict_round_trip_through_json_with_huge_seed() -> void:
	var host = Log.new(9007199254740993) # 2^53 + 1: not representable as a JSON double
	_random_edits(host, RandomNumberGenerator.new(), 80)
	var j := JSON.new()
	assert_eq(j.parse(JSON.stringify(host.to_dict())), OK)
	var r := Log.from_dict(j.data)
	assert_true(r["ok"])
	assert_eq(r["dropped"], 0)
	assert_eq(r["log"].world_seed, 9007199254740993)
	assert_true(r["log"].equals(host))


func test_to_dict_is_deterministic() -> void:
	var a = Log.new(3)
	var b = Log.new(3)
	var edits := [[Vector3i(5, 1, 5), 2], [Vector3i(-20, 3, 40), 1], [Vector3i(0, 0, 0), 4]]
	for e in edits:
		a.request_edit(1, e[0], e[1])
	for i in range(edits.size() - 1, -1, -1):
		b.request_edit(1, edits[i][0], edits[i][1])
	a.seq = 0
	b.seq = 0
	assert_eq(JSON.stringify(a.to_dict()), JSON.stringify(b.to_dict()), "same edits, any insertion order -> same bytes")


func test_hostile_dict_drops_bad_rows_without_crashing() -> void:
	var d := {
		"format_version": 1, "seed": "5", "seq": 3,
		"chunks": [
			{"e": [[0, 0, 0, 1], [0, 9999, 0, 1], [0, 0, 0, -5], "junk", [1, 2], [1.5, 2, 3, 4]]},
			"bad",
			{"e": 5},
		],
	}
	var r := Log.from_dict(d)
	assert_true(r["ok"])
	assert_eq(r["dropped"], 7)
	assert_eq(r["log"].edit_count(), 1)
	assert_eq(r["log"].get_block(Vector3i.ZERO), 1)
	assert_eq(r["log"].world_seed, 5)


func test_newer_format_is_refused() -> void:
	var r := Log.from_dict({"format_version": 99, "chunks": []})
	assert_false(r["ok"])
	assert_eq(r["error"], "newer_version")
