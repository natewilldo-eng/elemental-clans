class_name WorldEditLog
extends RefCounted
## Host-authoritative record of every block edit made on top of seed-generated terrain.
## Pure logic: no scenes, no networking, no Voxel Tools. The networking layer just moves the
## dictionaries this class produces (see docs/EDIT_PROTOCOL.md).
##
## HOST:    var r = log.request_edit(player_id, pos, block_id, player_pos)
##          if r.ok: broadcast r.delta to every peer (reliable, ordered).
## CLIENT:  var r = log.apply_delta(delta)      # idempotent; reports gaps
##          if r.get("need_resync"): ask host for edits_since(seq) or a full snapshot.
## JOIN:    host sends snapshot_packets(); joiner calls from_packets(), then applies any deltas it
##          buffered while downloading (duplicates are ignored automatically).
##
## Terrain itself is NOT stored: every peer regenerates it from `world_seed`.

signal edit_applied(delta: Dictionary)

const FORMAT_VERSION := 1
const CHUNK_SIZE := 16
const AIR := 0
## get_block() result for a position nobody has edited (use generated terrain).
const NO_EDIT := -1
const MAX_BLOCK_ID := 65535

var world_seed: int = 0
## Sequence number of the last applied edit. Deltas must arrive as seq+1, seq+2, ...
var seq: int = 0

# Validation limits (host-side policy; clients re-check so a bad packet can't crash them).
var min_y: int = Underhaven.BOTTOM
var max_y: int = 319
var max_horizontal: int = 1000000
var max_reach: float = 8.0
## Empty = any block id 0..MAX_BLOCK_ID is allowed. Otherwise only these (AIR always allowed).
var allowed_block_ids: Dictionary = {}
## Optional host-side hook: Callable(pos: Vector3i) -> int. Lets the host reject edits that would
## not change the world (e.g. "break" a block that is already air in the terrain).
var terrain_getter: Callable
## How many recent deltas to keep for cheap catch-up of briefly-disconnected clients.
var journal_limit: int = 10000

var _chunks: Dictionary = {} # Vector3i chunk key -> {Vector3i pos -> int block_id}
var _journal: Array[Dictionary] = []
var _edit_count: int = 0


func _init(p_seed: int = 0) -> void:
	world_seed = p_seed


# --- Queries ----------------------------------------------------------------------------

static func chunk_of(pos: Vector3i) -> Vector3i:
	return Vector3i(
		floori(float(pos.x) / CHUNK_SIZE),
		floori(float(pos.y) / CHUNK_SIZE),
		floori(float(pos.z) / CHUNK_SIZE))


## Block id at pos if edited, else NO_EDIT.
func get_block(pos: Vector3i) -> int:
	var chunk: Variant = _chunks.get(chunk_of(pos))
	if chunk == null:
		return NO_EDIT
	return int(chunk.get(pos, NO_EDIT))


func edit_count() -> int:
	return _edit_count


## Edits inside one chunk as {Vector3i -> block_id} (a copy). Use to re-apply a chunk after loading it.
func chunk_edits(chunk_key: Vector3i) -> Dictionary:
	var chunk: Variant = _chunks.get(chunk_key)
	return {} if chunk == null else (chunk as Dictionary).duplicate()


func chunk_keys() -> Array:
	return _chunks.keys()


## Empty string if (pos, block_id) is acceptable, otherwise an error code.
func check_edit(pos: Vector3i, block_id: int) -> String:
	if pos.y < min_y or pos.y > max_y or absi(pos.x) > max_horizontal or absi(pos.z) > max_horizontal:
		return "out_of_bounds"
	if block_id < 0 or block_id > MAX_BLOCK_ID:
		return "invalid_block"
	if not allowed_block_ids.is_empty() and block_id != AIR and not allowed_block_ids.has(block_id):
		return "invalid_block"
	return ""


# --- Host: accept edits -----------------------------------------------------------------

## Validates and applies a player's edit request. On success returns {ok: true, delta}; the host
## must broadcast `delta` to all peers. On failure returns {ok: false, error}.
## Pass player_pos (Vector3) to enforce max_reach; pass null to skip the check.
func request_edit(player_id: int, pos: Vector3i, block_id: int, player_pos: Variant = null) -> Dictionary:
	var err := check_edit(pos, block_id)
	if err != "":
		return {"ok": false, "error": err}
	if player_pos is Vector3:
		var center := Vector3(pos) + Vector3(0.5, 0.5, 0.5)
		if (player_pos as Vector3).distance_to(center) > max_reach:
			return {"ok": false, "error": "out_of_reach"}
	var current := get_block(pos)
	if current == NO_EDIT and terrain_getter.is_valid():
		current = int(terrain_getter.call(pos))
	if current == block_id:
		return {"ok": false, "error": "no_change"}
	seq += 1
	var delta := {"seq": seq, "x": pos.x, "y": pos.y, "z": pos.z, "id": block_id, "by": player_id}
	_store(pos, block_id)
	_push_journal(delta)
	edit_applied.emit(delta)
	return {"ok": true, "delta": delta}


