extends "res://tests/base_test.gd"
## S4-15: hearts. High falls cost hearts and ordinary ones never do; hearts refill; running out means
## a daze and waking at your bed (or spawn) with full hearts; Peaceful turns it all off; saving.

const ALICE := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const BOB := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"


func _health(sent: Array, peaceful := false) -> HealthSync:
	var h := HealthSync.new()
	h.setup(1, peaceful)
	h.players_info = func() -> Dictionary: return {1: {"name": "Ada", "id": ALICE}, 7: {"name": "Bo", "id": BOB}}
	h.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	h.join(7)
	sent.clear()
	return h


## Landing speed after falling `blocks` (no air drag).
func _speed(blocks: float) -> float:
	return sqrt(2.0 * 9.8 * blocks)


func test_the_fall_threshold() -> void:
	assert_eq(Hearts.fall_points(_speed(6.0)), 0, "a soft landing costs nothing")
	assert_eq(Hearts.fall_points(_speed(25.0)), 0, "the strongest soft landing still costs nothing")
	assert_true(Hearts.FALL_HURT_SPEED > PlayerController.HARD_LANDING_SPEED, "hurting starts above every soft landing")
	assert_eq(Hearts.fall_points(Hearts.FALL_HURT_SPEED), Hearts.FALL_MIN_POINTS, "a truly high fall: one heart")
	assert_true(Hearts.fall_points(_speed(50.0)) > Hearts.FALL_MIN_POINTS, "higher costs more")
	assert_eq(Hearts.fall_points(_speed(400.0)), Hearts.FALL_MAX_POINTS, "but never more than this")
	assert_true(Hearts.FALL_MAX_POINTS < Hearts.MAX, "one fall from full hearts never knocks you out")
	assert_eq(Hearts.fall_points(NAN), 0)
	assert_eq(Hearts.fall_points(-30.0), 0)


func test_refilling() -> void:
	assert_eq(Hearts.refill(4, 0.0, Hearts.REFILL_DELAY - 0.1, 0.0)[0], 4, "not while recently hurt")
	var r := Hearts.refill(4, Hearts.REFILL_DELAY, Hearts.REFILL_SECONDS * 2.0, 0.0)
	assert_eq(r[0], 6, "a point every REFILL_SECONDS after the delay")
	assert_eq(Hearts.refill(9, 100.0, 100.0, 0.0)[0], Hearts.MAX, "never past full")
	var p := 4
	var since := 0.0
	var carry := 0.0
	for i in 200:  # 20 s in small steps: 6 s delay, then 14 s / 4 s = 3 points
		var s := Hearts.refill(p, since, 0.1, carry)
		p = s[0]
		carry = s[1]
		since += 0.1
	assert_eq(p, 7)


func test_a_high_fall_costs_hearts_and_a_normal_one_does_not() -> void:
	var sent: Array = []
	var h := _health(sent)
	assert_eq(h.handle_fall(7, _speed(20.0)), 0, "an ordinary big fall")
	assert_eq(sent, [])
	assert_eq(h.handle_fall(7, _speed(40.0)), Hearts.fall_points(_speed(40.0)))
	assert_eq(sent[0][1], &"health_now")
	assert_eq(sent[0][2], [h.hearts[7], "fall", false])
	assert_eq(h.handle_fall(7, "fast"), 0, "malformed")
	assert_eq(h.handle_fall(42, _speed(80.0)), 0, "not in the game")
	h.free()


func test_running_out_means_a_daze_then_waking_at_your_bed() -> void:
	var sent: Array = []
	var h := _health(sent)
	var beds := {Vector3i(10, 20, 30): true}
	h.bed_check = func(c: Vector3i) -> bool: return beds.has(c)
	h.remember_bed(7, Vector3i(10, 20, 30))
	h.hurt(7, 6, "fall")
	h.hurt(7, 6, "fall")
	assert_eq(h.hearts[7], 0)
	assert_eq(sent[-1][1], &"fainted_now", "out of hearts: the daze")
	assert_eq(h.hurt(7, 3, "fall"), 0, "nothing more while dazed")
	sent.clear()
	h.tick(Hearts.DAZE_SECONDS * 0.5)
	assert_eq(sent, [], "still dazed")
	h.tick(Hearts.DAZE_SECONDS)
	assert_eq(sent[0], [7, &"wake_at", [Vector3(10.5, 21, 30.5)]], "on their bed")
	assert_eq(sent[1], [7, &"health_now", [Hearts.MAX, "wake", false]], "with full hearts")
	assert_eq(h.hearts[7], Hearts.MAX)
	# The bed is gone: the spawn instead.
	beds.clear()
	h.hurt(7, 6, "fall")
	h.hurt(7, 6, "fall")
	sent.clear()
	h.tick(Hearts.DAZE_SECONDS + 0.1)
	assert_eq(sent[0], [7, &"wake_at", [null]])
	h.free()


