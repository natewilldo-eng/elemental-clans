extends "res://tests/base_test.gd"
## S6-11: playing on as yourself from another computer: only after a yes at the host, never as somebody who is here.

const ELLIE := "ellie-old-pc-0001"
const SAM := "sam-pc-00000001"
const NEW := "new-pc-000000001"
const HOST := "host-pc-00000001"


func _host(saved: Variant = null) -> Dictionary:
	var w := {"sent": [], "asked": [], "here": {1: {"name": "Nate", "id": HOST, "look": []}, 5: {"name": "Guest", "id": NEW, "look": []}}}
	var s := CharacterSync.new()
	s.transport = func(peer: int, m: StringName, a: Array) -> void: w.sent.append([peer, m, a])
	s.players = func() -> Dictionary: return w.here
	s.own_id = HOST
	s.remembered = func() -> Dictionary: return {SAM: "Sam", HOST: "Nate", "x": "Bad"}
	s.question.connect(func(who: String, n: String) -> void: w.asked.append([who, n]))
	s.setup(1, saved if saved != null else {ELLIE: {"name": "Ellie", "look": []}, "bad": 3})
	w["s"] = s
	return w


func test_a_yes_hands_the_character_over_and_nothing_else_does() -> void:
	var w := _host()
	var s: CharacterSync = w.s
	assert_eq(s.handle_become(5, 0), "bad", "names first")
	assert_eq(s.handle_names(5), ["Ellie", "Sam"], "not the host's own, nor who is here")
	assert_false(JSON.stringify(w.sent).contains(ELLIE), "no IDs in the list")
	for bad: Variant in [-1, 2, "0", null, 0.0]:
		assert_eq(s.handle_become(5, bad), "bad")
	assert_eq(s.handle_become(9, 0), "bad", "not in the game")
	assert_eq(s.handle_become(1, 0), "bad")
	assert_eq(s.handle_become(5, 0), "asked")
	assert_eq(w.asked, [["Guest", "Ellie"]])
	assert_false(JSON.stringify(w.sent).contains(ELLIE), "nothing before the yes")
	s.note_players()
	var gone: Array = []
	s.renounced.connect(func(id: String) -> void: gone.append(id))
	assert_eq(s.reply(true), "become")
	assert_eq(gone.size(), 1)
	assert_false(gone.has(ELLIE))
	assert_eq(s.known.keys(), [ELLIE])
	assert_eq(w.sent[-1], [5, &"become", [ELLIE, "Ellie", []]])
	assert_eq(s.reply(true), "", "once")
	s.free()


func test_no_late_and_taken() -> void:
	var w := _host()
	var s: CharacterSync = w.s
	s.handle_names(5)
	s.handle_become(5, 0)
	assert_eq(s.reply(false), "no")
	assert_eq(s.handle_become(5, 0), "wait")
	s.tick(CharacterSync.NO_SECONDS + 1.0)
	assert_eq(s.handle_become(5, 0), "asked")
	w.here[7] = {"name": "Other", "id": "other-pc-0000001", "look": []}
	s.handle_names(7)
	assert_eq(s.handle_become(7, 1), "busy")
	w.here[8] = {"name": "Ellie", "id": ELLIE, "look": []}  # she comes back on her old PC meanwhile
	assert_eq(s.reply(true), "here")
	assert_eq(s.handle_become(5, 0), "here")
	assert_eq(s.handle_become(5, 1), "asked")
	s.tick(CharacterSync.ASK_SECONDS + 1.0)
	assert_eq([s.asking, s.reply(true)], [{}, ""], "a question lapses")
	s.handle_become(5, 1)
	w.here.erase(5)
	s.tick(0.1)
	assert_eq(s.asking, {}, "who asked has left")
	assert_false(w.sent.any(func(m: Array) -> bool: return m[1] == &"become"))
	s.free()


func test_who_has_played_is_written_down_and_saved() -> void:
	var w := _host()
	w.s.note_players()
	var saved: Variant = JSON.parse_string(JSON.stringify(w.s.to_save()))
	w.s.free()
	w = _host(saved)
	assert_eq(w.s.known.keys(), [ELLIE, NEW], "not the host")
	assert_eq(w.s.known[NEW].name, "Guest")
	w.s.free()


func test_the_computer_takes_over_and_can_go_back() -> void:
	var path := GameSettings.path
	var override := GameSettings.override_id
	GameSettings.path = "user://test_character.cfg"
	GameSettings.override_id = ""
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	GameSettings.save_name("Laptop")
	var own := GameSettings.local_player_id()
	assert_eq(CharacterSync.before(), {})
	var s := CharacterSync.new()
	s.setup(0)
	var seen: Array = []
	s.switched.connect(func(n: String) -> void: seen.append(n))
	s.become("short", "Ellie", [])
	s.become(ELLIE, 4, [])
	assert_eq([seen, GameSettings.local_player_id()], [[], own], "nonsense changes nothing")
	s.become(ELLIE, "Ellie", [])
	assert_eq([seen, GameSettings.local_player_id(), GameSettings.saved_name()], [["Ellie"], ELLIE, "Ellie"])
	s.become(SAM, "Sam", [])
	assert_eq(CharacterSync.before().id, own, "still what it was at first")
	assert_eq(CharacterSync.go_back(), "Laptop")
	assert_eq([GameSettings.local_player_id(), CharacterSync.before()], [own, {}])
	s.setup(1)
	s.become(ELLIE, "Ellie", [])
	assert_eq(GameSettings.local_player_id(), own, "never on a host")
	s.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	GameSettings.path = path
	GameSettings.override_id = override