# --- Client: apply host deltas ----------------------------------------------------------

## Applies a delta from the host. Safe to call with duplicates, reordered or malformed input.
##   {ok: true}                          applied
##   {ok: true, duplicate: true}         already had it; ignored
##   {ok: false, error: "gap", need_resync: true}   missed an earlier delta
##   {ok: false, error: "malformed" | "invalid_*", need_resync: true}
func apply_delta(delta: Dictionary) -> Dictionary:
	var s := int_or(delta.get("seq"), -1)
	var parsed := _parse_xyzid([delta.get("x"), delta.get("y"), delta.get("z"), delta.get("id")])
	if s < 1 or parsed.is_empty():
		return {"ok": false, "error": "malformed", "need_resync": true}
	if s <= seq:
		return {"ok": true, "duplicate": true}
	if s != seq + 1:
		return {"ok": false, "error": "gap", "need_resync": true, "have": seq}
	var pos: Vector3i = parsed["pos"]
	var err := check_edit(pos, parsed["id"])
	if err != "":
		return {"ok": false, "error": err, "need_resync": true}
	seq = s
	_store(pos, parsed["id"])
	var clean := {"seq": s, "x": pos.x, "y": pos.y, "z": pos.z, "id": parsed["id"], "by": int_or(delta.get("by"), 0)}
	_push_journal(clean)
	edit_applied.emit(clean)
	return {"ok": true}


## Deltas with seq > from_seq, in order, for catching up a briefly-disconnected client.
## Returns null if the journal no longer reaches back that far: send a full snapshot instead.
func edits_since(from_seq: int) -> Variant:
	if from_seq >= seq:
		return []
	var first := seq + 1 if _journal.is_empty() else int(_journal[0]["seq"])
	if from_seq < first - 1:
		return null
	var out: Array[Dictionary] = []
	for d in _journal:
		if int(d["seq"]) > from_seq:
			out.append(d.duplicate())
	return out


# --- Snapshots (late join) & save format ---------------------------------------------

## Whole state as a JSON-safe dictionary (used for saves). Deterministic ordering.
## The seed is stored as a string because JSON numbers are doubles and lose 64-bit precision.
func to_dict() -> Dictionary:
	var chunks: Array = []
	for entry in _canonical():
		var c: Vector3i = entry["c"]
		chunks.append({"c": [c.x, c.y, c.z], "e": entry["rows"]})
	return {"format_version": FORMAT_VERSION, "seed": str(world_seed), "seq": seq, "chunks": chunks}


## Result: {ok, log, dropped, error}. Bad rows are dropped (and counted), never fatal.
## Saves from a NEWER format are refused (ok=false, error="newer_version") rather than risk corrupting them.
static func from_dict(d: Dictionary) -> Dictionary:
	var version := int_or(d.get("format_version"), 0)
	if version > FORMAT_VERSION:
		return {"ok": false, "log": null, "dropped": 0, "error": "newer_version"}
	var log := WorldEditLog.new(int_or(d.get("seed"), 0))
	log.seq = maxi(int_or(d.get("seq"), 0), 0)
	var dropped := 0
	if d.get("chunks") is Array:
		for ch in d["chunks"]:
			if not (ch is Dictionary) or not (ch.get("e") is Array):
				dropped += 1
				continue
			for row in ch["e"]:
				if not log._load_row(row):
					dropped += 1
	return {"ok": true, "log": log, "dropped": dropped, "error": ""}


## Splits the state into network-sized packets: one header, then edit packets of at most
## max_edits_per_packet rows. Send reliably and in order.
func snapshot_packets(max_edits_per_packet: int = 2000) -> Array[Dictionary]:
	var rows: Array = []
	for entry in _canonical():
		rows.append_array(entry["rows"])
	var per := maxi(max_edits_per_packet, 1)
	var packet_count := ceili(float(rows.size()) / per)
	var packets: Array[Dictionary] = [{
		"kind": "header", "format_version": FORMAT_VERSION, "seed": str(world_seed), "seq": seq,
		"total_edits": rows.size(), "packet_count": packet_count,
	}]
	for i in packet_count:
		packets.append({"kind": "edits", "index": i, "e": rows.slice(i * per, (i + 1) * per)})
	return packets


