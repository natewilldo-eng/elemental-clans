extends "res://tests/base_test.gd"
## S5-35: going to another player or bringing them here (TravelSync, TravelPanel).

const NAMES := {1: {"name": "Ada"}, 7: {"name": "Bo"}, 8: {"name": "Cy"}}


## A host on flat ground up to y 30 with `blocks` on it: {s, sent, bodies, gone (the host's own moves), said}.
func _setup(blocks: Dictionary = {}) -> Dictionary:
	var s := TravelSync.new()
	s.setup(1)
	s.set_process(false)
	var w := {"s": s, "sent": [], "bodies": {}, "gone": [], "said": []}
	var x := 0.5
	for peer: int in NAMES:
		var b := Node3D.new()
		host.add_child(b)
		b.global_position = Vector3(x, 31, 0.5)
		x += 100.0
		w.bodies[peer] = b
	s.players_info = func() -> Dictionary: return NAMES
	s.player_for = func(peer: int) -> Node3D: return w.bodies.get(peer)
	s.transport = func(peer: int, method: StringName, args: Array) -> void: w.sent.append([peer, method, args])
	s.block_at = func(c: Vector3i) -> int:
		return blocks.get(c, TerrainGenerator.STONE if c.y <= 30 else TerrainGenerator.AIR)
	s.go.connect(func(at: Vector3, _yaw: float) -> void: w.gone.append(at))
	s.message.connect(func(t: String) -> void: w.said.append(t))
	host.add_child(s)
	s.local_peer = 1
	return w


func _free(w: Dictionary) -> void:
	w.s.free()
	for b: Node3D in w.bodies.values():
		b.free()


func _moves(w: Dictionary) -> Array:
	return w.sent.filter(func(m: Array) -> bool: return m[1] == &"go_to")


func test_the_host_goes_and_brings_without_asking() -> void:
	var w := _setup()
	assert_eq(w.s.handle_request(1, 7, "go"), "moved")
	assert_eq(w.gone, [Vector3(101.5, 31.05, 0.5)], "beside Bo")
	assert_eq(w.s.handle_request(1, 7, "bring"), "moved")
	assert_eq(_moves(w).size(), 1)
	assert_eq(_moves(w)[0][0], 7)
	assert_eq(_moves(w)[0][2][0], Vector3(1.5, 31.05, 0.5), "beside Ada")
	assert_near(_moves(w)[0][2][1], PI / 2.0, 0.001, "facing Ada")
	assert_false(w.sent.any(func(m: Array) -> bool: return m[1] == &"asked"))
	_free(w)


func test_everyone_else_asks_first() -> void:
	var w := _setup()
	var s: TravelSync = w.s
	assert_eq(s.handle_request(7, 8, "go"), "asked")
	assert_true([8, &"asked", [7, "Bo", "go"]] in w.sent)
	assert_eq(_moves(w), [], "nobody moves yet")
	assert_eq(s.handle_answer(7, 7, true), "bad", "you cannot say yes for them")
	assert_eq(s.handle_answer(1, 7, true), "bad")
	assert_eq(s.handle_answer(8, 7, true), "moved")
	assert_eq(_moves(w)[0].slice(0, 1) + [_moves(w)[0][2][0]], [7, Vector3(201.5, 31.05, 0.5)])
	assert_eq(s.handle_answer(8, 7, true), "bad", "one yes, one move")
	# "Bring here": the one who says yes is the one who moves.
	assert_eq(s.handle_request(7, 8, "bring"), "asked")
	assert_eq(s.handle_answer(8, 7, true), "moved")
	assert_eq(_moves(w)[1][0], 8)
	# A no, and no pestering.
	s.handle_request(7, 8, "go")
	assert_eq(s.handle_answer(8, 7, false), "no")
	assert_true([7, &"told", ["no", "Cy"]] in w.sent)
	assert_eq(s.handle_request(7, 8, "bring"), "wait")
	s.tick(TravelSync.NO_SECONDS + 0.1)
	assert_eq(s.handle_request(7, 8, "bring"), "asked")
	assert_eq(s.handle_request(7, 8, "bring"), "asked", "the same again changes nothing")
	# The host is asked too, one question at a time; one that nobody answers lapses.
	assert_eq(s.handle_request(8, 1, "go"), "asked")
	assert_eq(s.asking, {"from": 8, "name": "Cy", "kind": "go"})
	assert_eq(s.handle_request(7, 1, "go"), "busy")
	s.tick(TravelSync.ASK_SECONDS + 0.1)
	assert_eq([s.asks, s.asking], [{}, {}])
	s.reply(true)
	assert_eq(_moves(w).size(), 2, "too late")
	# Who leaves is forgotten.
	s.handle_request(8, 1, "go")
	s.forget(8)
	assert_eq([s.asks, s.asking], [{}, {}])
	_free(w)


