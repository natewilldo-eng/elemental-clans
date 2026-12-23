extends "res://tests/base_test.gd"

## S2-7: Wren keeps the watchtower: a daily route from the shared clock, and talking through
## DialogueService on the host (AI if configured, scripted lines otherwise or when it fails).

const SEED := 12345
const KEY := "watchtower:keeper"


func _marker() -> Dictionary:
	for m: Dictionary in StructurePlacer.structure("watchtower").markers_of("npc_spot"):
		if m.id == "keeper":
			return m
	return {}


func test_wren_keeps_the_tower_on_a_daily_route() -> void:
	var m := _marker()
	assert_eq(m.get("npc"), "wren_ellory")
	var r := NpcRoute.from_marker(m)
	assert_true(r != null, "the route parses and each leg starts where the last ended")
	var bph := 60.0
	assert_eq(r.at(3.0, bph).pos, Vector3(6, 1, 6), "asleep inside at night")
	assert_false(r.at(3.0, bph).walking)
	assert_eq(r.at(9.0, bph).pos, Vector3(8, 0, 11), "keeping the door in the morning")
	assert_eq(r.at(13.5, bph).pos, Vector3(8, 0, 1), "out on the grounds at midday")
	assert_eq(r.at(19.0, bph).pos, Vector3(8, 0, 11), "back at the door in the evening")
	assert_eq(r.at(23.9, bph).pos, Vector3(6, 1, 6), "inside again before midnight")
	var w := r.at(11.05, bph)
	assert_true(w.walking, "walking between")
	assert_near(w.pos.distance_to(Vector3(8, 0, 11)), 3.0, 0.01, "3 blocks along at 60 blocks an hour")
	assert_near(w.facing.length(), 1.0, 0.001)


func test_route_only_walks_where_there_is_room() -> void:
	# Every waypoint, and every block along a level stretch, has two air cells for the body and
	# something to stand on: the tower floor (y 1) or the flattened ground (y 0).
	var s := StructurePlacer.structure("watchtower")
	var r := NpcRoute.from_marker(_marker())
	for leg: Dictionary in r.legs:
		var path: Array[Vector3] = leg.path
		for i in path.size():
			var checks: Array[Vector3] = [path[i]]
			if i > 0 and is_equal_approx(path[i].y, path[i - 1].y):
				var n := ceili(path[i].distance_to(path[i - 1]) * 2.0)
				for k in n:
					checks.append(path[i - 1].lerp(path[i], float(k) / n))
			for p in checks:
				var cell := Vector3i(roundi(p.x), roundi(p.y), roundi(p.z))
				var where := "leg %.1f at %s" % [leg.leave, cell]
				assert_eq(s.block_at(cell), TerrainGenerator.AIR, "room for feet: " + where)
				assert_eq(s.block_at(cell + Vector3i.UP), TerrainGenerator.AIR, "room for head: " + where)
				if cell.y > 0:
					assert_true(s.block_at(cell + Vector3i.DOWN) != TerrainGenerator.AIR, "floor under: " + where)


func test_bad_routes_are_refused() -> void:
	assert_eq(NpcRoute.from_marker({}), null)
	assert_eq(NpcRoute.from_marker({"route": [{"leave": 6, "path": [[0, 0, 0]]}]}), null, "a path needs two points")
	assert_eq(NpcRoute.from_marker({"route": [{"leave": "6", "path": [[0, 0, 0], [1, 0, 0]]}]}), null)
	assert_eq(NpcRoute.from_marker({"route": [{"leave": 6, "path": [[0, 0, 0], [1, 0]]}]}), null)
	var broken := {"route": [{"leave": 6, "path": [[0, 0, 0], [1, 0, 0]]}, {"leave": 12, "path": [[5, 0, 5], [0, 0, 0]]}]}
	assert_eq(NpcRoute.from_marker(broken), null, "a leg must start where the last one ended")
	var ok := {"route": [{"leave": 6, "path": [[0, 0, 0], [1, 0, 0]]}, {"leave": 12, "path": [[1, 0, 0], [0, 0, 0]]}]}
	assert_true(NpcRoute.from_marker(ok) != null)


class FakeAI extends NPCDialogueProvider:
	var answer := {}
	var calls := 0
	func get_line(_npc: Dictionary, _context: Dictionary, _player_text: String) -> Dictionary:
		calls += 1
		return answer


func _host(guest_at: Vector3, dialogue: DialogueService) -> Dictionary:
	var body := Node3D.new()
	host.add_child(body)
	var s := NpcSync.new()
	s.player_for = func(id: int) -> Node3D: return body if id == 2 else null
	s.pet_info = func(peer: int) -> Dictionary: return {"name": "Biscuit", "state": "following"} if peer == 2 else {}
	host.add_child(s)
	var sent: Array = []
	s.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	s._hour_override = 9.0  # Wren is at the door
	s.setup(SEED, null, dialogue, 1)
	body.global_position = guest_at
	var mm := host.get_node("/root/MultiplayerManager")
	mm.players[2] = {"name": "Guest"}
	return {"s": s, "body": body, "sent": sent, "mm": mm}