## Rebuilds a log from snapshot_packets() output. Fails with "incomplete_snapshot" if anything is missing.
static func from_packets(packets: Array) -> Dictionary:
	if packets.is_empty() or not (packets[0] is Dictionary) or packets[0].get("kind") != "header":
		return {"ok": false, "log": null, "dropped": 0, "error": "bad_header"}
	var h: Dictionary = packets[0]
	if int_or(h.get("format_version"), 0) > FORMAT_VERSION:
		return {"ok": false, "log": null, "dropped": 0, "error": "newer_version"}
	var expected_packets := int_or(h.get("packet_count"), -1)
	if expected_packets < 0 or packets.size() - 1 != expected_packets:
		return {"ok": false, "log": null, "dropped": 0, "error": "incomplete_snapshot"}
	var log := WorldEditLog.new(int_or(h.get("seed"), 0))
	log.seq = maxi(int_or(h.get("seq"), 0), 0)
	var dropped := 0
	var seen := 0
	for i in expected_packets:
		var p: Variant = packets[i + 1]
		if not (p is Dictionary) or p.get("kind") != "edits" or int_or(p.get("index"), -1) != i or not (p.get("e") is Array):
			return {"ok": false, "log": null, "dropped": 0, "error": "incomplete_snapshot"}
		for row in p["e"]:
			seen += 1
			if not log._load_row(row):
				dropped += 1
	if seen != int_or(h.get("total_edits"), -1):
		return {"ok": false, "log": null, "dropped": 0, "error": "incomplete_snapshot"}
	return {"ok": true, "log": log, "dropped": dropped, "error": ""}


## Short fingerprint of the whole world state (seed, seq and every edit). Two peers with the same
## checksum have the same world. Used by the `/hash` debug command.
func checksum() -> String:
	return var_to_str([str(world_seed), seq, _flat()]).sha256_text().substr(0, 12)


## True if both logs describe exactly the same world (seed, seq and every edit).
func equals(other: WorldEditLog) -> bool:
	return world_seed == other.world_seed and seq == other.seq and _flat() == other._flat()


# --- Helpers ------------------------------------------------------------------------------

## Lenient int parsing for JSON-ish values (kept for callers; see JsonUtil).
static func int_or(v: Variant, default_value: int) -> int:
	return JsonUtil.int_or(v, default_value)


func _store(pos: Vector3i, block_id: int) -> void:
	var key := chunk_of(pos)
	if not _chunks.has(key):
		_chunks[key] = {}
	var chunk: Dictionary = _chunks[key]
	if not chunk.has(pos):
		_edit_count += 1
	chunk[pos] = block_id


func _push_journal(delta: Dictionary) -> void:
	_journal.append(delta)
	while _journal.size() > journal_limit:
		_journal.pop_front()


## Returns {pos, id} or {} if the four values are not valid integers.
func _parse_xyzid(vals: Array) -> Dictionary:
	var n: Array[int] = []
	for v in vals:
		var i := int_or(v, -2147483648)
		if i == -2147483648:
			return {}
		n.append(i)
	return {"pos": Vector3i(n[0], n[1], n[2]), "id": n[3]}


func _load_row(row: Variant) -> bool:
	if not (row is Array) or (row as Array).size() != 4:
		return false
	var parsed := _parse_xyzid(row)
	if parsed.is_empty() or check_edit(parsed["pos"], parsed["id"]) != "":
		return false
	_store(parsed["pos"], parsed["id"])
	return true


static func _vec_less(a: Vector3i, b: Vector3i) -> bool:
	if a.x != b.x:
		return a.x < b.x
	if a.y != b.y:
		return a.y < b.y
	return a.z < b.z


static func _row_less(a: Array, b: Array) -> bool:
	for i in 3:
		if a[i] != b[i]:
			return a[i] < b[i]
	return false


## Deterministic [{c: Vector3i, rows: [[x,y,z,id], ...]}] sorted by chunk, then position.
func _canonical() -> Array:
	var keys := _chunks.keys()
	keys.sort_custom(_vec_less)
	var out: Array = []
	for k in keys:
		var rows: Array = []
		var chunk: Dictionary = _chunks[k]
		for pos in chunk:
			rows.append([pos.x, pos.y, pos.z, int(chunk[pos])])
		rows.sort_custom(_row_less)
		out.append({"c": k, "rows": rows})
	return out


func _flat() -> Array:
	var rows: Array = []
	for entry in _canonical():
		rows.append_array(entry["rows"])
	return rows