func test_the_local_player_on_the_host() -> void:
	var h := HealthSync.new()
	h.setup(1)
	h.players_info = func() -> Dictionary: return {1: {"name": "Ada", "id": ALICE}}
	var events: Array = []
	h.hearts_changed.connect(func(p: int, cause: String) -> void: events.append([p, cause]))
	h.fainted.connect(func() -> void: events.append("faint"))
	h.woke.connect(func(at: Variant) -> void: events.append(["woke", at]))
	h.join(1)
	h.report_fall(_speed(10.0))
	assert_eq(events, [[Hearts.MAX, "join"]], "a normal fall is not even reported")
	h.report_fall(_speed(200.0))
	assert_eq(h.points, Hearts.MAX - Hearts.FALL_MAX_POINTS)
	h.hurt(1, 10, "debug")
	assert_true(h.dazed)
	assert_true(events.has("faint"))
	h.tick(Hearts.DAZE_SECONDS + 0.1)
	assert_false(h.dazed)
	assert_true(events.has(["woke", null]), "never slept: the spawn")
	assert_eq(h.points, Hearts.MAX)
	h.free()


func test_hearts_refill_on_the_host() -> void:
	var sent: Array = []
	var h := _health(sent)
	h.hurt(7, 4, "fall")
	sent.clear()
	for i in int((Hearts.REFILL_DELAY + Hearts.REFILL_SECONDS * 4.0 + 0.5) / 0.25):
		h.tick(0.25)
	assert_eq(h.hearts[7], Hearts.MAX)
	assert_eq(sent.size(), 4, "told once per point")
	assert_eq(sent[0][2][1], "refill")
	h.forget(7)
	assert_false(h.hearts.has(7), "leaving forgets their hearts")
	h.free()


func test_peaceful_turns_it_all_off() -> void:
	var sent: Array = []
	var h := _health(sent, true)
	assert_eq(h.handle_fall(7, _speed(300.0)), 0)
	assert_eq(h.hurt(7, 10, "mist"), 0)
	assert_eq(h.hearts[7], Hearts.MAX)
	assert_eq(sent, [])
	h.join(7)
	assert_eq(sent[0][2][2], true, "clients are told the world is Peaceful")
	var c := HealthSync.new()
	c.setup(0)
	c.receive_health(Hearts.MAX, "join", true)
	assert_true(c.peaceful)
	var asked: Array = []
	c.transport = func(peer: int, method: StringName, args: Array) -> void: asked.append(method)
	c.report_fall(_speed(300.0))
	assert_eq(asked, [], "a Peaceful client does not even ask")
	h.free()
	c.free()


func test_beds_and_peaceful_are_saved() -> void:
	var sent: Array = []
	var h := _health(sent, true)
	h.remember_bed(7, Vector3i(-4, 33, 9))
	h.remember_bed(99, Vector3i(1, 1, 1))  # no player ID: not kept
	var data: Variant = JSON.parse_string(JSON.stringify(h.to_save()))
	var back := _health(sent)
	assert_true(back.load_saved(data), "Peaceful comes back")
	assert_eq(back.beds, {BOB: Vector3i(-4, 33, 9)})
	assert_false(back.load_saved({"peaceful": "yes", "beds": {"nope": [1, 2, 3], BOB: [1, 2], ALICE: [1, "x", 3]}}))
	assert_eq(back.beds, {})
	assert_false(back.load_saved(null))
	var m := WorldSave.migrate({"format_version": 10, "saved_unix": 0, "world": {}})
	assert_true(m.ok)
	assert_eq(m.envelope.health, {"peaceful": false, "beds": {}, "level": "normal"}, "older worlds: dangers on, no beds yet")
	h.free()
	back.free()


func test_hearts_and_compass_sit_behind_open_screens() -> void:
	var health := HealthSync.new()
	var bar := HeartsBar.new()
	bar.setup(health)
	var drawn := bar.find_child("Hearts", true, false) as Control
	var hearts_layer := (drawn.get_parent() as CanvasLayer).layer
	assert_true(hearts_layer < 5, "behind the panels (layer 5)")
	assert_true(bar.layer > 5, "the daze still covers them")
	for f: String in ["inventory_screen", "pets_panel", "memory_panel", "save_panel"]:
		assert_true(FileAccess.get_file_as_string("res://scripts/ui/%s.gd" % f).contains("	layer = 5"), "%s is on the panels' layer" % f)
	var compass := FileAccess.get_file_as_string("res://scripts/ui/compass_bar.gd")
	assert_true(compass.contains("	layer = 3"), "the compass too")
	for n: Node in [bar, health]:
		n.free()


func test_the_hearts_on_screen() -> void:
	assert_eq(HeartsBar.fill_of(0, 10), 1.0)
	assert_eq(HeartsBar.fill_of(2, 5), 0.5, "five points: two and a half hearts")
	assert_eq(HeartsBar.fill_of(3, 5), 0.0)
	var a := HeartsBar.heart_center(0, Vector2(1152, 648))
	var b := HeartsBar.heart_center(4, Vector2(1152, 648))
	assert_true(a.x > 576.0 + 60.0 and b.x <= 960.0, "over the right of the hotbar, clear of the item name and the key hints")
	assert_true(a.y < 648.0 - 92.0, "above the hotbar")


func test_nothing_hurts_a_player_on_a_break() -> void:
	var h := _health([])
	var on := {"break": true}
	h.resting = func(peer: int) -> bool: return peer == 7 and on.break
	assert_eq(h.hurt(7, 3, "mist"), 0, "they cannot walk away")
	assert_eq(h.hearts[7], Hearts.MAX)
	on.break = false
	assert_eq(h.hurt(7, 3, "mist"), 3)
	h.free()
	var p: Node = load("res://scenes/player/player.tscn").instantiate()
	assert_true((p.get_node("Sync") as MultiplayerSynchronizer).replication_config.has_property(NodePath(".:held_still")), "the host hears of it")
	p.free()