func test_where_you_arrive_is_safe() -> void:
	var stone := TerrainGenerator.STONE
	# Walls on two sides, a hole on the third, one step up on the fourth.
	var blocks := {Vector3i(1, 31, 0): stone, Vector3i(1, 32, 0): stone, Vector3i(-1, 31, 0): stone, Vector3i(-1, 32, 0): stone,
		Vector3i(0, 31, -1): stone}
	for y in range(-64, 31):
		blocks[Vector3i(0, y, 1)] = 0
	var w := _setup(blocks)
	assert_eq(w.s.spot_beside(Vector3(0.5, 31, 0.5)), Vector3(0.5, 32.05, -0.5))
	# High in the air: wherever PlaceSync says.
	w.s.safe_spot = func(p: Vector3) -> Variant: return Vector3(p.x, 31.05, p.z)
	assert_eq(w.s.spot_beside(Vector3(50.5, 80, 0.5)), Vector3(50.5, 31.05, 0.5))
	w.s.safe_spot = func(_p: Vector3) -> Variant: return null
	w.bodies[7].global_position.y = 80.0
	assert_eq(w.s.handle_request(1, 7, "go"), "no_room")
	assert_eq(w.gone, [])
	assert_eq((w.s.spot_beside(Vector3(50.5, 31, 0.5), true) as Vector3).x, 53.5, "clear of a jeep")
	# Asleep, in a daze or on a break: left in peace.
	w.bodies[7].global_position.y = 31.0
	w.s.resting = func(peer: int) -> bool: return peer == 7
	assert_eq(w.s.handle_request(1, 7, "bring"), "resting")
	assert_eq(w.s.handle_request(1, 7, "go"), "moved", "but you may come to them")
	_free(w)


func test_nonsense_is_refused() -> void:
	var w := _setup()
	for bad: Array in [["x", "go"], [8, "fly"], [7, "go"], [8, null], [null, null]]:
		assert_eq(w.s.handle_request(7, bad[0], bad[1]), "bad")
	assert_eq(w.s.handle_request(99, 7, "go"), "bad", "not in the world")
	assert_eq(w.s.handle_request(7, 99, "go"), "gone")
	assert_eq(w.s.handle_answer(8, "x", 3), "bad")
	w.s.receive_go(Vector3(NAN, 0, 0), 0.0)
	w.s.receive_go("x", null)
	w.s.receive_question("x", 1, 2)
	w.s.receive_told("nonsense", "Bo")
	assert_eq([w.gone, w.s.asking], [[], {}])
	_free(w)


func test_the_panel_and_the_question() -> void:
	var w := _setup()
	var others := [[7, "Bo"], [8, "Cy"]]
	var panel := TravelPanel.new()
	panel.setup(w.s, func() -> Array: return others)
	host.add_child(panel)
	panel.set_open(true)
	assert_eq(panel._list.get_child_count(), 2)
	(panel._list.get_child(1).get_node("go") as Button).pressed.emit()
	assert_false(panel.is_open())
	assert_eq(w.gone.size(), 1)
	w.s.handle_request(7, 1, "bring")
	assert_true(panel._question.visible and panel._question_text.text.begins_with("Bo would like you"))
	var press := InputEventKey.new()
	press.keycode = KEY_Y
	press.pressed = true
	panel._unhandled_input(press)
	assert_false(panel._question.visible)
	assert_eq(w.gone.size(), 2)
	others.clear()
	panel.set_open(true)
	assert_eq((panel._list.get_child(0) as Label).text, Strings.t("ui.travel.nobody"))
	panel.set_open(false)
	for key in ["asked", "no", "no_answer", "wait", "busy", "gone", "resting", "no_room", "arrived", "came"]:
		var line: String = "travel." + key
		assert_true(Strings.has(line), line)
	panel.free()
	_free(w)