func _free(h: Dictionary) -> void:
	h.mm.players.erase(2)
	h.s.free()
	h.body.free()


func test_talking_works_with_ai_off() -> void:
	var h := _host(Vector3(1000, 0, 0), DialogueService.new())
	var s: NpcSync = h.s
	assert_true(s.residents.has(KEY), "Wren lives at the tower")
	var door: Vector3 = s.where(KEY).pos
	assert_eq(door, Vector3(StructurePlacer.placements(SEED)[0].origin) + Vector3(8.5, 0, 11.5))
	assert_eq((await s.handle_talk(2, "nobody")).error, "unknown_npc")
	assert_eq((await s.handle_talk(9, KEY)).error, "no_player")
	assert_eq((await s.handle_talk(2, KEY)).error, "too_far")
	h.body.global_position = door + Vector3(2, 0, 0)
	var r: Dictionary = await s.handle_talk(2, KEY)
	assert_true(r.ok, str(r))
	assert_eq(r.source, "scripted")
	var wren: Dictionary = s.residents[KEY].npc
	assert_true(r.line in wren.fallback_lines.greet, "first she greets you")
	assert_eq(h.sent, [[2, &"npc_line", [KEY, r.line, r.emotion]]], "the line goes to the one who asked")
	assert_eq((await s.handle_talk(2, KEY)).error, "too_fast")
	s._last_ask[2] = -100000
	var again: Dictionary = await s.handle_talk(2, KEY)
	assert_true(again.line in wren.fallback_lines.chat, "then she chats")
	_free(h)


func test_lines_come_from_the_ai_and_fall_back_cleanly() -> void:
	var ai := FakeAI.new()
	ai.answer = {"ok": true, "line": "The lookout is lovely at dusk.", "emotion": "warm", "intent": "hint", "source": "ai"}
	var service := DialogueService.new(ai)
	var h := _host(Vector3.ZERO, service)
	var s: NpcSync = h.s
	h.body.global_position = s.where(KEY).pos + Vector3(1, 0, 1)
	var r: Dictionary = await s.handle_talk(2, KEY)
	assert_eq([r.source, r.line], ["ai", "The lookout is lovely at dusk."], "with a key: the AI speaks")
	ai.answer = {"ok": false, "error": "HTTP 503", "retryable": true}
	s._last_ask[2] = -100000
	r = await s.handle_talk(2, KEY)
	assert_eq(r.source, "scripted", "AI down: her own lines")
	assert_true(r.line in s.residents[KEY].npc.fallback_lines.chat)
	assert_eq(s.last_fallback_reason, "HTTP 503")
	assert_eq(ai.calls, 3, "one try plus one retry")
	assert_false(s.context_for(1, "chat").has("pet"), "nobody hears about another player's pet")
	var ctx := s.context_for(2, "chat")
	assert_eq(ctx.location, NpcSync.LOCATION_TEXT)
	assert_eq(ctx.pet, {"name": "Biscuit", "state": "following"})
	assert_eq(DialogueContext.sanitize(ctx).keys().size(), 4, "everything sent survives the allow-list")
	_free(h)


func test_clients_show_what_the_host_says() -> void:
	var s := NpcSync.new()
	host.add_child(s)
	s._hour_override = 9.0
	s.setup(SEED, null, null, 0)
	var seen: Array = []
	s.talk_started.connect(func(k: String, n: String) -> void: seen.append(["asked", k, n]))
	s.line_received.connect(func(k: String, n: String, l: String) -> void: seen.append(["said", k, n, l]))
	var sent: Array = []
	s.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	s.request_talk(KEY, Vector3.ZERO)
	assert_eq(sent, [[1, &"req_talk", [KEY]]], "a client only asks the host")
	s.npc_line(KEY, "Hello!", "warm")
	assert_eq(seen, [["asked", KEY, "Wren Ellory"], ["said", KEY, "Wren Ellory", "Hello!"]])
	var body: NpcBody = s.residents[KEY].body
	assert_eq(body.position, s.where(KEY).pos, "drawn where the route says")
	assert_eq(InteractPrompt.prompt_text({"type": "npc", "name": "Wren Ellory"}, false), Strings.t("ui.interact.talk", {"name": "Wren Ellory"}))
	assert_true(DialogueBox.seconds_for("a much longer line than this") > DialogueBox.seconds_for("hi"))
	s.free()


func test_wrens_hints_do_not_spoil_the_room() -> void:
	var wren: Dictionary = NPCLoader.load_npc("res://data/npcs/wren_ellory.json")
	var hints := 0
	for situation: String in wren.fallback_lines:
		for line: String in wren.fallback_lines[situation]:
			var l := line.to_lower()
			for spoiler in ["chest", "turret", "roof", "sapling", "stone brick"]:
				assert_false(l.contains(spoiler), "gives away the room: " + line)
			if l.contains("tower") or l.contains("lookout") or l.contains("up high"):
				hints += 1
	assert_true(hints >= 4, "several lines hint at the tower (%d)" % hints)
